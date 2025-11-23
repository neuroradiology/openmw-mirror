#ifndef GAME_MWWORLD_ACTIONEQUIP_H
#define GAME_MWWORLD_ACTIONEQUIP_H

#include "action.hpp"

namespace MWWorld
{
    class ActionEquip : public Action
    {
        bool mForce;
        int mCount;

        void executeImp(const Ptr& actor) override;

    public:
        /// @param item to equip
        /// @param count if > 0, only equip this many items from the stack (for stackable items). -1 means equip all.
        ActionEquip(const Ptr& object, bool force = false, int count = -1);
    };
}

#endif
