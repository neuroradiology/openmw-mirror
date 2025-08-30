#include "object.hpp"

namespace MWLua
{
    namespace
    {
        constexpr std::string_view REG_KEY = "LUA_GAMEOBJECTS_REGISTRY";

        inline int64_t toInt64(const ObjectId& id)
        {
            if (id.hasContentFile())
                return static_cast<int64_t>(id.mIndex) | (static_cast<int64_t>(id.mContentFile) << 32);
            else
                return static_cast<int64_t>(id.mIndex) | (static_cast<int64_t>(-id.mContentFile - 1) << 32);
        }

        inline sol::table getRegistry(sol::state_view lua)
        {
            if (sol::object reg = lua.registry()[REG_KEY]; reg.valid()) // LUA_REGISTRYINDEX
                return reg.as<sol::table>();

            sol::table t(lua, sol::create);
            t[sol::metatable_key] = lua.create_table_with("__mode", "v"); // weak table

            lua.registry()[REG_KEY] = t;
            return t;
        }

        template <typename Obj, typename PtrOrId>
        sol::object makeOrGetImpl(PtrOrId input, sol::state_view lua)
        {
            static_assert(std::is_constructible_v<Obj, PtrOrId>);

            ObjectId id;
            if constexpr (std::is_same_v<PtrOrId, MWWorld::Ptr>)
                id = getId(input);
            else
                id = input;

            int64_t key = toInt64(id);
            sol::table registry = getRegistry(lua);
            sol::object existing = registry[key];

            if (existing.valid())
                return existing;

            sol::object obj = sol::make_object(lua, Obj(input));
            registry[key] = obj; // stored in weak table so garbage collector should work on this

            return obj;
        }

    } // namespace

    template <typename Obj, typename ptrOrId>
    sol::object makeOrGet(ptrOrId input, sol::state_view lua)
    {
        return makeOrGetImpl<Obj>(input, lua);
    }

    template sol::object MWLua::makeOrGet<LObject, MWWorld::Ptr>(MWWorld::Ptr, sol::state_view);
    template sol::object MWLua::makeOrGet<LObject, ObjectId>(ObjectId, sol::state_view);
    template sol::object MWLua::makeOrGet<GObject, MWWorld::Ptr>(MWWorld::Ptr, sol::state_view);
    template sol::object MWLua::makeOrGet<GObject, ObjectId>(ObjectId, sol::state_view);
}
