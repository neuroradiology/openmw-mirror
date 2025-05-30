-- import openmw.world without throwing an error if it doesn't exist
local function safeRequire(module)
    local ok, ret = pcall(require, module)
    if ok then return ret else return nil end
end
local world = safeRequire('openmw.world')
local is_global = world ~= nil

local core = require('openmw.core')
local types = require('openmw.types')
local util = require('openmw.util')
local I = require('openmw.interfaces')
local Player = types.Player
local Actor = types.Actor
local Potion = types.Potion
local Armor = types.Armor
local Weapon = types.Weapon
local Clothing = types.Clothing
local Ingredient = types.Ingredient
local Lockable = types.Lockable
local NPC = types.NPC
local Item = types.Item
local Book = types.Book
local common = require('scripts.omw.mechanics.common')

local fEffectCostMult = core.getGMST('fEffectCostMult')
local iMagicItemChargeOnce= core.getGMST('iMagicItemChargeOnce')
local iMagicItemChargeStrike= core.getGMST('iMagicItemChargeStrike')
local iMagicItemChargeUse= core.getGMST('iMagicItemChargeUse')
local iMagicItemChargeConst= core.getGMST('iMagicItemChargeConst')

local magicTables = { core.magic.spells, core.magic.enchantments }
local magicTypes = { Potion, Ingredient }
local enchantableTypes = { Armor, Weapon, Clothing, Book }

-- Translate the given ID or record into a magic record, meaning a record with an .effects member.
-- For example, if objOrId is an Armor, or the record ID of an armor, this will find the corresponding ESM3_Enchantment record
local function asMagicRecord(objOrId)
    -- Already a magic record
    if objOrId.effects then return objOrId end

    -- Try spell/enchantment tables
    if type(objOrId) == "string" then
        for _, table in pairs(magicTables) do
            local record = table.records[objOrId]
            if record then
                return record
            end
        end
    end

    -- Enchanted items
    for _, enchantable in pairs(enchantableTypes) do
        local record = enchantable.record(objOrId)
        if record and record.enchant then
            return core.magic.enchantments.records[record.enchant]
        end
    end

    -- Try potion/ingredient
    for _, type in pairs (magicTypes) do
        local record = type.record(objOrId)
        if record then
            return record
        end
    end

    print('Warning: No such spell: '..tostring(objOrId))

end

-- Calculates the cost of a single effect by vanilla rules
local function calculateEffectCost(effect, isEnchantment, isSpellCreation)
    local mgef = core.magic.effects.records[effect.id]

    local minMagnitude = 1
    local maxMagnitude = 1
    if mgef.hasMagnitude then
        minMagnitude = effect.magnitudeMin
        maxMagnitude = effect.magnitudeMax
    end
    if not isEnchantment then
        minMagnitude = math.max(minMagnitude, 1)
        maxMagnitude = math.max(maxMagnitude, 1)
    end

    duration = 1
    if mgef.hasDuration then
        duration = effect.duration
    end
    if not mgef.isAppliedOnce then
        duration = math.max(duration, 1)
    end

    local minArea = 0
    if isSpellCreation and not isEnchantment then
        duration = duration + 1
        minArea = 1
    end

    local cost = 0.05 * ((minMagnitude + maxMagnitude) * duration + math.max(minArea, effect.area)) * mgef.baseCost
    return fEffectCostMult * cost
end

-- Calculates total effect costs by vanilla rules
local function calculateTotalCost(effects, isEnchantment, isSpellCreation)
    local totalCost = 0
    for i = 1, #effects do
        local effectCost = math.max(calculateEffectCost(effects[i], isEnchantment, isSpellCreation), 0)
        -- During spellmaking this factor is applied to the whole spell cost for each ranged effect,
        -- but is only applied on the effect itself in TES:CS.
        if effects[i].range == core.magic.RANGE.Target then
            effectCost = effectCost * 1.5
        end
        totalCost = totalCost + effectCost
    end
    return totalCost
end

-- Gets the current enchantment charge of an enchanted item
-- Should be used instead of directly calling Item.getEnchantmentCharge to accurately
-- calculate how much charge an uninitialized item should have.
local function getItemEnchantmentCharge(enchantedItem)
    if not enchantedItem then return 0 end
    local charge = Item.getEnchantmentCharge(enchantedItem)
    if not charge or charge < 0 then
        local enchantmentId = enchantedItem.type.record(enchantedItem).enchant
        enchantment = core.magic.enchantments.records[enchantmentId]
        if enchantment then
            if enchantment.autocalcFlag then
                local cost = math.floor(calculateTotalCost(enchantment.effects, true, false) + 0.5)
                if enchantment.type == core.magic.ENCHANTMENT_TYPE.CastOnStrike then
                    return cost * iMagicItemChargeStrike
                elseif enchantment.type == core.magic.ENCHANTMENT_TYPE.CastOnUse then
                    return cost * iMagicItemChargeUse
                elseif enchantment.type == core.magic.ENCHANTMENT_TYPE.CastOnce then
                    return cost * iMagicItemChargeOnce
                elseif enchantment.type == core.magic.ENCHANTMENT_TYPE.ConstantEffect then
                    return cost * iMagicItemChargeConst
                end
            end
            return enchantment.charge
        end
    end

    return charge
