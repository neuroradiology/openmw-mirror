#include "vfsbindings.hpp"

#include <filesystem>
#include <fstream>

#include <sol/object.hpp>

#include <components/debug/debuglog.hpp>
#include <components/files/istreamptr.hpp>
#include <components/lua/luastate.hpp>
#include <components/resource/resourcesystem.hpp>
#include <components/settings/values.hpp>
#include <components/vfs/manager.hpp>
#include <components/vfs/pathutil.hpp>
#include <components/vfs/recursivedirectoryiterator.hpp>

#include "../mwbase/environment.hpp"

#include "context.hpp"

namespace MWLua
{
    namespace
    {
        // Too many arguments may cause stack corruption and crash.
        constexpr std::size_t sMaximumReadArguments = 20;

        // Print a message if we read a large chunk of file to string.
        constexpr std::size_t sFileSizeWarningThreshold = 1024 * 1024;

        constexpr std::string_view sModDataPrefix = "mod-data/";
        constexpr std::string_view sInvalidFilenameChars = "<>:\"|?*";

        constexpr std::string_view sErrInvalidPath = "Invalid file path. Path must be relative, cannot contain '..'";
        constexpr std::string_view sErrNoNamespace
            = "No valid namespace found. Place your script in a subfolder (e.g., 'scripts/MyMod/player.lua') or "
              "provide a custom namespace using options = { namespace = 'MyModName' }";
        constexpr std::string_view sErrInvalidNamespace
            = "Invalid namespace folder name. Use only letters, numbers, underscores, and hyphens";
        constexpr std::string_view sErrNoWritableDir = "No writable VFS directory configured";

        struct FileHandle
        {
        public:
            FileHandle(Files::IStreamPtr stream, std::string_view fileName)
            {
                mFilePtr = std::move(stream);
                mFileName = fileName;
            }

            Files::IStreamPtr mFilePtr;
            std::string mFileName;
        };

        std::ios_base::seekdir getSeekDir(FileHandle& self, std::string_view whence)
        {
            if (whence == "cur")
                return std::ios_base::cur;
            if (whence == "set")
                return std::ios_base::beg;
            if (whence == "end")
                return std::ios_base::end;

            throw std::runtime_error(
                "Error when handling '" + self.mFileName + "': invalid seek direction: '" + std::string(whence) + "'.");
        }

        size_t getBytesLeftInStream(Files::IStreamPtr& file)
        {
            auto oldPos = file->tellg();
            file->seekg(0, std::ios_base::end);
            auto newPos = file->tellg();
            file->seekg(oldPos, std::ios_base::beg);

            return newPos - oldPos;
        }

        void printLargeDataMessage(FileHandle& file, size_t size)
        {
            if (!file.mFilePtr || !Settings::lua().mLuaDebug || size < sFileSizeWarningThreshold)
                return;

            Log(Debug::Verbose) << "Read a large data chunk (" << size << " bytes) from '" << file.mFileName << "'.";
        }

        sol::object readFile(lua_State* lua, FileHandle& file)
        {
            std::ostringstream os;
            if (file.mFilePtr && file.mFilePtr->peek() != EOF)
                os << file.mFilePtr->rdbuf();

            auto result = os.str();
            printLargeDataMessage(file, result.size());
            return sol::make_object<std::string>(lua, std::move(result));
        }

        sol::object readLineFromFile(lua_State* lua, FileHandle& file)
        {
            std::string result;
            if (file.mFilePtr && std::getline(*file.mFilePtr, result))
            {
                printLargeDataMessage(file, result.size());
                return sol::make_object<std::string>(lua, result);
            }

            return sol::nil;
        }

        sol::object readNumberFromFile(lua_State* lua, Files::IStreamPtr& file)
        {
            double number = 0;
            if (file && *file >> number)
                return sol::make_object<double>(lua, number);

            return sol::nil;
        }

