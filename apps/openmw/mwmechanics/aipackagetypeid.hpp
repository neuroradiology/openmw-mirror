#ifndef GAME_MWMECHANICS_AIPACKAGETYPEID_H
#define GAME_MWMECHANICS_AIPACKAGETYPEID_H

#include <string_view>

namespace MWMechanics
{
    /// Enumerates the various AITypes available
    enum class AiPackageTypeId
    {
        None = -1,
        Wander = 0,
        Travel = 1,
        Escort = 2,
        Follow = 3,
        Activate = 4,

        // These 5 are not really handled as Ai Packages in the MW engine
        // For compatibility do *not* return these in the getCurrentAiPackage script function..
        Combat = 5,
        Pursue = 6,
        AvoidDoor = 7,
        Face = 8,
        Breathe = 9,
        InternalTravel = 10,
        Cast = 11
    };

    inline std::string_view toString(AiPackageTypeId type)
    {
        switch (type)
        {
            case AiPackageTypeId::Wander:
                return "Wander";
            case AiPackageTypeId::Travel:
                return "Travel";
            case AiPackageTypeId::Escort:
                return "Escort";
            case AiPackageTypeId::Follow:
                return "Follow";
            case AiPackageTypeId::Activate:
                return "Activate";
            case AiPackageTypeId::Combat:
                return "Combat";
            case AiPackageTypeId::Pursue:
                return "Pursue";
            case AiPackageTypeId::AvoidDoor:
                return "AvoidDoor";
            case AiPackageTypeId::Face:
                return "Face";
            case AiPackageTypeId::Breathe:
                return "Breathe";
            case AiPackageTypeId::InternalTravel:
                return "InternalTravel";
            case AiPackageTypeId::Cast:
                return "Cast";
            case AiPackageTypeId::None:
            default:
                return "Unknown";
        }
    }
}

#endif
