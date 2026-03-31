#ifndef OPENMW_APPS_OPENMW_MWLUA_TYPES_INVENTORYPROPERTY_H
#define OPENMW_APPS_OPENMW_MWLUA_TYPES_INVENTORYPROPERTY_H

#include <sol/property.hpp>
#include <sol/usertype.hpp>

#include <components/esm3/loadcont.hpp>
#include <components/lua/util.hpp>

#include "../contentbindings.hpp"

namespace MWLua
{
    struct InventoryItems
    {
        const ESM::InventoryList* mInventory = nullptr;
    };

    namespace InventoryPropertyImpl
    {
        inline void addContainerItemsBindings(sol::state_view lua)
        {
            if (lua["ESM3_InventoryItems"].valid())
                return;

            auto containerItems = lua.new_usertype<InventoryItems>("ESM3_InventoryItems");
            containerItems[sol::meta_function::to_string] = [](const InventoryItems& self) {
                if (self.mInventory == nullptr)
                    return std::string("{InventoryItems: null}");
                return "{InventoryItems: " + std::to_string(self.mInventory->mList.size()) + " items}";
            };
            containerItems[sol::meta_function::length] = [](const InventoryItems& self) -> size_t {
                if (self.mInventory == nullptr)
                    return 0;
                return self.mInventory->mList.size();
            };
            containerItems[sol::meta_function::index]
                = [](const InventoryItems& self, size_t index) -> const ESM::ContItem* {
                if (self.mInventory == nullptr)
                    return nullptr;

                const auto& list = self.mInventory->mList;
                if (index == 0 || index > list.size())
                    return nullptr;

                index = LuaUtil::fromLuaIndex(index);
                return &list[index];
            };
            containerItems[sol::meta_function::ipairs] = lua["ipairsForArray"].template get<sol::function>();
            containerItems[sol::meta_function::pairs] = lua["ipairsForArray"].template get<sol::function>();

            auto contItem = lua.new_usertype<ESM::ContItem>("ESM3_ContItem");
            contItem[sol::meta_function::to_string]
                = [](const ESM::ContItem& item) { return "ESM3_ContItem[" + item.mItem.serializeText() + "]"; };
            contItem["count"] = sol::readonly_property([](const ESM::ContItem& item) { return item.mCount; });
            contItem["id"]
                = sol::readonly_property([](const ESM::ContItem& item) { return item.mItem.serializeText(); });
        }
    }

    template <class T>
    void addInventoryProperty(sol::state_view lua, sol::usertype<T>& recordType)
    {
        InventoryPropertyImpl::addContainerItemsBindings(lua);
        recordType["inventory"] = sol::readonly_property(
            [](const T& recordValue) { return InventoryItems{ .mInventory = &recordValue.mInventory }; });
    }
}

namespace sol
{
    template <>
    struct is_automagical<MWLua::InventoryItems> : std::false_type
    {
    };

    template <>
    struct is_automagical<ESM::ContItem> : std::false_type
    {
    };
}

#endif
