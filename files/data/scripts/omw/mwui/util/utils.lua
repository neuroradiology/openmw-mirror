local async = require('openmw.async')
local core = require('openmw.core')
local util = require('openmw.util')
local types = require('openmw.types')
local auxUi = require('openmw_aux.ui')
local auxUtil = require('openmw_aux.util')
local ui = require('openmw.ui')
local I = require('openmw.interfaces')

local Actor = types.Actor
local Apparatus = types.Apparatus
local Potion = types.Potion
local Armor = types.Armor
local Book = types.Book
local Weapon = types.Weapon
local Clothing = types.Clothing
local Ingredient = types.Ingredient
local Light = types.Light
local Miscellaneous = types.Miscellaneous
local Lockpick = types.Lockpick
local Repair = types.Repair
local Probe = types.Probe
local Item = types.Item


local Utils = {}

Utils.shallowMerge = function(t1, t2)
    t1 = auxUtil.shallowCopy(t1)
    for k, v in pairs(t2) do
        t1[k] = v
    end
    return t1
end

function Utils.getAnyRecord(id)
    -- We do not have a convenient way to translate a record ID to a record without knowing its type.
    -- So iterate over all existing types until we find the right one
    for _, t in pairs(types) do
        if t.record then
            local record = t.record(id)
            if record then
                if record.enchant then
                    return record, t, core.magic.enchantments.records[record.enchant]
                else
                    return record, t, nil
                end
            end
        end
    end
    for _, t in pairs({core.magic.spells, core.magic.enchantments}) do
        local record = t.record(id)
        if record then
            return record, t, nil
        end
    end
end

-- Convenience function to generate a complete description of any record or gameObject
Utils.describe = function(itemOrId)
    local item = nil
    local record = nil
    local enchantment = nil
    local id = nil
    local t = nil
    if type(itemOrId) == 'string' then
        record, t, enchantment = Utils.getAnyRecord(itemOrId)
        id = itemOrId
    else
        record = itemOrId.type.record(itemOrId)
        t = itemOrId.type
        item = itemOrId
        id = item.recordId
        if record.enchant then
            enchantment = core.magic.enchantments.records[record.enchant]
        end
    end
    return {
        item = item,
        record = record,
        enchantment = enchantment,
        id = id,
        type = t,
    }
end

-- Translate the given ID into a magic record, meaning a record with an .effects member.
-- For example, if id is the record ID of an armor, this will find the corresponding ESM3_Enchantment record
Utils.getMagicRecord = function(id)
    -- Try spell/enchantment tables
    local record = core.magic.spells.records[id]
    if record then
        return record
    end
    record = core.magic.enchantments.records[id]
    if record then
        return record
    end

    -- Enchanted items
    for _, enchantable in pairs({ Armor, Weapon, Clothing, Book }) do
        record = enchantable.record(id)
        if record and record.enchant then
            return core.magic.enchantments.records[record.enchant]
        end
    end

    -- Try potion/ingredient
    for _, type in ipairs ({Potion, Ingredient}) do
        record = Potion.record(id)
        if record then
            return record
        end
        record = Ingredient.record(id)
        if record then
            return record
        end
    end

    print('Warning: No such spell: '..tostring(id))
end

local function asRecord(itemOrId)
    if type(itemOrId) == 'string' then
        return Utils.getAnyRecord(itemOrId)
    end
    return itemOrId.type.record(itemOrId)
end

Utils.getItemIcon = function(itemOrId)
    return asRecord(itemOrId).icon
end

Utils.getItemName = function(itemOrId)
    return asRecord(itemOrId).name
end

Utils.getSpellIcon = function(id)
    -- TODO: Do spells always just use the icon of the first spell?
    local record = Utils.getMagicRecord(id)
    local effect = record.effects[1].effect
    if not effect.icon then
        return core.stats.Skill.record(effect.school).icon
    end
    return effect.icon
end

Utils.getUnarmedIcon = function()
    return 'icons/k/stealth_handtohand.dds'
end

Utils.itemTypeOrder = {
    [Weapon] = 1,
    [Armor] = 2,
    [Clothing] = 3,
    [Potion] = 4,
    [Ingredient] = 5,
    [Apparatus] = 6,
    [Book] = 7,
    [Light] = 8,
    [Miscellaneous] = 9,
    [Lockpick] = 10,
    [Repair] = 11,
    [Probe] = 12,
}

