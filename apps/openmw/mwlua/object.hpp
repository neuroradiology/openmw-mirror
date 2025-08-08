#ifndef MWLUA_OBJECT_H
#define MWLUA_OBJECT_H

#include <stdexcept>

#include <sol/sol.hpp>

#include <components/esm3/cellref.hpp>

#include "../mwworld/ptr.hpp"

namespace MWLua
{
    // ObjectId is a unique identifier of a game object.
    // It can change only if the order of content files was change.
    using ObjectId = ESM::RefNum;
    inline ObjectId getId(const MWWorld::Ptr& ptr)
    {
        return ptr.getCellRef().getRefNum();
    }

    // Lua scripts can't use MWWorld::Ptr directly, because lifetime of a script can be longer than lifetime of Ptr.
    // `GObject` and `LObject` are intended to be passed to Lua as a userdata.
    // It automatically updates the underlying Ptr when needed.
    class Object : public MWWorld::SafePtr
    {
    public:
        using SafePtr::SafePtr;
        const MWWorld::Ptr& ptr() const
        {
            const MWWorld::Ptr& res = ptrOrEmpty();
            if (res.isEmpty())
                throw std::runtime_error("Object is not available: " + id().toString());
            return res;
        }

        virtual bool allowsQuestChanges() const { return false; }
        virtual bool canToggleControlSwitches() const { return false; }
        virtual bool canToggleTeleportation() const { return false; }
        virtual bool canChangeCrimeLevel() const { return false; }
        virtual bool canCommitCrime() const { return false; }
        virtual bool canSetBirthSigns() const { return false; }
    };

    // Used only in local scripts
    struct LCell
    {
        MWWorld::CellStore* mStore;
    };
    class LObject : public Object
    {
        using Object::Object;

        virtual bool canToggleControlSwitches() const override { return false; }
        virtual bool canToggleTeleportation() const override { return false; }
    };

    // Used only in global scripts
    struct GCell
    {
        MWWorld::CellStore* mStore;
    };
    class GObject : public Object
    {
        using Object::Object;

        virtual bool allowsQuestChanges() const override { return true; }
        virtual bool canToggleControlSwitches() const override { return true; }
        virtual bool canChangeCrimeLevel() const override { return true; }
        virtual bool canCommitCrime() const override { return true; }
        virtual bool canSetBirthSigns() const override { return true; };
    };

    using ObjectIdList = std::shared_ptr<std::vector<ObjectId>>;
    template <typename Obj>
    struct ObjectList
    {
        ObjectIdList mIds;
    };
    using GObjectList = ObjectList<GObject>;
    using LObjectList = ObjectList<LObject>;

    template <typename Obj>
    struct Inventory
    {
        Obj mObj;
    };

    template <typename Obj>
    struct Owner
    {
        Obj mObj;
    };
}

#endif // MWLUA_OBJECT_H
