#ifndef GAME_MWCLASS_ESM4BASE_H
#define GAME_MWCLASS_ESM4BASE_H

#include <algorithm>
#include <cctype>

#include <components/esm4/inventory.hpp>
#include <components/esm4/loadstat.hpp>
#include <components/esm4/loadtree.hpp>
#include <components/misc/strings/algorithm.hpp>

#include "../mwbase/environment.hpp"

#include "../mwgui/tooltips.hpp"

#include "../mwworld/action.hpp"
#include "../mwworld/actionequip.hpp"
#include "../mwworld/cellstore.hpp"
#include "../mwworld/class.hpp"
#include "../mwworld/esmstore.hpp"
#include "../mwworld/inventorystore.hpp"
#include "../mwworld/registeredclass.hpp"

#include "classmodel.hpp"

namespace MWClass
{

    namespace ESM4Impl
    {
        void insertObjectRendering(
            const MWWorld::Ptr& ptr, const std::string& model, MWRender::RenderingInterface& renderingInterface);
        void insertObjectPhysics(const MWWorld::Ptr& ptr, const std::string& model, const osg::Quat& rotation,
            MWPhysics::PhysicsSystem& physics);
        MWGui::ToolTipInfo getToolTipInfo(std::string_view name, int count);

        // We don't handle ESM4 player stats yet, so for resolving levelled object we use an arbitrary number.
        constexpr int sDefaultLevel = 5;

        template <class LevelledRecord, class TargetRecord>
        const TargetRecord* resolveLevelled(const ESM::RefId& id, int level = sDefaultLevel)
        {
            if (id.empty())
                return nullptr;
            const MWWorld::ESMStore* esmStore = MWBase::Environment::get().getESMStore();
            const auto& targetStore = esmStore->get<TargetRecord>();
            const TargetRecord* res = targetStore.search(id);
            if (res)
                return res;
            const LevelledRecord* lvlRec = esmStore->get<LevelledRecord>().search(id);
            if (!lvlRec)
                return nullptr;
            for (const ESM4::LVLO& obj : lvlRec->mLvlObject)
            {
                ESM::RefId candidateId = ESM::FormId::fromUint32(obj.item);
                if (candidateId == id)
                    continue;
                const TargetRecord* candidate = resolveLevelled<LevelledRecord, TargetRecord>(candidateId, level);
                if (candidate && (!res || obj.level <= level))
                    res = candidate;
            }
            return res;
        }

        // TODO: Figure out a better way to find markers and LOD meshes
        inline bool isMarkerModel(std::string_view model)
        {
            return Misc::StringUtils::ciStartsWith(model, "marker");
        }
        inline bool isLodModel(std::string_view model)
        {
            return Misc::StringUtils::ciEndsWith(model, "lod.nif");
        }
    }

    // Base for many ESM4 Classes
    template <typename Record>
    class ESM4Base : public MWWorld::Class
    {
        MWWorld::Ptr copyToCellImpl(const MWWorld::ConstPtr& ptr, MWWorld::CellStore& cell) const override
        {
            const MWWorld::LiveCellRef<Record>* ref = ptr.get<Record>();
            return MWWorld::Ptr(cell.insert(ref), &cell);
        }

    protected:
        explicit ESM4Base(unsigned type)
            : MWWorld::Class(type)
        {
        }

    public:
        void insertObjectRendering(const MWWorld::Ptr& ptr, const std::string& model,
            MWRender::RenderingInterface& renderingInterface) const override
        {
            ESM4Impl::insertObjectRendering(ptr, model, renderingInterface);
        }

        void insertObject(const MWWorld::Ptr& ptr, const std::string& model, const osg::Quat& rotation,
            MWPhysics::PhysicsSystem& physics) const override
        {
            insertObjectPhysics(ptr, model, rotation, physics);
        }

        void insertObjectPhysics(const MWWorld::Ptr& ptr, const std::string& model, const osg::Quat& rotation,
            MWPhysics::PhysicsSystem& physics) const override
        {
            ESM4Impl::insertObjectPhysics(ptr, model, rotation, physics);
        }

        bool hasToolTip(const MWWorld::ConstPtr& ptr) const override { return false; }

        std::string_view getName(const MWWorld::ConstPtr& ptr) const override { return {}; }

