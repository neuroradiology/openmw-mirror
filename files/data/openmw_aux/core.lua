local types = require('openmw.types')
local core = require('openmw.core')
---
-- `openmw_aux.core` defines utility functions for objects.
-- Implementation can be found in `resources/vfs/openmw_aux/core.lua`.
-- @module core
-- @usage local auxCore = require('openmw_aux.core')
local aux_core = {}

---
-- Checks if the provided armor is Heavy, Medium, or Light
-- @function [parent=#core] getArmorType
-- @param openmw.core#gameObject armor
-- @return #string 
function aux_core.getArmorType(item)
    if item.type ~= types.Armor then
        error("Not Armor")
    end
    local epsilon = 0.0005;
    local lightMultiplier = core.getGMST("fLightMaxMod") + epsilon
    local medMultiplier = core.getGMST("fMedMaxMod") + epsilon
    local armorGMSTs = {
        [types.Armor.TYPE.Boots] = "iBootsWeight",
        [types.Armor.TYPE.Cuirass] = "iCuirassWeight",
        [types.Armor.TYPE.Greaves] = "iGreavesWeight",
        [types.Armor.TYPE.Shield] = "iShieldWeight",
        [types.Armor.TYPE.LBracer] = "iGauntletWeight",
        [types.Armor.TYPE.RBracer] = "iGauntletWeight",
        [types.Armor.TYPE.RPauldron] = "iPauldronWeight",
        [types.Armor.TYPE.LPauldron] = "iPauldronWeight",
        [types.Armor.TYPE.Helmet] = "iHelmWeight",
        [types.Armor.TYPE.LGauntlet] = "iGauntletWeight",
        [types.Armor.TYPE.RGauntlet] = "iGauntletWeight",
    }
    local armorType = types.Armor.record(item).type
    local weight = item.type.record(item).weight
    local armorTypeWeight = math.floor(core.getGMST(armorGMSTs[armorType]))

    if weight <= armorTypeWeight * lightMultiplier then
        return "Light"
    elseif weight <= armorTypeWeight * medMultiplier then
        return "Medium"
    else
        return "Heavy"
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


---
-- Get the sound that should be played when this item is dropped.
-- @function [parent=#core] getDropSound
-- @param openmw.core#gameObject item
-- @return #string
function aux_core.getDropSound(obj)
    local soundName = getItemSound(obj)
    return string.format("Item %s Down", soundName)
end

---
-- Get the sound that should be played when this item is picked up.
-- @function [parent=#core] getPickupSound
-- @param openmw.core#gameObject item
-- @return #string
function aux_core.getPickupSound(obj)
    local soundName = getItemSound(obj)
    return string.format("Item %s Up", soundName)
end

return aux_core