end

local function getCastCost(castable, isEnchantment)
    local cost = 0
    if castable.autocalcFlag then
        cost = calculateTotalCost(castable.effects, isEnchantment, false)
    else
        cost = castable.cost
    end
    return cost
end

local function getSpellCastCost(spell)
    local cost = getCastCost(asMagicRecord(spell), false)
    return math.max(math.floor(cost + 0.5), 1)
end

local function calculateSpellBaseChanceAndSchool(caster, spell)
    local y = nil
    local school = ""
    local lowestSkill = 0
    for _, effect in pairs(spell.effects) do
        local mgef = core.magic.effects.records[effect.id]
        local duration = effect.duration

        -- For some reason, vanilla doesn't do all of the same checks on duration/magnitude as
        -- during casting cost calculation. I.e. no duration offset for player, and no checking
        -- whether the spell even has a magnitude or duration before using it. This one check is the only one
        -- vanilla does when determining the spell school.
        if mgef.isAppliedOnce then duration = math.max(1, duration) end

        local cost = 0.05 * (duration * (effect.magnitudeMin + effect.magnitudeMax) + effect.area * mgef.baseCost)
        if effect.range == core.magic.RANGE.Target then cost = cost * 1.5 end
        cost = cost * fEffectCostMult

        local skill = 2 * common.getSkill(caster, mgef.school)

        if (y == nil) or ((skill - cost) < y) then
            y = skill - cost
            school = mgef.school
            lowestSkill = skill
        end
    end

    local willpower = Actor.stats.attributes.willpower(caster).modified
    local luck = Actor.stats.attributes.luck(caster).modified

    local castChance = lowestSkill - getSpellCastCost(spell) + 0.2 * willpower + 0.1 * luck
    return castChance, school
end

local function calculateSpellSuccessChanceAndSchool(caster, spell)
    local chance, school = calculateSpellBaseChanceAndSchool (caster, spell)

    local silence = Actor.activeEffects(caster):getEffect(core.magic.EFFECT_TYPE.Silence)
    if silence and silence.magnitude > 0 then return 0, school end

    local spells = Actor.spells(caster)
    if spell.type == core.magic.SPELL_TYPE.Power and not spells:canUsePower(spell) then
        return 0, school
    end

    if spell.type ~= core.magic.SPELL_TYPE.Spell then return 100, school end

    if spell.alwaysSucceedFlag then return 100, school end

    local sound = Actor.activeEffects(caster):getEffect(core.magic.EFFECT_TYPE.Sound)

    if sound then
        chance = chance - sound.magnitude
    end

    chance = chance * common.getFatigueMultiplier(caster)
    return math.max(chance,0), school
end

local function getBaseEnchantmentCastCost(enchantedItem)
    local cost = getCastCost(asMagicRecord(enchantedItem), true)
    return math.max(cost, 1)
end

local function findByIndex(enams, index)
    if not enams then return nil end
    for _, effect in pairs(enams) do
        if effect.index == index then return effect end
    end
    return nil
end

local Spell = {
    classname = 'Spell'
}
Spell.__index = Spell

function Spell:new()
    local o = {}
    setmetatable(o, self)
    return o
end

Spell.SPELL_TYPES = {
    ESM3Spell = 'ESM3_Spell',
    ESM3Enchant = 'ESM3_Enchant',
    ESM3Potion = 'ESM3_Potion',
    ESM3Ingredient = 'ESM3_Ingredient',
}

function Spell:getMagicRecord()
    return asMagicRecord(self.id)
end

