#ifndef MWLUA_MAGICBINDINGS_H
#define MWLUA_MAGICBINDINGS_H

#include <sol/forward.hpp>

#include "context.hpp"

namespace MWLua
{
    struct SelfObject;

    sol::table initCoreMagicBindings(const Context& context);
    void addActorMagicBindings(sol::table& actor, const Context& context);
    void addSelfMagicBindings(sol::usertype<SelfObject>& selfAPI, const Context& context);
}

#endif // MWLUA_MAGICBINDINGS_H
