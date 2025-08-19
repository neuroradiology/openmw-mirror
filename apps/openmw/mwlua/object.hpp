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

        //
        // This allows us to avoid situations like these:
        //
        //  if (dynamic_cast<const GObject*>(&myObject))
        //   return sol::make_object(lua, GObject(my_ptr));
        //  else
        //   return sol::make_object(lua, LObject(my_ptr));
        //
        // Now you can do:
        //  return myObject.makeLuaObjectOfSameClass(lua, my_ptr);
        //
        virtual sol::object makeLuaObjectOfSameClass(const sol::this_state& lua, const MWWorld::Ptr& ptr) const
        {
            throw std::logic_error(
                "Unimplemented function for generic Object class"
                " --- This should not happen, please file a bug report!");
        }
        virtual sol::object makeLuaCellObjectOfSameClass(const sol::this_state& lua, MWWorld::CellStore& cell) const
        {
            throw std::logic_error(
                "Unimplemented function for generic Object class"
                " --- This should not happen, please file a bug report!");
        }

        virtual bool allowsChanges() const { return false; }
        virtual bool canToggleControlSwitches() const { return true; }
        virtual bool canToggleTeleportation() const { return true; }
        virtual bool canChangeCrimeLevel() const { return false; }
        virtual bool canCommitCrime() const { return false; }
        virtual bool canSetBirthSigns() const { return false; }
        virtual bool canModifyOthers() const { return true; }
        virtual bool canSetOwnerOnOthers() const { return false; }
    };

    // Used only in local scripts
    struct LCell
    {
        MWWorld::CellStore* mStore;
    };
    class LObject : public Object
    {
        using Object::Object;

        sol::object makeLuaObjectOfSameClass(const sol::this_state& lua, const MWWorld::Ptr& ptr) const override
        {
            return sol::make_object(lua, LObject(ptr));
        }

        sol::object makeLuaCellObjectOfSameClass(const sol::this_state& lua, MWWorld::CellStore& cell) const override
        {
            return sol::make_object(lua, LCell{ &cell });
        }

        bool canToggleControlSwitches() const override { return false; }
        bool canToggleTeleportation() const override { return false; }
        bool canModifyOthers() const override { return false; }
    };

    // Used only in global scripts
    struct GCell
    {
        MWWorld::CellStore* mStore;
    };
    class GObject : public Object
    {
        using Object::Object;

        bool allowsChanges() const override { return true; }
        bool canToggleControlSwitches() const override { return true; }
        bool canChangeCrimeLevel() const override { return true; }
        bool canCommitCrime() const override { return true; }
        bool canSetBirthSigns() const override { return true; }

        sol::object makeLuaObjectOfSameClass(const sol::this_state& lua, const MWWorld::Ptr& ptr) const override
        {
            return sol::make_object(lua, GObject(ptr));
        }

        sol::object makeLuaCellObjectOfSameClass(const sol::this_state& lua, MWWorld::CellStore& cell) const override
        {
            return sol::make_object(lua, GCell{ &cell });
        }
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
