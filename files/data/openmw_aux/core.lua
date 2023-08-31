local types = require('openmw.types')
---
-- `openmw_aux.core` defines utility functions for objects.
-- Implementation can be found in `resources/vfs/openmw_aux/core.lua`.
-- @module core
-- @usage local auxCore = require('openmw_aux.core')
local aux_core = {}

function aux_core.getArmorType(item)
    if item.type ~= types.Armor then
        error("Not Armor")
    end
    local armorTypeData = {
        [types.Armor.TYPE.Boots] = { bodyType = 1, heavyThreshold = 18, mediumThreshold = 12 },
        [types.Armor.TYPE.Cuirass] = { bodyType = 2, heavyThreshold = 27, mediumThreshold = 18 },
        [types.Armor.TYPE.Greaves] = { bodyType = 3, heavyThreshold = 13.5, mediumThreshold = 9 },
        [types.Armor.TYPE.Shield] = { bodyType = 3, heavyThreshold = 13.5, mediumThreshold = 9 },
        [types.Armor.TYPE.LBracer] = { bodyType = 4, heavyThreshold = 4.5, mediumThreshold = 3 },
        [types.Armor.TYPE.RBracer] = { bodyType = 4, heavyThreshold = 4.5, mediumThreshold = 3 },
        [types.Armor.TYPE.RPauldron] = { bodyType = 5, heavyThreshold = 9, mediumThreshold = 6 },
        [types.Armor.TYPE.LPauldron] = { bodyType = 5, heavyThreshold = 9, mediumThreshold = 6 },
        [types.Armor.TYPE.Helmet] = { bodyType = 4, heavyThreshold = 4.5, mediumThreshold = 3 },
        [types.Armor.TYPE.LGauntlet] = { bodyType = 4, heavyThreshold = 4.5, mediumThreshold = 3 },
        [types.Armor.TYPE.RGauntlet] = { bodyType = 4, heavyThreshold = 4.5, mediumThreshold = 3 },
    }


    local armorType = types.Armor.record(item).type
    local weight = item.type.record(item).weight

    local armorData = armorTypeData[armorType]

    if armorData then
        if weight > armorData.heavyThreshold then
            return "Heavy"
        elseif weight > armorData.mediumThreshold then
            return "Medium"
        else
            return "Light"
        end
    else
        error("Unhandled armor type for" .. item.recordId)
    end
end

local weaponType = types.Weapon.TYPE
local weaponSound = {
    [weaponType.BluntOneHand] = "Weapon Blunt",
    [weaponType.BluntTwoClose] = "Weapon Blunt",
    [weaponType.BluntTwoWide] = "Weapon Blunt",
    [weaponType.MarksmanThrown] = "Weapon Blunt",
    [weaponType.Arrow] = "Ammo",
    [weaponType.Bolt] = "Ammo",
    [weaponType.SpearTwoWide] = "Weapon Spear",
    [weaponType.MarksmanBow] = "Weapon Bow",
    [weaponType.MarksmanCrossbow] = "Weapon Crossbow",
    [weaponType.AxeOneHand] = "Weapon Blunt",
    [weaponType.AxeTwoHand] = "Weapon Blunt",
    [weaponType.ShortBladeOneHand] = "Weapon Shortblade",
    [weaponType.LongBladeOneHand] = "Weapon Longblade",
    [weaponType.LongBladeTwoHand] = "Weapon Longblade",
}
local goldIds = { gold_001 = true, gold_005 = true, gold_010 = true, gold_025 = true, gold_100 = true }
local function getItemSound(object)
    local type = object.type
    if object.type.baseType ~= types.Item or not object then
        error("Invalid object supplied")
    end
    local record = object.type.record(object)
    local soundName = tostring(type) -- .. " Up"
    if type == types.Armor then
        soundName = "Armor " .. aux_core.getArmorType(object)
    elseif type == types.Clothing then
        soundName = "Clothes"
        if record.type == types.Clothing.TYPE.Ring then
            soundName = "Ring"
        end
    elseif type == types.Light or type == types.Miscellaneous then
        if goldIds[object.recordId] then
            soundName = "Gold"
        else
            soundName = "Misc"
        end
    elseif type == types.Weapon then
        soundName = weaponSound[record.type]
    end
    return soundName
end
function aux_core.getDropSound(obj)
    local soundName = getItemSound(obj)
    return string.format("Item %s Down", soundName)
end

function aux_core.getPickupSound(obj)
    local soundName = getItemSound(obj)
    return string.format("Item %s Up", soundName)
end

return aux_core