        std::string_view getModel(const MWWorld::ConstPtr& ptr) const override
        {
            std::string_view model = getClassModel<Record>(ptr);

            // TODO: There should be a better way to hide markers
            if (ESM4Impl::isMarkerModel(model) || ESM4Impl::isLodModel(model))
                return {};

            return model;
        }
    };

    class ESM4Static final : public MWWorld::RegisteredClass<ESM4Static, ESM4Base<ESM4::Static>>
    {
        friend MWWorld::RegisteredClass<ESM4Static, ESM4Base<ESM4::Static>>;
        ESM4Static()
            : MWWorld::RegisteredClass<ESM4Static, ESM4Base<ESM4::Static>>(ESM4::Static::sRecordId)
        {
        }
    };

    class ESM4Tree final : public MWWorld::RegisteredClass<ESM4Tree, ESM4Base<ESM4::Tree>>
    {
        friend MWWorld::RegisteredClass<ESM4Tree, ESM4Base<ESM4::Tree>>;
        ESM4Tree()
            : MWWorld::RegisteredClass<ESM4Tree, ESM4Base<ESM4::Tree>>(ESM4::Tree::sRecordId)
        {
        }
    };

    // For records with `mFullName` that should be shown as a tooltip.
    // Used for doors, activators, furniture, etc. that have names but are NOT inventory items.
    template <typename Record>
    class ESM4Named : public MWWorld::RegisteredClass<ESM4Named<Record>, ESM4Base<Record>>
    {
    public:
        ESM4Named()
            : MWWorld::RegisteredClass<ESM4Named, ESM4Base<Record>>(Record::sRecordId)
        {
        }

        std::string_view getName(const MWWorld::ConstPtr& ptr) const override
        {
            return ptr.get<Record>()->mBase->mFullName;
        }

        MWGui::ToolTipInfo getToolTipInfo(const MWWorld::ConstPtr& ptr, int count) const override
        {
            return ESM4Impl::getToolTipInfo(getName(ptr), count);
        }

        bool hasToolTip(const MWWorld::ConstPtr& ptr) const override { return !getName(ptr).empty(); }
    };

    // For ESM4 inventory items (weapons, armor, potions, books, etc.)
    // This properly marks items for the Lua API while keeping world objects separate.
    template <typename Record>
    class ESM4Item : public MWWorld::RegisteredClass<ESM4Item<Record>, ESM4Base<Record>>
    {
    public:
        ESM4Item()
            : MWWorld::RegisteredClass<ESM4Item, ESM4Base<Record>>(Record::sRecordId)
        {
        }

        std::string_view getName(const MWWorld::ConstPtr& ptr) const override
        {
            return ptr.get<Record>()->mBase->mFullName;
        }

        MWGui::ToolTipInfo getToolTipInfo(const MWWorld::ConstPtr& ptr, int count) const override
        {
            return ESM4Impl::getToolTipInfo(getName(ptr), count);
        }

        bool hasToolTip(const MWWorld::ConstPtr& ptr) const override { return !getName(ptr).empty(); }

        bool isItem(const MWWorld::ConstPtr&) const override { return true; }

        std::unique_ptr<MWWorld::Action> activate(const MWWorld::Ptr& ptr, const MWWorld::Ptr& actor) const override
        {
            return this->defaultItemActivate(ptr, actor);
        }

        ESM::RefId getEquipmentSkill(const MWWorld::ConstPtr& ptr, bool useLuaInterfaceIfAvailable) const override
        {
            // ESM4 doesn't use Morrowind's skill system, return empty
            return ESM::RefId();
        }

        std::unique_ptr<MWWorld::Action> use(const MWWorld::Ptr& ptr, bool force) const override
        {
            std::unique_ptr<MWWorld::Action> action = std::make_unique<MWWorld::ActionEquip>(ptr, force);
            action->setSound(getUpSoundId(ptr));
            return action;
        }

        const ESM::RefId& getUpSoundId(const MWWorld::ConstPtr& ptr) const override
        {
            // ESM4 doesn't have pickup sounds in the same way as ESM3
            // Return a generic item pickup sound
            static const ESM::RefId sound = ESM::RefId::stringRefId("Item Misc Up");
            return sound;
        }

        const ESM::RefId& getDownSoundId(const MWWorld::ConstPtr& ptr) const override
        {
            static const ESM::RefId sound = ESM::RefId::stringRefId("Item Misc Down");
            return sound;
        }