Utils.itemTypesInOrder = {
    Weapon,
    Armor,
    Clothing,
    Potion,
    Ingredient,
    Apparatus,
    Book,
    Light,
    Miscellaneous,
    Lockpick,
    Repair,
    Probe
}

local equippableTypes = {
    [Weapon] = true,
    [Armor] = true,
    [Clothing] = true,
    [Light] = true,
    [Lockpick] = true,
    [Probe] = true,
}

local usableTypes = {
    [Potion] = true,
    [Ingredient] = true,
    [Apparatus] = true,
    [Book] = true,
    [Repair] = true,
}

local armorToEquipmentSlot = {
    [Armor.TYPE.Boots] = Actor.EQUIPMENT_SLOT.Boots,
    [Armor.TYPE.Cuirass] = Actor.EQUIPMENT_SLOT.Cuirass,
    [Armor.TYPE.Greaves] = Actor.EQUIPMENT_SLOT.Greaves,
    [Armor.TYPE.Helmet] = Actor.EQUIPMENT_SLOT.Helmet,
    [Armor.TYPE.LBracer] = Actor.EQUIPMENT_SLOT.LeftGauntlet,
    [Armor.TYPE.LGauntlet] = Actor.EQUIPMENT_SLOT.LeftGauntlet,
    [Armor.TYPE.LPauldron] = Actor.EQUIPMENT_SLOT.LeftPauldron,
    [Armor.TYPE.RBracer] = Actor.EQUIPMENT_SLOT.RightGauntlet,
    [Armor.TYPE.RGauntlet] = Actor.EQUIPMENT_SLOT.RightGauntlet,
    [Armor.TYPE.RPauldron] = Actor.EQUIPMENT_SLOT.RightPauldron,
    [Armor.TYPE.Shield] = Actor.EQUIPMENT_SLOT.CarriedLeft,
}

local clothingToEquipmentSlot = {
    [Clothing.TYPE.Amulet] = Actor.EQUIPMENT_SLOT.Amulet,
    [Clothing.TYPE.Belt] = Actor.EQUIPMENT_SLOT.Belt,
    [Clothing.TYPE.LGlove] = Actor.EQUIPMENT_SLOT.LeftGauntlet,
    [Clothing.TYPE.Pants] = Actor.EQUIPMENT_SLOT.Pants,
    [Clothing.TYPE.RGlove] = Actor.EQUIPMENT_SLOT.RightGauntlet,
    [Clothing.TYPE.Ring] = {Actor.EQUIPMENT_SLOT.LeftRing, Actor.EQUIPMENT_SLOT.RightRing},
    [Clothing.TYPE.Robe] = Actor.EQUIPMENT_SLOT.Robe,
    [Clothing.TYPE.Shirt] = Actor.EQUIPMENT_SLOT.Shirt,
    [Clothing.TYPE.Shoes] = Actor.EQUIPMENT_SLOT.Boots,
    [Clothing.TYPE.Skirt] = Actor.EQUIPMENT_SLOT.Skirt,
}

local weaponToEquipmentSlot = {
    [Weapon.TYPE.Arrow] = Actor.EQUIPMENT_SLOT.Ammunition,
    [Weapon.TYPE.Bolt] = Actor.EQUIPMENT_SLOT.Ammunition,
}

local function findFirstEmpty(self, slots)
    local equipment = Actor.getEquipment(self)
    for _, slot in ipairs(slots) do
        if not Actor.getEquipment(self, slot) then
            return slot
        end
    end
end

local function clothingSlot(self, item)
    local slot = clothingToEquipmentSlot[item.type.record(item)]
    if type(slot) == 'table' then
        slot = findFirstEmpty(slot) or slot[1]
    end
    return slot
end

Utils.equipmentSlot = {
    [Weapon] = function(self, item) return weaponToEquipmentSlot[item.type.record(item).type] or Actor.EQUIPMENT_SLOT.CarriedRight end,
    [Armor] = function(self, item) return armorToEquipmentSlot[item.type.record(item).type] end,
    [Clothing] = clothingSlot,
    [Light] = function(self, item) return Actor.EQUIPMENT_SLOT.CarriedLeft end,
    [Lockpick] = function(self, item) return Actor.EQUIPMENT_SLOT.CarriedRight end,
    [Probe] = function(self, item) return Actor.EQUIPMENT_SLOT.CarriedRight end,
}

