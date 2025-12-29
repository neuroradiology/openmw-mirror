#ifndef MWLUA_VFSBINDINGS_H
#define MWLUA_VFSBINDINGS_H

#include <filesystem>

#include <sol/forward.hpp>

namespace MWLua
{
    struct Context;

    sol::table initVFSPackage(const Context& context, const std::filesystem::path& dataLocalPath);
}

#endif // MWLUA_VFSBINDINGS_H