        int getValue(const MWWorld::ConstPtr& ptr) const override
        {
            const MWWorld::LiveCellRef<Record>* ref = ptr.get<Record>();
            // ESM4 items store value in mData.value (for most item types)
            if constexpr (requires { ref->mBase->mData.value; })
                return static_cast<int>(ref->mBase->mData.value);
            return 0;
        }

        float getWeight(const MWWorld::ConstPtr& ptr) const override
        {
            const MWWorld::LiveCellRef<Record>* ref = ptr.get<Record>();
            // ESM4 items store weight in mData.weight
            if constexpr (requires { ref->mBase->mData.weight; })
                return ref->mBase->mData.weight;
            return 0.0f;
        }

        const std::string& getInventoryIcon(const MWWorld::ConstPtr& ptr) const override
        {
            const MWWorld::LiveCellRef<Record>* ref = ptr.get<Record>();

            // Cache the converted icon path
            static thread_local std::string convertedIcon;

            // Handle different icon field names
            const std::string* sourceIcon = nullptr;
            if constexpr (requires { ref->mBase->mIcon; })
            {
                sourceIcon = &ref->mBase->mIcon;
            }
            else if constexpr (requires { ref->mBase->mIconMale; })
            {
                // For clothing/armor, use male icon as default
                sourceIcon = &ref->mBase->mIconMale;
            }

            if (sourceIcon && !sourceIcon->empty())
            {
                // ESM4 icon paths use backslashes and need conversion to VFS format
                convertedIcon = *sourceIcon;

                // Convert backslashes to forward slashes
                std::replace(convertedIcon.begin(), convertedIcon.end(), '\\', '/');

                // Convert to lowercase
                std::transform(convertedIcon.begin(), convertedIcon.end(), convertedIcon.begin(), ::tolower);

                // Prepend textures/ if starting with interface/
                if (convertedIcon.find("interface/icons/") == 0)
                {
                    convertedIcon = "textures/interface/icons/" + convertedIcon.substr(16);
                }

                return convertedIcon;
            }

            static const std::string empty;
            return empty;
        }

        std::pair<std::vector<int>, bool> getEquipmentSlots(const MWWorld::ConstPtr& ptr) const override
        {
            const MWWorld::LiveCellRef<Record>* ref = ptr.get<Record>();
            std::vector<int> slots;
            bool stack = false;

            // Handle weapons
            if constexpr (std::is_same_v<Record, ESM4::Weapon>)
            {
                // All weapons equip in right hand
                slots.push_back(int(MWWorld::InventoryStore::Slot_CarriedRight));
                return { slots, stack };
            }

            // Handle armor/clothing
            if constexpr (std::is_same_v<Record, ESM4::Armor> || std::is_same_v<Record, ESM4::Clothing>)
            {
                std::uint32_t armorFlags = 0;
                if constexpr (requires { ref->mBase->mArmorFlags; })
                    armorFlags = ref->mBase->mArmorFlags;
                else if constexpr (requires { ref->mBase->mFlags; })
                    armorFlags = ref->mBase->mFlags;

                // ESM4 armor slot flags mapping
                if (armorFlags & 0x00000001) // Head
                    slots.push_back(int(MWWorld::InventoryStore::Slot_Helmet));
                if (armorFlags & 0x00000004) // Upper body
                    slots.push_back(int(MWWorld::InventoryStore::Slot_Cuirass));
                if (armorFlags & 0x00000008) // Left hand
                    slots.push_back(int(MWWorld::InventoryStore::Slot_LeftGauntlet));
                if (armorFlags & 0x00000010) // Right hand
                    slots.push_back(int(MWWorld::InventoryStore::Slot_RightGauntlet));
                if (armorFlags & 0x00000100) // Amulet
                    slots.push_back(int(MWWorld::InventoryStore::Slot_Amulet));

                return { slots, stack };
            }

            // Handle ammunition (stacks)
            if constexpr (std::is_same_v<Record, ESM4::Ammunition>)
            {
                slots.push_back(int(MWWorld::InventoryStore::Slot_Ammunition));
                stack = true;
                return { slots, stack };
            }

            return { slots, stack };
        }
    };
}

#endif // GAME_MWCLASS_ESM4BASE_H