-- Returns a table mapping equipment id to whether an item is equipped or not
-- allowing easy lookup of whether an item is equipped or not
function Utils.equipmentIds(actor)
    local equipmentIds = {}
    for _, item in pairs(Actor.getEquipment(actor)) do
        equipmentIds[item.id] = true
    end
    return equipmentIds
end

function Utils.concatenateArrays(a1, a2)
    local a = {}
    for _, v in ipairs(a1) do
        a[#a+1] = v
    end
    for _, v in ipairs(a2) do
        a[#a+1] = v
    end
    return a
end

-- Returns all inventory items sorted same as vanilla:
-- Sorting by
--   1. Equipped first
--   2. Type
--   3. Name
--   4. Enchanted first
--   5. Charge remaining
--   6. Condition remaining
--   7. Remaining time
--   8. Value
--   9. Weight
--   10. ID (If everything else is identical, but they're not the same item anyway)
Utils.sortInventoryItems = function(items, actor)
    local equipmentIds = {}
    if actor then
        equipmentIds = Utils.equipmentIds(actor)
    end
    table.sort(items, function(item1, item2)
        -- 1. Equipped first
        if equipmentIds[item1.id] ~= equipmentIds[item2.id] then
            return equipmentIds[item1.id]
        end

        --2. Type
        if item1.type ~= item2.type then
            return Utils.itemTypeOrder[item1.type] < Utils.itemTypeOrder[item2.type]
        end

        local r1 = item1.type.record(item1)
        local r2 = item2.type.record(item2)

        -- 3. Sort by name
        if r1.name ~= r2.name then
            return r1.name < r2.name
        end

        -- 4. Enchanted first
        if (not r1.enchant) ~= (not r2.enchant) then
            return r1.enchant ~= nil
        end

        local itemData1 = Item.itemData(item1)
        local itemData2 = Item.itemData(item2)
        -- 5. Charge remaining
        if r1.enchant then
            -- We know from 4. that both have enchantments
            local charge1 = itemData1.enchantmentCharge or 0
            local charge2 = itemData2.enchantmentCharge or 0
            if charge1 ~= charge2 then
                return charge1 > charge2
            end
        end

        -- 6. Remaining condition
        if itemData1.condition ~= itemData2.condition then
            return (itemData1.condition or 0) > (itemData2.condition or 0)
        end

        -- 7. Remaining time (bound weapons)
        -- Not implemented

        -- 8. Value
        if r1.value ~= r2.value then
            return (r1.value or 0) > (r2.value or 0)
        end

        -- 9. weight
        if r1.weight ~= r2.weight then
            return (r1.weight or 0) > (r2.weight or 0)
        end

        return r1.id < r2.id
    end)
end

Utils.sortedInventory = function(actor)
    local inventory  = Actor.inventory(actor)
    local items = {}

    for _, item in ipairs(inventory:getAll()) do
        items[#items+1] = item
    end
    local equipmentIds = Utils.equipmentIds(actor)

    Utils.sortInventoryItems(items, actor)

    return items
end

local selectableEnchantmentTypes = {
    [core.magic.ENCHANTMENT_TYPE.CastOnUse] = true,
    [core.magic.ENCHANTMENT_TYPE.CastOnce] = true,
}
function Utils.getAllMagicItemsInInventory(actor)
    local enchantableItemTypesInOrder = {
        Weapon,
        Armor,
        Clothing,
        Book,
    }
    local inventory  = Actor.inventory(actor)
    local items = {}

    for _, t in ipairs(enchantableItemTypesInOrder) do
        for _, item in ipairs(inventory:getAll(t)) do
            local desc = Utils.describe(item)
            if desc.enchantment and selectableEnchantmentTypes[desc.enchantment.type] then
                items[#items+1] = item
            end
        end
    end
    -- Note: intentionally not passing actor here to prevent sorting by equipped
    Utils.sortInventoryItems(items, nil)
    return items
end

function Utils.getSpellsByType(actor, type)
    local spells = Actor.spells(actor)
    local result = {}
    for _, v in ipairs(spells) do
        if v.type == type then
            result[#result+1] = v.id
        end
    end
    return result
end

function Utils.getAllPowers(actor)
    return Utils.getSpellsByType(actor, core.magic.SPELL_TYPE.Power)
end

function Utils.getAllNormalSpells(actor)
    return Utils.getSpellsByType(actor, core.magic.SPELL_TYPE.Spell)
end

function Utils.findNextItemInInventory(actor, recordId)
    -- TODO: A bit overkill
    local inventory = Utils.sortedInventory(actor)
    for _, item in ipairs(inventory) do
        if item.recordId == recordId then
            return item
        end
    end
end

function Utils.itemIsInInventory(actor, item)
    for _, item2 in ipairs(Actor.inventory(actor):getAll(item.type)) do
        if item.id == item2.id then
            return true
        end
    end
    return false
end

function Utils.useFromInventory(self, item)
    if equippableTypes[item.type] then
        local slot = Utils.equipmentSlot[item.type](self, item)
        local equipment = Actor.getEquipment(self)
        equipment[slot] = item
        Actor.setEquipment(self, equipment)
    else
        -- Try and use it
        core.sendGlobalEvent('UseItem', {
            object = item,
            actor = self,
            -- No idea what this does
            --force = true
        })
    end
end


local widgetProps = {
        "propagateEvents",
        "position",
        "size",
        "relativePosition",
        "relativeSize",
        "anchor",
        "visible",
        "pointer",
        "alpha",
        "inheritAlpha",
    }
local flexProps = Utils.shallowMerge({
        "horizontal",
        "autoSize",
        "arrange",
        "align"
    },
    widgetProps)
local containerProps = widgetProps
local imageProps = Utils.shallowMerge({
        "resource",
        "tileH",
        "tileV",
        "color"
    },
    widgetProps)
local textProps = Utils.shallowMerge({
        "text",
        "textSize",
        "textColor",
        "wordWrap",
        "textAlignH",
        "textAlignV",
        "multiline",
        "readOnly",
        "autoSize",
        "textShadow",
        "textShadowColor"
    },
    widgetProps)
local textEditProps = Utils.shallowMerge({
        "text",
        "textSize",
        "textColor",
        "wordWrap",
        "textAlignH",
        "textAlignV",
        "multiline",
        "readOnly",
        "autoSize"
    },
    widgetProps)
local windowProps = Utils.shallowMerge({
        "caption",
    },
    widgetProps)

local baseEvents = {
    'keyPress',
    'keyRelease',
    'mouseMove',
    'mouseClick',
    'mouseDoubleClick',
    'mousePress',
    'mouseRelease',
    'focusGain',
    'focusLoss',
    'textInput',
}

local baseProps = {
    [ui.TYPE.Widget] = widgetProps,
    [ui.TYPE.Flex] = flexProps,
    [ui.TYPE.Container] = containerProps,
    [ui.TYPE.Image] = imageProps,
    [ui.TYPE.Text] = textProps,
    [ui.TYPE.TextEdit] = textEditProps,
    [ui.TYPE.Window] = windowProps,
}

function Utils.defineWidget(widgetOptions)
    local baseType = widgetOptions.baseType or ui.TYPE.Widget

    local constructor = function(options)
        if not options then
            error('options must not be nil')
        end
        I.Debug.validateLayout(baseProps[baseType], widgetOptions.props, options)
        local widget = setmetatable({
            element = ui.create{
            type = baseType
        }},{
            __index = options
        })
        function widget:type()
            return widgetOptions.typename
        end
        function widget:update()
            local layout = self.element.layout
            if self.props then
                layout.props = layout.props or {}
                for _, key in ipairs(baseProps[baseType]) do
                    layout.props[key] = self.props[key]
                end
            end
            if self.events then
                layout.events = layout.events or {}
                for _, key in ipairs(baseEvents) do
                    layout.events[key] = self.events[key]
                end
            end
            layout.name = self.name
            layout.layer = self.layer
            layout.userData = self.userData
            if widgetOptions.update then
                widgetOptions.update(self)
            end
            self.element:update()
        end
        function widget:destroy()
            if widgetOptions.destroy then
                widgetOptions.destroy(self)
            else
                auxUi.deepDestroy(self.element)
            end
        end

        if widgetOptions.init then
            widgetOptions.init(widget)
        end

        widget:update()
        return widget
    end

    return setmetatable({}, {
        __call = function(self, options)
            return constructor(options)
        end,
    })
end

return Utils
