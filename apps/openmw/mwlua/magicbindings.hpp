#ifndef MWLUA_MAGICBINDINGS_H
#define MWLUA_MAGICBINDINGS_H

#include <sol/forward.hpp>

#include <components/esm3/effectlist.hpp>

#include "context.hpp"

namespace MWLua
{
    sol::table initCoreMagicBindings(const Context& context);
    void addActorMagicBindings(sol::table& actor, const Context& context);
    ESM::IndexedENAMstruct tableToEffectParam(const sol::table& effectTable);
}

#endif // MWLUA_MAGICBINDINGS_H
