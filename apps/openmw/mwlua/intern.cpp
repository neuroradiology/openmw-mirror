#include "object.hpp"

namespace MWLua
{
    namespace
    {
        template <typename T>
        inline constexpr bool is_gameObject = std::is_same_v<LObject, T> || std::is_same_v<GObject, T>;
        template <typename T>
        inline constexpr bool is_cell = std::is_same_v<LCell, T> || std::is_same_v<GCell, T>;

        constexpr std::string_view gameObjects = "LUA_GAMEOBJECTS_REGISTRY";
        constexpr std::string_view cells = "LUA_CELLS_REGISTRY";

        inline constexpr uint64_t toUInt64(const ObjectId& id)
        {
            if (id.hasContentFile())
                return id.mIndex | (static_cast<uint64_t>(id.mContentFile) << 24);
            else
                return id.mIndex | (static_cast<uint64_t>(-id.mContentFile - 1) << 32);
        }

        inline sol::table getRegistry(std::string_view key, sol::state_view lua)
        {
            if (sol::object reg = lua.registry()[key]; reg.valid()) // LUA_REGISTRYINDEX
                return reg.as<sol::table>();

            sol::table t(lua, sol::create);
            t[sol::metatable_key] = lua.create_table_with("__mode", "v"); // weak table

            lua.registry()[key] = t;
            return t;
        }

        template <typename userT, typename ArgT>
        sol::object makeOrGetImpl(ArgT arg, sol::state_view lua)
        {
            static_assert(std::is_constructible_v<userT, ArgT>);

            sol::table registry;
            sol::object key;

            if constexpr (is_gameObject<userT>)
            {
                registry = getRegistry(gameObjects, lua);
                if constexpr (std::is_same_v<ArgT, MWWorld::Ptr>)
                    key = sol::make_object(lua, toUInt64(getId(arg)));
                else
                    key = sol::make_object(lua, toUInt64(arg));
            }
            else if constexpr (is_cell<userT>)
            {
                registry = getRegistry(cells, lua);
                key = sol::make_object(lua, sol::make_light(arg));
            }
            // else compile error

            sol::object existing = registry[key];
            if (existing.valid())
                return existing;

            sol::object obj = sol::make_object(lua, userT(arg));
            registry[key] = obj; // stored in weak table so garbage collector should work on this
            return obj;
        }

    } // namespace

    template <typename userT, typename ArgT>
    sol::object makeOrGet(ArgT arg, sol::state_view lua)
    {
        return makeOrGetImpl<userT>(arg, lua);
    }

    // Game Objects
    template sol::object MWLua::makeOrGet<LObject, MWWorld::Ptr>(MWWorld::Ptr, sol::state_view);
    template sol::object MWLua::makeOrGet<LObject, ObjectId>(ObjectId, sol::state_view);
    template sol::object MWLua::makeOrGet<GObject, MWWorld::Ptr>(MWWorld::Ptr, sol::state_view);
    template sol::object MWLua::makeOrGet<GObject, ObjectId>(ObjectId, sol::state_view);

    // Cells
    template sol::object MWLua::makeOrGet<LCell, MWWorld::CellStore*>(MWWorld::CellStore*, sol::state_view);
    template sol::object MWLua::makeOrGet<GCell, MWWorld::CellStore*>(MWWorld::CellStore*, sol::state_view);
}
