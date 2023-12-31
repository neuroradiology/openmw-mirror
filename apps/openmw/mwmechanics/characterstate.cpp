#include "characterstate.hpp"
#include <components/misc/strings/algorithm.hpp>
namespace MWMechanics
{

    std::string_view upperBodyStateToString(UpperBodyState state)
    {
        switch (state)
        {
            case UpperBodyState::None:
                return "none";
            case UpperBodyState::Equipping:
                return "equipping";
            case UpperBodyState::Unequipping:
                return "unequipping";
            case UpperBodyState::WeaponEquipped:
                return "weaponequipped";
            case UpperBodyState::AttackWindUp:
                return "attackwindup";
            case UpperBodyState::AttackRelease:
                return "attackrelease";
            case UpperBodyState::AttackEnd:
                return "attackend";
            case UpperBodyState::Casting:
                return "casting";
            default:
                return "lua";
        }
        return std::string_view();
    }

    UpperBodyState upperBodyStateFromString(std::string_view state)
    {
        if (Misc::StringUtils::ciEqual(state, "none"))
            return UpperBodyState::None;
        if (Misc::StringUtils::ciEqual(state, "equipping"))
            return UpperBodyState::Equipping;
        if (Misc::StringUtils::ciEqual(state, "unequipping"))
            return UpperBodyState::Unequipping;
        if (Misc::StringUtils::ciEqual(state, "weaponequipped"))
            return UpperBodyState::WeaponEquipped;
        if (Misc::StringUtils::ciEqual(state, "attackwindup"))
            return UpperBodyState::AttackWindUp;
        if (Misc::StringUtils::ciEqual(state, "attackrelease"))
            return UpperBodyState::AttackRelease;
        if (Misc::StringUtils::ciEqual(state, "attackend"))
            return UpperBodyState::AttackEnd;
        if (Misc::StringUtils::ciEqual(state, "casting"))
            return UpperBodyState::Casting;
        return UpperBodyState::Lua;
    }

}
