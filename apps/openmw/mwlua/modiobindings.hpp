#ifndef MWLUA_MODIOBINDINGS_H
#define MWLUA_MODIOBINDINGS_H

#include <filesystem>
#include <sol/forward.hpp>

namespace MWLua
{
    struct Context;

    sol::table initModioPackage(const Context& context, const std::filesystem::path& userDataPath);
}

#endif // MWLUA_MODIOBINDINGS_H
