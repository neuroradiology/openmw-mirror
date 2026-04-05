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

Utils.deepCopy = function(tbl)
    if type(tbl) ~= 'table' then return tbl end
    local copy = {}
    for k, v in pairs(tbl) do
        if type(v) == 'table' then
            copy[k] = Utils.deepCopy(v)
        else
            copy[k] = v
        end
    end
    return copy
end

Utils.shallowCopy = auxUtil.shallowCopy

Utils.deepPrint = function(tbl, indent)
    indent = indent or 0
    local toprint = string.rep(" ", indent) .. "{\n"
    indent = indent + 2 
    pcall(function() for k, v in pairs(tbl) do
            toprint = toprint .. string.rep(" ", indent)
            if (type(k) == "number") then
                toprint = toprint .. "[" .. k .. "] = "
            elseif (type(k) == "string") then
                toprint = toprint  .. k ..  " = "
            end
            if (type(v) == "number") then
                toprint = toprint .. v .. ",\n"
            elseif (type(v) == "string") then
                toprint = toprint .. "\"" .. v .. "\",\n"
            elseif (type(v) == "table") then
                toprint = toprint .. Utils.deepPrint(v, indent + 2) .. ",\n"
            else
                toprint = toprint .. "\"" .. tostring(v) .. "\",\n"
            end
        end
    end)
    toprint = toprint .. string.rep(" ", indent-2) .. "}"
    return toprint
end

Utils.uiDeepPrint = function(layoutOrElement, lvl)
    lvl = lvl or 0
    local isElement = type(layoutOrElement) == 'userdata'
    local layout = isElement and layoutOrElement.layout or layoutOrElement
    if layout.name then
        print(string.rep('-', lvl), layoutOrElement, layout.name)
    end
    if layout.content then
        for _, child in pairs(layout.content) do
            Utils.uiDeepPrint(child, lvl + 1)
        end
    end
end

-- Checks if two tables contain the same elements (ignoring order)
Utils.tableEquals = function(t1, t2)
    if type(t1) ~= "table" or type(t2) ~= "table" then
        return t1 == t2
    end
    local t1Keys = {}
    local t2Keys = {}
    for k in pairs(t1) do table.insert(t1Keys, k) end
    for k in pairs(t2) do table.insert(t2Keys, k) end
    table.sort(t1Keys)
    table.sort(t2Keys)
    if #t1Keys ~= #t2Keys then return false end
    for i = 1, #t1Keys do
        if t1Keys[i] ~= t2Keys[i] then return false end
        if not Utils.tableEquals(t1[t1Keys[i]], t2[t2Keys[i]]) then return false end
    end
    return true
end

Utils.mapEquals = function(m1, m2)
    for k, v in pairs(m1) do
        if type(v) == 'table' and type(m2[k]) == 'table' then
            if not Utils.mapEquals(v, m2[k]) then
                return false
            end
        else
            if m2[k] ~= v then
                return false
            end
        end
    end
    for k, v in pairs(m2) do
        if type(v) == 'table' and type(m1[k]) == 'table' then
            if not Utils.mapEquals(v, m1[k]) then
                return false
            end
        else
            if m1[k] ~= v then
                return false
            end
        end
    end
    return true
end

Utils.roundToPlaces = function(num, places)
    local mult = 10^(places or 0)
    return math.floor(num * mult + 0.5) / mult
end

Utils.colorFromGMST = function(gmst)
    local colorString = core.getGMST(gmst)
    local numberTable = {}
    for numberString in colorString:gmatch("([^,]+)") do
        if #numberTable == 3 then break end
        local number = tonumber(numberString:match("^%s*(.-)%s*$"))
        if number then
            table.insert(numberTable, number / 255)
        end
    end

    if #numberTable < 3 then error('Invalid color GMST name: ' .. gmst) end

    return util.color.rgb(table.unpack(numberTable))
end

-- Special deep copy version that treats 'userdata' the same as a table
-- and if this fails, returns the userdata value as normal
Utils.tryDeepCopy = function(arg)
    if type(arg) ~= 'table' and type(arg) ~= 'userdata' then
        return arg
    end
    local tryClone = function(arg)
        local clone = {}
        for k, v in pairs(arg) do
            clone[k] = Utils.tryDeepCopy(v)
        end
        return clone
    end
    local clone = pcall(tryClone, arg)
    if not clone then
        return arg
    end
    return clone
end