        sol::object readCharactersFromFile(lua_State* lua, FileHandle& file, size_t count)
        {
            if (count <= 0 && file.mFilePtr->peek() != EOF)
                return sol::make_object<std::string>(lua, std::string());

            auto bytesLeft = getBytesLeftInStream(file.mFilePtr);
            if (bytesLeft <= 0)
                return sol::nil;

            if (count > bytesLeft)
                count = bytesLeft;

            std::string result(count, '\0');
            if (file.mFilePtr->read(&result[0], count))
            {
                printLargeDataMessage(file, result.size());
                return sol::make_object<std::string>(lua, result);
            }

            return sol::nil;
        }

        void validateFile(const FileHandle& self)
        {
            if (self.mFilePtr)
                return;

            throw std::runtime_error("Error when handling '" + self.mFileName + "': attempt to use a closed file.");
        }

        sol::variadic_results seek(
            sol::this_state lua, FileHandle& self, std::ios_base::seekdir dir, std::streamoff off)
        {
            sol::variadic_results values;
            try
            {
                self.mFilePtr->seekg(off, dir);
                if (self.mFilePtr->fail() || self.mFilePtr->bad())
                {
                    auto msg = "Failed to seek in file '" + self.mFileName + "'";
                    values.push_back(sol::nil);
                    values.push_back(sol::make_object<std::string>(lua, msg));
                }
                else
                {
                    // tellg returns std::streampos which is not required to be a numeric type. It is required to be
                    // convertible to std::streamoff which is a number
                    values.push_back(sol::make_object<std::streamoff>(lua, self.mFilePtr->tellg()));
                }
            }
            catch (std::exception& e)
            {
                auto msg = "Failed to seek in file '" + self.mFileName + "': " + std::string(e.what());
                values.push_back(sol::nil);
                values.push_back(sol::make_object<std::string>(lua, msg));
            }

            return values;
        }

        void pushSuccess(sol::variadic_results& results, lua_State* lua)
        {
            results.push_back(sol::make_object(lua, true));
        }

        void pushError(sol::variadic_results& results, lua_State* lua, std::string_view msg)
        {
            results.push_back(sol::make_object(lua, false));
            results.push_back(sol::make_object<std::string>(lua, std::string(msg)));
        }

        void pushNilError(sol::variadic_results& results, lua_State* lua, std::string_view msg)
        {
            results.push_back(sol::nil);
            results.push_back(sol::make_object<std::string>(lua, std::string(msg)));
        }

        bool containsInvalidChars(std::string_view str)
        {
            return str.find_first_of(sInvalidFilenameChars) != std::string_view::npos;
        }

        std::string toForwardSlashes(std::string_view path)
        {
            std::string result(path);
            for (char& c : result)
            {
                if (c == '\\')
                    c = '/';
            }
            while (!result.empty() && result[0] == '/')
                result.erase(0, 1);
            return result;
        }

        bool isPathSafe(std::string_view path)
        {
            if (path.empty())
                return false;
            if (path.size() >= 2 && path[1] == ':')
                return false;

            std::string normalized = toForwardSlashes(path);
            std::string_view remaining = normalized;
            while (!remaining.empty())
            {
                auto sep = remaining.find('/');
                std::string_view component = remaining.substr(0, sep);
                if (component == "..")
                    return false;
                if (containsInvalidChars(component))
                    return false;
                if (sep == std::string_view::npos)
                    break;
                remaining = remaining.substr(sep + 1);
            }
            return true;
        }

        std::string extractNamespace(std::string_view scriptPath)
        {
            if (scriptPath.size() >= 8 && scriptPath.substr(0, 8) == "scripts/")
                scriptPath = scriptPath.substr(8);

            auto sep = scriptPath.find_first_of("/\\");
            if (sep != std::string_view::npos)
                return std::string(scriptPath.substr(0, sep));

            auto dot = scriptPath.rfind('.');
            if (dot != std::string_view::npos)
                return std::string(scriptPath.substr(0, dot));

            return std::string(scriptPath);
        }