function Spell:getEffects(effectsFilter)
    if not effectsFilter then effectsFilter = self.effectsFilter end
    local effects = self:getMagicRecord().effects

    if not effectsFilter or #effectsFilter == 0 then return effects end
    local effectsByIndex = {}
    for _, index in pairs(effectsFilter) do
        local effect = findByIndex(effects, index)
        if effect then
            effectsByIndex[#effectsByIndex + 1] = effect
        else
            print('Error: Spell has no such effect [index='..tostring(index)..']')
        end
    end
    return effectsByIndex
end

--- Return effects filtered by range
function Spell:getEffectsByRange(range, effectsFilter)
    local effects = self:getEffects(effectsFilter)
    if not range or not effects then return effects end

    local ret = {}
    for _, effect in pairs(effects) do
        if effect.range == range then
            ret[#ret+ 1] = effect
        end
    end
    return ret
end

local function getFromItemOrId(itemOrId, spell)
    local item = nil
    local id = nil
    if type(itemOrId) == 'string' then
        id = itemOrId
    else
        item = itemOrId
        id = item.recordId
    end

    spell.id = id
    spell.item = item
end

--
function Spell:createFromEnchantedItem(itemOrId)
    local spell = self:new()
    getFromItemOrId(itemOrId, spell)
    local record = spell:getMagicRecord()
    if not record then return nil end

    spell.costCharge = getBaseEnchantmentCastCost(record)
    spell.spellType = 'ESM3_Enchant'
    spell.school = record.effects[1].effect.school
    return spell
end

function Spell:createFromPotion(itemOrId)
    local spell = self:new()
    getFromItemOrId(itemOrId, spell)
    local record = spell:getMagicRecord()
    if not record then return nil end

    spell.costItem = 1
    spell.stackable = true
    spell.spellType = 'ESM3_Potion'
    return spell
end

function Spell:createFromIngredient(itemOrId)
    local spell = self:new()
    getFromItemOrId(itemOrId, spell)
    local record = spell:getMagicRecord()
    if not record then return nil end

    -- Ingredients by default only apply their first effect
    spell.effectsFilter = {0}
    spell.costItem = 1
    spell.stackable = true
    spell.spellType = 'ESM3_Ingredient'
    return spell
end

function Spell:createFromSpell(id)
    local record = core.magic.spells.records[id]
    if not record then return nil end

    local spell = self:new()
    spell.id = id
    spell.costMagicka = getSpellCastCost(record)

    -- Unless alwaysSucceed is true, we cannot store chance as it
    -- is a dynamic value
    if record.alwaysSucceedFlag then
        spell.chance = 100
    end

    -- If there is more than 1 effect then we cannot store the school as it
    -- will be a dynamic value
    if #record.effects == 1 then
        spell.school = record.effects[1].effect.school
    end

    spell.spellType = 'ESM3_Spell'
    return spell
end

function Spell:createFromId(id)
    if core.magic.spells.records[id] then
        return self:createFromSpell(id)
    elseif Potion.records[id] then
        return self:createFromPotion(id)
    elseif Ingredient.records[id] then
        return self:createFromIngredient(id)
    else
        return self:createFromEnchantedItem(id)
    end

end

function Spell:createFromItem(item)
    if Potion.objectIsInstance(item) then
        return self:createFromPotion(item)
    elseif Ingredient.objectIsInstance(item) then
        return self:createFromIngredient(item)
    else
        return self:createFromEnchantedItem(item)
    end
end

function Spell:create(itemOrId)
    if not itemOrId then return nil end

    if type(itemOrId) == 'string' then
        return self:createFromId(itemOrId)
    elseif type(itemOrId) == 'userdata' and Item.objectIsInstance(itemOrId) then
        return self:createFromItem(itemOrId)
    end
end

function Spell:isPower()
    if self.spellType == 'ESM3_Spell' then
        return self:getMagicRecord().type == core.magic.SPELL_TYPE.Power
    end
    return false
end

--- Get the school of this spell when cast by the given actor
function Spell:getSchool(actor)
    if self.school then
        return self.school
    else
        local _, school = calculateSpellSuccessChanceAndSchool(actor, self:getMagicRecord())
        return school
    end
end

--- Returns a table that can be used in onSave.
function Spell:save()
    local saveData = {}
    for k, v in pairs(self) do
        if type(v) ~= 'function' then
            saveData[k] = v
        end
    end
    saveData.classname = self.classname
    return saveData
end

--- Loads a spell object from the saveData.
function Spell:load(saveData)
    if saveData.classname == self.classname then
        -- Can't load a spell if its record no longer exists.
        local magicRecord = asMagicRecord(saveData.id)
        if not magicRecord then return nil end

        local spell = self:new()
        for k, v in pairs(saveData) do spell[k] = v end
        return spell
    end
    return nil
end

function Spell:getFailureSound(actor)
    local failureSound = nil
    if self.spellType == 'ESM3_Enchant' then
        return core.stats.Skill.record(self:getSchool(actor)).school.failureSound
    elseif self.spellType == 'ESM3_Spell' then
        return 'Spell Failure '..self:getSchool(actor)
    end
    return nil
end


function Spell:playCastingEffects(actor)
    -- Vanilla uses the last magic effect in the list to texture the vfx.
    local effects = self:getEffects()
    local lastEffect = effects[#effects]
    local effectRecord = core.magic.effects.records[lastEffect.id]
    local eventParams = {
        model = types.Static.record('VFX_Hands').model,
        options = {
            bonename = 'Bip01 L Hand',
            particuleTextureOverride = lastEffect.effect.particle,
            spell = self:save()
        },
    }
    actor:sendEvent('AddVfx', eventParams)
    eventParams.options.bonename = 'Bip01 R Hand'
    actor:sendEvent('AddVfx', eventParams)
end

function Spell:getCostCharge(actor)
    local cost = self.costCharge
    if cost and cost > 0 then
        local skillLevel = nil
        -- Can only adjust for skill if attached to an actor
        if Actor.objectIsInstance(actor) then
            skillLevel = common.getSkill(actor, 'enchant')
            return math.max(0, cost - (cost / 100) * (skillLevel - 10))
        end
    end
    return 0
end

function Spell:getCostFatigue(actor)
    if Actor.objectIsInstance(actor) then
        local costMagicka = self:getCostMagicka(actor)
        if costMagicka and costMagicka > 0 then
            local normalizedEncumbrance = Actor.getNormalizedEncumbrance(actor);
            return costMagicka * (core.getGMST('fFatigueSpellBase') + normalizedEncumbrance * core.getGMST('fFatigueSpellMult'));
        end
    end
    return 0
end

function Spell:getCostMagicka(actor)
    return self.costMagicka
end

function Spell:getCostItem(actor)
    return self.costItem
end

function Spell:getCostHealth(actor)
    return self.costHealth
end

function Spell:getChance(actor)
    if self.chance then
        return self.chance
    elseif self.spellType == 'ESM3_Spell' then
        local chance = calculateSpellSuccessChanceAndSchool(actor, self:getMagicRecord())
        return math.min(chance, 100)
    end
    return nil
end

function Spell:getItemCharge()
    return getItemEnchantmentCharge(self.item)
end

function Spell:hasEffectRange(range)
    local effects = self:getEffectsByRange(range)
    return #effects > 0
end

function Spell:hasAoe(range)
    for _, effect in pairs(self:getEffectsByRange(range)) do
        if effect.area > 0 then
            return true
        end
    end
    return false
end

local function calculateProjectileSpeed(effects, actor)
    local speed = 0

    for _, enam in pairs(effects) do
        local mgef = core.magic.effects.records[enam.id]
        speed = speed + mgef.speed
    end
    speed = (speed / #effects) * core.getGMST('fTargetSpellMaxSpeed')

    if actor and NPC.objectIsInstance(actor) then
        local npcRecord = NPC.record(actor)
        local race = NPC.races.record(npcRecord.race)
        if npcRecord.isMale then
            speed = speed * race.weight.male
        else
            speed = speed * race.weight.female
        end
    end

    return speed
end

local function calculateProjectileDiffuseColour(effects)
    local color = util.vector4(0,0,0,0)
    for _, enam in pairs(effects) do
        local mgef = core.magic.effects.records[enam.id]
        color = color + mgef.color:asRgba()
    end
    return color / #effects
end

local function modelFromWeapon(id)
    return Weapon.record(id).model
end

function Spell:getProjectileParams()
    local effects = self:getEffectsByRange(core.magic.RANGE.Target)
    if #effects == 0 then
        -- Nothing to make a projectile from
        return nil
    end

    local p = {}
    p.sounds = {}
    if #effects == 1 then
        local mgef = core.magic.effects.records[effects[1].id]
        p.model = modelFromWeapon(mgef.bolt)
        if mgef.boltSound and mgef.boltSound ~= '' then
            p.sounds[#p.sounds+1] = mgef.boltSound
        else
            p.sounds[#p.sounds+1] = core.stats.Skill.record(mgef.school).school.boltSound
        end
        --p.projectile = 'steel dart'
    else
        p.model = modelFromWeapon('VFX_Multiple'..tostring(#effects))
        p.attachments = {}
        for index, value in pairs(effects) do
            local key = string.format("Dummy%02d", index)
            local mgef = core.magic.effects.records[value.id]
            local attachment = mgef.bolt
            if not attachment or attachment == '' then
                attachment = 'VFX_DefaultBolt'
            end
            p.attachments[key] = modelFromWeapon(attachment)
            if mgef.boltSound and mgef.boltSound ~= '' then
                p.sounds[#p.sounds+1] = mgef.boltSound
            else
                p.sounds[#p.sounds+1] = core.stats.Skill.record(mgef.school).school.boltSound
            end
        end
    end
    p.actor = actor
    p.speed = calculateProjectileSpeed(effects, actor)
    p.diffuseColor = calculateProjectileDiffuseColour(effects)
    p.rotationSpeed = math.pi * 2
    p.rotationAxis = util.vector3(0, -1, 0)
    p.removeOnActorDeath = true
    if #effects == 1 then
        -- Particule texture is only used when #effects == 1
        p.texture = effects[1].effect.texture
    end
    return p
end

return Spell
