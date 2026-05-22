#ifndef MWLUA_MAGICBINDINGS_H
#define MWLUA_MAGICBINDINGS_H

#include <sol/forward.hpp>

#include "../mwmechanics/activespells.hpp"

#include "objectvariant.hpp"

namespace MWLua
{
    struct Context;

    sol::table initCoreMagicBindings(const Context& context);
    void addActorMagicBindings(sol::table& actor, const Context& context);

    struct ActiveSpell
    {
        ObjectVariant mActor;
        MWMechanics::ActiveSpells::ActiveSpellParams mParams;
    };
}

#endif // MWLUA_MAGICBINDINGS_H
