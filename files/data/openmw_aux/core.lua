local types = require('openmw.types')
---
-- `openmw_aux.core` defines utility functions for objects.
-- Implementation can be found in `resources/vfs/openmw_aux/core.lua`.
-- @module core
-- @usage local auxCore = require('openmw_aux.core')
local aux_core = {}

function aux_core.getArmorType(item)
    local bodyType = -1
    if item.type ~= types.Armor then
        error("Not Armor")
    end
    local weight = item.type.record(item).weight
    local armorTypes = { light = "Light", medium = "Medium", heavy = "Heavy" }
    if (types.Armor.record(item).type == types.Armor.TYPE.RGauntlet) then
        bodyType = 4
    elseif (types.Armor.record(item).type == types.Armor.TYPE.LGauntlet) then
        bodyType = 4
    elseif (types.Armor.record(item).type == types.Armor.TYPE.Boots) then
        bodyType = 1
    elseif (types.Armor.record(item).type == types.Armor.TYPE.Cuirass) then
        bodyType = 2
    elseif (types.Armor.record(item).type == types.Armor.TYPE.Greaves) then
        bodyType = 3
    elseif (types.Armor.record(item).type == types.Armor.TYPE.Shield) then
        bodyType = 3
    elseif (types.Armor.record(item).type == types.Armor.TYPE.LBracer) then
        bodyType = 4
    elseif (types.Armor.record(item).type == types.Armor.TYPE.RBracer) then
        bodyType = 4
    elseif (types.Armor.record(item).type == types.Armor.TYPE.RPauldron) then
        bodyType = 5
    elseif (types.Armor.record(item).type == types.Armor.TYPE.LPauldron) then
        bodyType = 5
    elseif (types.Armor.record(item).type == types.Armor.TYPE.Helmet) then
        bodyType = 4
    end
    if bodyType == 1 then
        if weight > 18 then
            return armorTypes.heavy
        elseif weight > 12 then
            return armorTypes.medium
        else
            return armorTypes.light
        end
    elseif bodyType == 2 then
        if weight > 27 then
            return armorTypes.heavy
        elseif weight > 18 then
            return armorTypes.medium
        else
            return armorTypes.light
        end
    elseif bodyType == 3 then
        if weight > 13.5 then
            return armorTypes.heavy
        elseif weight > 9 then
            return armorTypes.medium
        else
            return armorTypes.light
        end
    elseif bodyType == 4 then
        if weight > 4.5 then
            return armorTypes.heavy
        elseif weight > 3 then
            return armorTypes.medium
        else
            return armorTypes.light
        end
    elseif bodyType == 5 then
        if weight > 9 then
            return armorTypes.heavy
        elseif weight > 6 then
            return armorTypes.medium
        else
            return armorTypes.light
        end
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
    if object.type.baseType ~= types.Item then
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
