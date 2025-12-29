#ifndef OPENMW_COMPONENTS_RESOURCEMANAGER_H
#define OPENMW_COMPONENTS_RESOURCEMANAGER_H

#include <components/files/istreamptr.hpp>

#include <filesystem>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <string_view>
#include <vector>

#include "filemap.hpp"
#include "pathutil.hpp"

namespace VFS
{
    class Archive;
    class File;
    class RecursiveDirectoryRange;

    /// @brief The main class responsible for loading files from a virtual file system.
    /// @par Various archive types (e.g. directories on the filesystem, or compressed archives)
    /// can be registered, and will be merged into a single file tree. If the same filename is
    /// contained in multiple archives, the last added archive will have priority.
    /// @par Most of the methods in this class are considered thread-safe, see each method documentation for details.
    class Manager
    {
    public:
        Manager();

        ~Manager();

        // Empty the file index and unregister archives.
        void reset();

        /// Register the given archive. All files contained in it will be added to the index on the next buildIndex()
        /// call.
        void addArchive(std::unique_ptr<Archive>&& archive);

        /// Build the file index. Should be called when all archives have been registered.
        void buildIndex();

        /// Does a file with this name exist?
        /// @note May be called from any thread once the index has been built.
        bool exists(const Path::Normalized& name) const;

        bool exists(Path::NormalizedView name) const;

        // Returns open file if exists or nullptr.
        Files::IStreamPtr find(Path::NormalizedView name) const;

        /// Retrieve a file by name.
        /// @note Throws an exception if the file can not be found.
        /// @note May be called from any thread once the index has been built.
        Files::IStreamPtr get(const Path::Normalized& name) const;

        Files::IStreamPtr get(Path::NormalizedView name) const;

        std::string getArchive(const Path::Normalized& name) const;

        /// Recursively iterate over the elements of the given path
        /// In practice it return all files of the VFS starting with the given path
        /// @note the path is normalized
        /// @note May be called from any thread once the index has been built.
        RecursiveDirectoryRange getRecursiveDirectoryIterator(std::string_view path) const;

        RecursiveDirectoryRange getRecursiveDirectoryIterator(VFS::Path::NormalizedView path) const;

        RecursiveDirectoryRange getRecursiveDirectoryIterator() const;

        std::filesystem::file_time_type getLastModified(VFS::Path::NormalizedView name) const;
        // Equivalent to std::filesystem::path::stem. The result isn't normalized.
        std::string getStem(VFS::Path::NormalizedView name) const;

        void setWritableBasePath(const std::filesystem::path& path);
        const std::filesystem::path& getWritableBasePath() const { return mWritableBasePath; }
        bool hasWritableDirectory() const { return !mWritableBasePath.empty(); }

        bool registerWritableFile(const Path::Normalized& vfsPath, const std::filesystem::path& fsPath);
        bool removeWritableFile(const Path::Normalized& vfsPath);

    private:
        std::vector<std::unique_ptr<Archive>> mArchives;

        FileMap mIndex;

        std::filesystem::path mWritableBasePath;
        std::map<Path::Normalized, std::unique_ptr<File>, std::less<>> mWritableFiles;
        mutable std::mutex mWritableMutex;

        inline Files::IStreamPtr findNormalized(std::string_view normalizedPath) const;

        /// Retrieve a file by name (name is already normalized).
        /// @note Throws an exception if the file can not be found.
        /// @note May be called from any thread once the index has been built.
        Files::IStreamPtr getNormalized(std::string_view normalizedName) const;
    };

}

#endif