Utils.parseSectionForInputBindings = function(section)
    local actions = {}
    local triggers = {}
    for groupKey, groupTable in pairs(section) do
        for settingKey, settingTable in pairs(groupTable.settings or {}) do
            if settingTable.renderer == 'inputBinding' then
                local argument = settingTable.argument or {}
                if argument.type == 'trigger' then
                   triggers[#triggers+1] = argument.key
                elseif argument.type == 'action' then
                   actions[#actions+1] = argument.key
                end
            end
        end
    end
    return {actions = actions, triggers = triggers}
end

Utils.deepCompare = function(v1, v2)
    if v1 == v2 then
        return true
    end
    if type(v1) ~= type(v2) then
        return false
    end
    if type(v1) == 'table' then
        for k, v in pairs(v1) do
            if not Utils.deepCompare(v, v2[k]) then
                return false
            end
        end
        -- Have to iterate over v2 as well in case of any k/v pairs not present in v1
        for k, v in pairs(v2) do
            if not Utils.deepCompare(v, v1[k]) then
                return false
            end
        end
        return true
    end
    return false
end

Utils.copyInto = function(t1, t2)
    for k, v in pairs(t2) do
        t1[k] = v
    end
    return t1
end

Utils.shallowMerge = function(t1, t2)
    t1 = auxUtil.shallowCopy(t1)
    Utils.copyInto(t1, t2)
    return t1
end

Utils.deepCopyInto = function(t1, t2)
    for k, v in pairs(t2 or {}) do
        if type(v) == 'table' then
            t1[k] = {}
            Utils.deepCopyInto(t1[k], v)
        else
            t1[k] = v
        end
    end
end

Utils.deepMerge = function(t1, t2)
    local t = Utils.deepCopy(t1)
    Utils.deepCopyInto(t1, t2)
    return t
end

local function wrap(f)
    local status, r = pcall(f)
    if status then return r end
    return nil
end

local function tryKey(t, k)
    return wrap(function()
            return t[k]
        end)
end

local function coerceIntoPairs(t)
    local tab = {}
    wrap(function()
        for k,v in pairs(t) do
            tab[k] = v
        end
    end)
    -- UiContent for some reason does not work with pairs() despite type() == table,
    -- but it does work with ipairs() so we have to try ipairs() as well
    wrap(function()
        for k,v in ipairs(t) do
            tab[k] = v
        end
    end)
    return tab
end

Utils.deepGetByKey = function(t1, k, v)
    if tryKey(t1, k) == v then
        return t1
    end
    for _, t2 in pairs(coerceIntoPairs(t1)) do
        local r = Utils.deepGetByKey(t2, k, v)
        if r then
            return r
        end
    end
    return nil
end


local SPELL_TYPE = {
    ESM3Spell = 'ESM3Spell',
    ESM3Enchant = 'ESM3Enchant',
    ESM3Potion = 'ESM3Potion',
    ESM3Ingredient = 'ESM3Ingredient',
}

function Utils.getAnyRecord(id)
    -- We do not currently have a convenient way to translate a record ID to a record
    -- without knowing its type. So iterate over all existing types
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
        return record, SPELL_TYPE.ESM3Spell
    end
    record = core.magic.enchantments.records[id]
    if record then
        return record, SPELL_TYPE.ESM3Enchant
    end

    -- Enchanted items
    for _, enchantable in pairs({ Armor, Weapon, Clothing, Book }) do
        record = enchantable.record(id)
        if record and record.enchant then
            return core.magic.enchantments.records[record.enchant], SPELL_TYPE.ESM3Enchant
        end
    end

    -- Try potion/ingredient
    for _, type in ipairs ({Potion, Ingredient}) do
        record = Potion.record(id)
        if record then
            return record, SPELL_TYPE.ESM3Potion
        end
        record = Ingredient.record(id)
        if record then
            return record, SPELL_TYPE.ESM3Ingredient
        end
    end

    print('Warning: No such spell: '..tostring(id))
end

Utils.getItemIcon = function(itemOrId)
    if type(itemOrId) == 'string' then
        return Utils.getAnyRecord(itemOrId).icon
    end
    return Utils.describe(itemOrId).record.icon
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

Utils.overrideEvents = function(layout, overrides)
    if not layout.events then
        -- Nothing to override, just use overrides table directly
        layout.events = overrides
    else
        -- Shallow copy event tables to preserve the originals
        overrides = Utils.shallowCopy(overrides)
        layout.events = Utils.shallowCopy(layout.events)

        for k, override in pairs(overrides) do
            if layout.events[k] then
                -- Capture the original callback in a closure
                local orig = layout.events[k]
                -- Our events take a variable number of arguments but never more than 1
                -- so we can just pass 1 argument along
                layout.events[k] = async:callback(function(arg1, arg2)
                    local propagate1 = override(arg1, arg2)
                    local propagate2 = orig(arg1, arg2)
                    return propagate1 or propagate2
                end)
            else
                layout.events[k] = override
            end
        end
    end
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
    -- Deep copy the options so we don't capture the original table in closures
    widgetOptions = Utils.deepCopy(widgetOptions)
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