        std::string getNamespaceFromStack(sol::this_state lua, sol::optional<sol::table> options)
        {
            if (options)
            {
                sol::optional<std::string> nsOpt = (*options)["namespace"];
                if (nsOpt && !nsOpt->empty())
                    return *nsOpt;
            }

            lua_Debug ar;
            for (int level = 0; level < 20; ++level)
            {
                if (!lua_getstack(lua, level, &ar))
                    break;
                if (!lua_getinfo(lua, "S", &ar))
                    continue;

                std::string_view source = ar.source;
                if (source.empty())
                    continue;
                if (source[0] == '@')
                    source = source.substr(1);
                if (source[0] == '=' || source[0] == '[')
                    continue;

                std::string ns = extractNamespace(source);
                if (!ns.empty())
                    return ns;
            }
            return {};
        }
    }

    sol::table initVFSPackage(const Context& context, const std::filesystem::path& dataLocalPath)
    {
        sol::table api(context.mLua->unsafeState(), sol::create);

        auto vfs = MWBase::Environment::get().getResourceSystem()->getVFS();

        if (!dataLocalPath.empty())
        {
            std::filesystem::path writableBase = dataLocalPath / sModDataPrefix;
            const_cast<VFS::Manager*>(vfs)->setWritableBasePath(writableBase);
            Log(Debug::Info) << "VFS writable path set to: " << writableBase;
        }

        sol::usertype<FileHandle> fileHandle = context.sol().new_usertype<FileHandle>("FileHandle");
        fileHandle["fileName"]
            = sol::readonly_property([](const FileHandle& self) -> std::string_view { return self.mFileName; });
        fileHandle[sol::meta_function::to_string] = [](const FileHandle& self) {
            return "FileHandle{'" + self.mFileName + "'" + (!self.mFilePtr ? ", closed" : "") + "}";
        };
        fileHandle["seek"] = sol::overload(
            [](sol::this_state lua, FileHandle& self, std::string_view whence, sol::optional<long> offset) {
                validateFile(self);

                auto off = static_cast<std::streamoff>(offset.value_or(0));
                auto dir = getSeekDir(self, whence);

                return seek(lua, self, dir, off);
            },
            [](sol::this_state lua, FileHandle& self, sol::optional<long> offset) {
                validateFile(self);

                auto off = static_cast<std::streamoff>(offset.value_or(0));

                return seek(lua, self, std::ios_base::cur, off);
            });
        fileHandle["lines"] = [](sol::this_main_state lua, sol::main_object self) {
            if (!self.is<FileHandle*>())
                throw std::runtime_error("self should be a file handle");
            return sol::as_function([lua, self]() -> sol::object {
                FileHandle* handle = self.as<FileHandle*>();
                validateFile(*handle);
                return readLineFromFile(lua, *handle);
            });
        };

        api["lines"] = [vfs](sol::this_main_state lua, std::string_view fileName) {
            const VFS::Path::Normalized normalizedName(fileName);
            return sol::as_function([lua, file = FileHandle(vfs->get(normalizedName), normalizedName)]() mutable {
                validateFile(file);
                auto result = readLineFromFile(lua, file);
                if (result == sol::nil)
                    file.mFilePtr.reset();

                return result;
            });
        };

        fileHandle["close"] = [](sol::this_state lua, FileHandle& self) {
            sol::variadic_results values;
            try
            {
                self.mFilePtr.reset();
                if (self.mFilePtr)
                {
                    auto msg = "Can not close file '" + self.mFileName + "': file handle is still opened.";
                    values.push_back(sol::nil);
                    values.push_back(sol::make_object<std::string>(lua, msg));
                }
                else
                    values.push_back(sol::make_object<bool>(lua, true));
            }
            catch (std::exception& e)
            {
                auto msg = "Can not close file '" + self.mFileName + "': " + std::string(e.what());
                values.push_back(sol::nil);
                values.push_back(sol::make_object<std::string>(lua, msg));
            }

            return values;
        };

        fileHandle["read"] = [](sol::this_state lua, FileHandle& self, const sol::variadic_args args) {
            validateFile(self);

            if (args.size() > sMaximumReadArguments)
                throw std::runtime_error(
                    "Error when handling '" + self.mFileName + "': too many arguments for 'read'.");

            sol::variadic_results values;
            // If there are no arguments, read a string
            if (args.size() == 0)
            {
                values.push_back(readLineFromFile(lua, self));
                return values;
            }

            bool success = true;
            size_t i = 0;
            for (i = 0; i < args.size() && success; i++)
            {
                if (args[i].is<std::string_view>())
                {
                    auto format = args[i].as<std::string_view>();

                    if (format == "*a" || format == "*all")
                    {
                        values.push_back(readFile(lua, self));
                        continue;
                    }

                    if (format == "*n" || format == "*number")
                    {
                        auto result = readNumberFromFile(lua, self.mFilePtr);
                        values.push_back(result);
                        if (result == sol::nil)
                            success = false;
                        continue;
                    }

                    if (format == "*l" || format == "*line")
                    {
                        auto result = readLineFromFile(lua, self);
                        values.push_back(result);
                        if (result == sol::nil)
                            success = false;
                        continue;
                    }

                    throw std::runtime_error("Error when handling '" + self.mFileName + "': bad argument #"
                        + std::to_string(i + 1) + " to 'read' (invalid format)");
                }
                else if (args[i].is<int>())
                {
                    int number = args[i].as<int>();
                    auto result = readCharactersFromFile(lua, self, number);
                    values.push_back(result);
                    if (result == sol::nil)
                        success = false;
                }
            }

            // We should return nil if we just reached the end of stream
            if (!success && self.mFilePtr->eof())
                return values;

            if (!success && (self.mFilePtr->fail() || self.mFilePtr->bad()))
            {
                auto msg = "Error when handling '" + self.mFileName + "': can not read data for argument #"
                    + std::to_string(i);
                values.push_back(sol::make_object<std::string>(lua, msg));
            }

            return values;
        };

        api["open"] = [vfs](sol::this_state lua, std::string_view fileName) {
            sol::variadic_results values;
            try
            {
                const VFS::Path::Normalized normalizedName(fileName);
                FileHandle handle(vfs->get(normalizedName), normalizedName);
                values.push_back(sol::make_object<FileHandle>(lua, std::move(handle)));
            }
            catch (const std::exception& e)
            {
                auto msg = "Can not open file: " + std::string(e.what());
                values.push_back(sol::nil);
                values.push_back(sol::make_object<std::string>(lua, msg));
            }

            return values;
        };

        api["type"] = sol::overload(
            [](const FileHandle& handle) -> std::string {
                if (handle.mFilePtr)
                    return "file";

                return "closed file";
            },
            [](const sol::object&) -> sol::object { return sol::nil; });

        api["fileExists"]
            = [vfs](std::string_view fileName) -> bool { return vfs->exists(VFS::Path::Normalized(fileName)); };
        api["pathsWithPrefix"] = [vfs](std::string_view prefix) {
            auto iterator = vfs->getRecursiveDirectoryIterator(prefix);
            return sol::as_function([iterator, current = iterator.begin()]() mutable -> sol::optional<std::string> {
                if (current != iterator.end())
                {
                    const std::string& result = *current;
                    ++current;
                    return result;
                }

                return sol::nullopt;
            });
        };

        sol::table mod(context.mLua->unsafeState(), sol::create);

        mod["write"] = [vfs](sol::this_state lua, std::string_view path, std::string_view content,
                           sol::optional<sol::table> options) -> sol::variadic_results {
            sol::variadic_results results;

            if (!vfs->hasWritableDirectory())
            {
                pushError(results, lua, sErrNoWritableDir);
                return results;
            }

            if (!isPathSafe(path))
            {
                pushError(results, lua, sErrInvalidPath);
                return results;
            }

            bool append = false;
            std::string namespaceFolder = getNamespaceFromStack(lua, options);
            if (options)
            {
                sol::optional<bool> appendOpt = (*options)["append"];
                if (appendOpt)
                    append = *appendOpt;
            }

            if (namespaceFolder.empty())
            {
                pushError(results, lua, sErrNoNamespace);
                return results;
            }

            if (!isPathSafe(namespaceFolder))
            {
                pushError(results, lua, sErrInvalidNamespace);
                return results;
            }

            std::string normalizedPath = toForwardSlashes(path);
            std::filesystem::path fullPath = vfs->getWritableBasePath() / namespaceFolder / normalizedPath;
            std::string vfsPathStr = std::string(sModDataPrefix) + namespaceFolder + "/" + normalizedPath;
            VFS::Path::Normalized vfsPath(vfsPathStr);

            try
            {
                std::filesystem::path parentDir = fullPath.parent_path();
                if (!parentDir.empty())
                {
                    std::error_code ec;
                    std::filesystem::create_directories(parentDir, ec);
                    if (ec)
                    {
                        pushError(results, lua, "Failed to create directories: " + ec.message());
                        return results;
                    }
                }

                std::ios_base::openmode mode
                    = append ? (std::ios_base::out | std::ios_base::app) : (std::ios_base::out | std::ios_base::trunc);

                std::ofstream file(fullPath, mode);
                if (!file)
                {
                    pushError(results, lua, "Failed to open file for writing");
                    return results;
                }

                file.write(content.data(), content.size());
                if (!file)
                {
                    pushError(results, lua, "Failed to write to file");
                    return results;
                }

                file.close();
                const_cast<VFS::Manager*>(vfs)->registerWritableFile(vfsPath, fullPath);

                pushSuccess(results, lua);
                return results;
            }
            catch (const std::exception& e)
            {
                pushError(results, lua, std::string("Error: ") + e.what());
                return results;
            }
        };

        mod["read"] = [vfs](sol::this_state lua, std::string_view path,
                          sol::optional<sol::table> options) -> sol::variadic_results {
            sol::variadic_results results;

            if (!isPathSafe(path))
            {
                pushNilError(results, lua, sErrInvalidPath);
                return results;
            }

            std::string namespaceFolder = getNamespaceFromStack(lua, options);
            if (namespaceFolder.empty())
            {
                pushNilError(results, lua, sErrNoNamespace);
                return results;
            }

            if (!isPathSafe(namespaceFolder))
            {
                pushNilError(results, lua, sErrInvalidNamespace);
                return results;
            }

            std::string normalizedPath = toForwardSlashes(path);
            std::string vfsPathStr = std::string(sModDataPrefix) + namespaceFolder + "/" + normalizedPath;

            try
            {
                VFS::Path::Normalized vfsPath(vfsPathStr);
                if (!vfs->exists(vfsPath))
                {
                    pushNilError(results, lua, "File does not exist");
                    return results;
                }

                Files::IStreamPtr stream = vfs->get(vfsPath);
                std::ostringstream os;
                os << stream->rdbuf();
                results.push_back(sol::make_object<std::string>(lua, os.str()));
                return results;
            }
            catch (const std::exception& e)
            {
                pushNilError(results, lua, std::string("Error: ") + e.what());
                return results;
            }
        };

        mod["fileExists"]
            = [vfs](sol::this_state lua, std::string_view path, sol::optional<sol::table> options) -> bool {
            if (!isPathSafe(path))
                return false;

            std::string namespaceFolder = getNamespaceFromStack(lua, options);
            if (!isPathSafe(namespaceFolder))
                return false;

            std::string normalizedPath = toForwardSlashes(path);
            std::string vfsPathStr = std::string(sModDataPrefix) + namespaceFolder + "/" + normalizedPath;
            return vfs->exists(VFS::Path::Normalized(vfsPathStr));
        };

        mod["delete"] = [vfs](sol::this_state lua, std::string_view path,
                            sol::optional<sol::table> options) -> sol::variadic_results {
            sol::variadic_results results;

            if (!vfs->hasWritableDirectory())
            {
                pushError(results, lua, sErrNoWritableDir);
                return results;
            }

            if (!isPathSafe(path))
            {
                pushError(results, lua, sErrInvalidPath);
                return results;
            }

            std::string namespaceFolder = getNamespaceFromStack(lua, options);
            if (namespaceFolder.empty())
            {
                pushError(results, lua, sErrNoNamespace);
                return results;
            }

            if (!isPathSafe(namespaceFolder))
            {
                pushError(results, lua, sErrInvalidNamespace);
                return results;
            }

            std::string normalizedPath = toForwardSlashes(path);
            std::filesystem::path fullPath = vfs->getWritableBasePath() / namespaceFolder / normalizedPath;
            std::string vfsPathStr = std::string(sModDataPrefix) + namespaceFolder + "/" + normalizedPath;
            VFS::Path::Normalized vfsPath(vfsPathStr);

            try
            {
                if (!std::filesystem::exists(fullPath))
                {
                    pushError(results, lua, "File does not exist");
                    return results;
                }

                if (!std::filesystem::is_regular_file(fullPath))
                {
                    pushError(results, lua, "Path is not a regular file");
                    return results;
                }

                std::filesystem::remove(fullPath);
                const_cast<VFS::Manager*>(vfs)->removeWritableFile(vfsPath);

                pushSuccess(results, lua);
                return results;
            }
            catch (const std::exception& e)
            {
                pushError(results, lua, std::string("Error: ") + e.what());
                return results;
            }
        };

        mod["listFiles"]
            = [vfs](sol::this_state lua, sol::optional<std::string_view> pathOpt, sol::optional<sol::table> options) {
                  std::string_view path = pathOpt.value_or("");

                  if (!path.empty() && !isPathSafe(path))
                      throw std::runtime_error(std::string(sErrInvalidPath));

                  std::string namespaceFolder = getNamespaceFromStack(lua, options);
                  if (namespaceFolder.empty())
                      throw std::runtime_error(std::string(sErrNoNamespace));

                  if (!isPathSafe(namespaceFolder))
                      throw std::runtime_error(std::string(sErrInvalidNamespace));

                  std::string normalizedPath = path.empty() ? "" : toForwardSlashes(path);
                  std::string prefix = std::string(sModDataPrefix) + namespaceFolder + "/";
                  if (!normalizedPath.empty())
                      prefix += normalizedPath + "/";

                  auto iterator = vfs->getRecursiveDirectoryIterator(prefix);
                  auto entries = std::make_shared<std::vector<std::string>>();
                  auto it = std::make_shared<std::size_t>(0);

                  for (auto current = iterator.begin(); current != iterator.end(); ++current)
                  {
                      std::string_view fullPath = *current;
                      if (fullPath.size() > prefix.size())
                      {
                          std::string_view relativePath = fullPath.substr(prefix.size());
                          if (relativePath.find('/') == std::string_view::npos)
                              entries->push_back(std::string(relativePath));
                      }
                  }

                  return sol::as_function([entries, it](sol::this_state lua) -> sol::object {
                      if (*it >= entries->size())
                          return sol::nil;
                      return sol::make_object<std::string>(lua, (*entries)[(*it)++]);
                  });
              };

        mod["basePath"] = [vfs](sol::this_state lua, sol::optional<sol::table> options) -> std::string {
            std::string namespaceFolder = getNamespaceFromStack(lua, options);
            if (!vfs->hasWritableDirectory())
                return "";
            return (vfs->getWritableBasePath() / namespaceFolder).generic_string();
        };

        mod["namespace"] = [](sol::this_state lua) -> std::string { return getNamespaceFromStack(lua, sol::nullopt); };

        api["mod"] = LuaUtil::makeReadOnly(mod);

        return LuaUtil::makeReadOnly(api);
    }
}
