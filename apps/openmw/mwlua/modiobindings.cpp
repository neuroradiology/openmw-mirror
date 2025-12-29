#include "modiobindings.hpp"

#include <algorithm>
#include <array>
#include <filesystem>
#include <fstream>
#include <string>
#include <string_view>

#include <sol/object.hpp>

#include <components/debug/debuglog.hpp>
#include <components/lua/luastate.hpp>

#include "context.hpp"

namespace MWLua
{
    namespace
    {
        constexpr std::string_view sScriptOutputDir = "mod_data";
        constexpr std::size_t sMaxFileSize = 10 * 1024 * 1024; // 10 MB
        constexpr std::size_t sMaxPathLength = 200;
        constexpr std::size_t sMaxFilenameLength = 200;

        constexpr std::array<std::string_view, 14> sAllowedExtensions = { ".txt", ".log", ".cfg", ".ini", ".yaml",
            ".yml", ".json", ".xml", ".csv", ".md", ".toml", ".lua", ".html", ".htm" };

        constexpr std::string_view sInvalidFilenameChars = "<>:\"|?*";

        constexpr std::string_view sErrInvalidPath
            = "Invalid file path. Path must be relative, cannot contain '..', and individual components must not "
              "exceed 200 characters or contain special characters (< > : \" | ? *)";
        constexpr std::string_view sErrInvalidExtension
            = "File extension not allowed. Permitted: .txt, .log, .cfg, .ini, .yaml, .yml, .json, .xml, .csv, .md, "
              ".toml, .lua, .html, .htm";
        constexpr std::string_view sErrNoNamespace
            = "No valid namespace found. Place your script in a subfolder (e.g., 'scripts/MyMod/player.lua') or "
              "provide a custom namespace using options = { namespace = 'MyModName' }";
        constexpr std::string_view sErrInvalidNamespace
            = "Invalid namespace folder name. Use only letters, numbers, underscores, and hyphens. Avoid special "
              "characters like < > : \" / \\ | ? *";

        bool isExtensionAllowed(std::string_view path)
        {
            auto dotPos = path.rfind('.');
            if (dotPos == std::string_view::npos)
                return false;

            std::string_view ext = path.substr(dotPos);
            return std::any_of(sAllowedExtensions.begin(), sAllowedExtensions.end(), [ext](std::string_view allowed) {
                if (ext.size() != allowed.size())
                    return false;
                for (std::size_t i = 0; i < ext.size(); ++i)
                {
                    if (std::tolower(static_cast<unsigned char>(ext[i])) != allowed[i])
                        return false;
                }
                return true;
            });
        }

        bool containsInvalidChars(std::string_view str)
        {
            return str.find_first_of(sInvalidFilenameChars) != std::string_view::npos;
        }

        bool isPathSafe(std::string_view path)
        {
            if (path.empty())
                return false;

            if (path.size() > sMaxPathLength)
                return false;

            if (path[0] == '/' || path[0] == '\\')
                return false;

            if (path.size() >= 2 && path[1] == ':')
                return false;

            std::string_view remaining = path;
            while (!remaining.empty())
            {
                auto sep = remaining.find_first_of("/\\");
                std::string_view component = remaining.substr(0, sep);

                if (component == "..")
                    return false;

                if (component.size() > sMaxFilenameLength)
                    return false;

                if (containsInvalidChars(component))
                    return false;

                if (sep == std::string_view::npos)
                    break;
                remaining = remaining.substr(sep + 1);
            }

            return true;
        }

        std::filesystem::path normalizePath(std::string_view path)
        {
            std::string normalized(path);
            for (char& c : normalized)
            {
                if (c == '\\')
                    c = '/';
            }
            return std::filesystem::path(normalized);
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
    }

    sol::table initModioPackage(const Context& context, const std::filesystem::path& userDataPath)
    {
        sol::table api(context.mLua->unsafeState(), sol::create);

        std::filesystem::path baseDir = userDataPath / sScriptOutputDir;

        Log(Debug::Info) << "Initializing openmw.modio package, base path: " << baseDir;

        std::error_code ec;
        std::filesystem::create_directories(baseDir, ec);
        if (ec)
            Log(Debug::Warning) << "Failed to create script output directory: " << baseDir << " - " << ec.message();

        api["writeFile"] = [baseDir, &context](sol::this_state lua, std::string_view path, std::string_view content,
                               sol::optional<sol::table> options) -> sol::variadic_results {
            sol::variadic_results results;

            if (!isPathSafe(path))
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidPath)));
                return results;
            }

            if (!isExtensionAllowed(path))
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidExtension)));
                return results;
            }

            if (content.size() > sMaxFileSize)
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(
                    lua, "Content too large: maximum size is " + std::to_string(sMaxFileSize) + " bytes"));
                return results;
            }

            bool append = false;
            std::string namespaceFolder;
            if (options)
            {
                sol::optional<bool> appendOpt = (*options)["append"];
                if (appendOpt)
                    append = *appendOpt;

                sol::optional<std::string> nsOpt = (*options)["namespace"];
                if (nsOpt)
                    namespaceFolder = *nsOpt;
            }

            if (namespaceFolder.empty())
            {
                sol::state_view luaState(lua);
                lua_Debug ar;
                if (lua_getstack(lua, 1, &ar) && lua_getinfo(lua, "S", &ar))
                {
                    std::string_view source = ar.source;
                    if (!source.empty())
                    {
                        if (source[0] == '@')
                            source = source.substr(1);
                        namespaceFolder = extractNamespace(source);
                    }
                }

                if (namespaceFolder.empty())
                {
                    results.push_back(sol::make_object(lua, false));
                    results.push_back(sol::make_object<std::string>(lua, std::string(sErrNoNamespace)));
                    return results;
                }
            }

            if (!isPathSafe(namespaceFolder))
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidNamespace)));
                return results;
            }

            std::filesystem::path fullPath = baseDir / namespaceFolder / normalizePath(path);

            try
            {
                std::filesystem::path parentDir = fullPath.parent_path();
                if (!parentDir.empty())
                {
                    std::error_code ec;
                    std::filesystem::create_directories(parentDir, ec);
                    if (ec)
                    {
                        results.push_back(sol::make_object(lua, false));
                        results.push_back(
                            sol::make_object<std::string>(lua, "Failed to create directories: " + ec.message()));
                        return results;
                    }
                }

                std::ios_base::openmode mode
                    = append ? (std::ios_base::out | std::ios_base::app) : (std::ios_base::out | std::ios_base::trunc);

                std::ofstream file(fullPath, mode);
                if (!file)
                {
                    results.push_back(sol::make_object(lua, false));
                    results.push_back(sol::make_object<std::string>(lua, "Failed to open file for writing"));
                    return results;
                }

                file.write(content.data(), content.size());
                if (!file)
                {
                    results.push_back(sol::make_object(lua, false));
                    results.push_back(sol::make_object<std::string>(lua, "Failed to write to file"));
                    return results;
                }

                results.push_back(sol::make_object(lua, true));
                return results;
            }
            catch (const std::exception& e)
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string("Error: ") + e.what()));
                return results;
            }
        };

        auto getNamespace = [](sol::this_state lua, sol::optional<sol::table> options) -> std::string {
            std::string namespaceFolder;

            if (options)
            {
                sol::optional<std::string> nsOpt = (*options)["namespace"];
                if (nsOpt)
                    namespaceFolder = *nsOpt;
            }

            if (namespaceFolder.empty())
            {
                lua_Debug ar;
                for (int level = 1; level < 20; ++level)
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
                    
                    namespaceFolder = extractNamespace(source);
                    if (!namespaceFolder.empty())
                        break;
                }
            }

            return namespaceFolder;
        };

        api["readFile"] = [baseDir, getNamespace](sol::this_state lua, std::string_view path,
                              sol::optional<sol::table> options) -> sol::variadic_results {
            sol::variadic_results results;

            if (!isPathSafe(path))
            {
                results.push_back(sol::nil);
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidPath)));
                return results;
            }

            if (!isExtensionAllowed(path))
            {
                results.push_back(sol::nil);
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidExtension)));
                return results;
            }

            std::string namespaceFolder = getNamespace(lua, options);
            if (namespaceFolder.empty())
            {
                results.push_back(sol::nil);
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrNoNamespace)));
                return results;
            }

            if (!isPathSafe(namespaceFolder))
            {
                results.push_back(sol::nil);
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidNamespace)));
                return results;
            }

            std::filesystem::path fullPath = baseDir / namespaceFolder / normalizePath(path);

            try
            {
                if (!std::filesystem::exists(fullPath))
                {
                    results.push_back(sol::nil);
                    results.push_back(sol::make_object<std::string>(lua, "File does not exist"));
                    return results;
                }

                std::ifstream file(fullPath, std::ios_base::in | std::ios_base::binary);
                if (!file)
                {
                    results.push_back(sol::nil);
                    results.push_back(sol::make_object<std::string>(lua, "Failed to open file for reading"));
                    return results;
                }

                file.seekg(0, std::ios_base::end);
                auto size = file.tellg();
                file.seekg(0, std::ios_base::beg);

                if (static_cast<std::size_t>(size) > sMaxFileSize)
                {
                    results.push_back(sol::nil);
                    results.push_back(sol::make_object<std::string>(
                        lua, "File too large: maximum size is " + std::to_string(sMaxFileSize) + " bytes"));
                    return results;
                }

                std::string content(static_cast<std::size_t>(size), '\0');
                file.read(content.data(), size);

                results.push_back(sol::make_object<std::string>(lua, std::move(content)));
                return results;
            }
            catch (const std::exception& e)
            {
                results.push_back(sol::nil);
                results.push_back(sol::make_object<std::string>(lua, std::string("Error: ") + e.what()));
                return results;
            }
        };

        api["fileExists"] = [baseDir, getNamespace](
                                sol::this_state lua, std::string_view path, sol::optional<sol::table> options) -> bool {
            if (!isPathSafe(path))
                return false;

            std::string namespaceFolder = getNamespace(lua, options);
            if (!isPathSafe(namespaceFolder))
                return false;

            return std::filesystem::exists(baseDir / namespaceFolder / normalizePath(path));
        };

        api["deleteFile"] = [baseDir, getNamespace](sol::this_state lua, std::string_view path,
                                sol::optional<sol::table> options) -> sol::variadic_results {
            sol::variadic_results results;

            if (!isPathSafe(path))
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidPath)));
                return results;
            }

            if (!isExtensionAllowed(path))
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidExtension)));
                return results;
            }

            std::string namespaceFolder = getNamespace(lua, options);
            if (namespaceFolder.empty())
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrNoNamespace)));
                return results;
            }

            if (!isPathSafe(namespaceFolder))
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string(sErrInvalidNamespace)));
                return results;
            }

            std::filesystem::path fullPath = baseDir / namespaceFolder / normalizePath(path);

            try
            {
                if (!std::filesystem::exists(fullPath))
                {
                    results.push_back(sol::make_object(lua, false));
                    results.push_back(sol::make_object<std::string>(lua, "File does not exist"));
                    return results;
                }

                if (!std::filesystem::is_regular_file(fullPath))
                {
                    results.push_back(sol::make_object(lua, false));
                    results.push_back(sol::make_object<std::string>(lua, "Path is not a regular file"));
                    return results;
                }

                std::filesystem::remove(fullPath);
                results.push_back(sol::make_object(lua, true));
                return results;
            }
            catch (const std::exception& e)
            {
                results.push_back(sol::make_object(lua, false));
                results.push_back(sol::make_object<std::string>(lua, std::string("Error: ") + e.what()));
                return results;
            }
        };

        api["listFiles"] = [baseDir, getNamespace](sol::this_state lua, sol::optional<std::string_view> pathOpt,
                               sol::optional<sol::table> options) {
            std::string_view path = pathOpt.value_or("");

            if (!path.empty() && !isPathSafe(path))
                throw std::runtime_error(std::string(sErrInvalidPath));

            std::string namespaceFolder = getNamespace(lua, options);
            if (namespaceFolder.empty())
                throw std::runtime_error(std::string(sErrNoNamespace));

            if (!isPathSafe(namespaceFolder))
                throw std::runtime_error(std::string(sErrInvalidNamespace));

            std::filesystem::path nsDir = baseDir / namespaceFolder;
            std::filesystem::path fullPath = path.empty() ? nsDir : nsDir / normalizePath(path);

            auto entries = std::make_shared<std::vector<std::string>>();
            auto it = std::make_shared<std::size_t>(0);

            if (std::filesystem::exists(fullPath) && std::filesystem::is_directory(fullPath))
            {
                for (const auto& entry : std::filesystem::directory_iterator(fullPath))
                {
                    if (entry.is_regular_file())
                        entries->push_back(entry.path().filename().string());
                }
            }

            return sol::as_function([entries, it](sol::this_state lua) -> sol::object {
                if (*it >= entries->size())
                    return sol::nil;
                return sol::make_object<std::string>(lua, (*entries)[(*it)++]);
            });
        };

        api["getBasePath"]
            = [baseDir, getNamespace](sol::this_state lua, sol::optional<sol::table> options) -> std::string {
            std::string namespaceFolder = getNamespace(lua, options);
            return (baseDir / namespaceFolder).generic_string();
        };

        api["getNamespace"]
            = [getNamespace](sol::this_state lua) -> std::string { return getNamespace(lua, sol::nullopt); };

        Log(Debug::Info) << "openmw.modio package initialized with " << api.size() << " functions";

        return LuaUtil::makeReadOnly(api);
    }
}
