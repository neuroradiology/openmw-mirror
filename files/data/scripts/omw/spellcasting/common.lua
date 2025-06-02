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

local SPELL_TYPE = {
    ESM3Spell = 'ESM3_Spell',
    ESM3Enchant = 'ESM3_Enchant',
    ESM3Potion = 'ESM3_Potion',
    ESM3Ingredient = 'ESM3_Ingredient',
}

-- Translate the given ID into a magic record, meaning a record with an .effects member.
-- For example, if id is the record ID of an armor, this will find the corresponding ESM3_Enchantment record
local function getMagicRecord(id)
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
    for _, type in pairs (magicTypes) do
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

local function getSpellCastCost(id)
    local cost = getCastCost(getMagicRecord(id), false)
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

    local castChance = lowestSkill - getSpellCastCost(spell.id) + 0.2 * willpower + 0.1 * luck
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
    local cost = getCastCost(getMagicRecord(enchantedItem), true)
    return math.max(cost, 1)
end

local function describeMagic(id)
    local record, type = getMagicRecord(id)
    return {
        record = record,
        type = type,
    }
end

local function getEffects(id)
    local record = getMagicRecord(id)
    if record then
        return record.effects
    else
        print('Error: '..tostring(id)..' could not be resolved to a magic record')
    end
end

--- Return effects filtered by range
local function getEffectsByRange(id, range)
    local effects = getEffects(id)
    if not range or not effects then return effects end

    local ret = {}
    for _, effect in pairs(effects) do
        if effect.range == range then
            ret[#ret+ 1] = effect
        end
    end
    return ret
end

local function getFailureSound(id, actor)
    local magic = describeMagic(id)
    local failureSound = nil
    local _, school = calculateSpellSuccessChanceAndSchool(actor, magic.record)
    if magic.type == SPELL_TYPE.ESM3Enchant then
        return core.stats.Skill.record(school).school.failureSound
    elseif magic.type == SPELL_TYPE.ESM3Spell then
        return 'Spell Failure '..school
    end
    return nil
end

local function getChance(id, actor)
    local desc = describeMagic(id)
    if desc.type == SPELL_TYPE.ESM3Spell then
        local chance = calculateSpellSuccessChanceAndSchool(actor, desc.record)
        return math.min(chance, 100)
    end
    return nil
end

function hasEffectRange(id, range)
    local effects = getEffectsByRange(id, range)
    return #effects > 0
end

function hasAoe(id, range)
    for _, effect in pairs(getEffectsByRange(id, range)) do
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

local function getProjectileParams(id)
    local effects = getEffectsByRange(id, core.magic.RANGE.Target)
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

local function findByIndex(enams, index)
    if not enams then return nil end
    for _, effect in pairs(enams) do
        if effect.index == index then return effect end
    end
    return nil
end

local function filterByIndex(enams, filter)
    if not filter or #filter == 0 then return enams end
    local enamsByIndex = {}
    for _, index in pairs(filter) do
        local enam = findByIndex(enams, index)
        if enam then
            enamsByIndex[#enamsByIndex + 1] = enam
        else
            print('Error: Spell has no such effect [index='..tostring(index)..']')
        end
    end
    return enamsByIndex
end

local function getEnchantmentCastCost(id, actor)
    local cost = getBaseEnchantmentCastCost(id)
    if cost and cost > 0 and actor and Actor.objectIsInstance(actor) then
        local skillLevel = common.getSkill(actor, 'enchant')
        return math.max(0, cost - (cost / 100) * (skillLevel - 10))
    end
    return cost or 0
end

local function getFatigueCost(id, actor)
    if Actor.objectIsInstance(actor) then
        local costMagicka = I.SpellCasting.getCostMagicka(id)
        if costMagicka and costMagicka > 0 then
            local normalizedEncumbrance = Actor.getNormalizedEncumbrance(actor);
            return costMagicka * (core.getGMST('fFatigueSpellBase') + normalizedEncumbrance * core.getGMST('fFatigueSpellMult'));
        end
    end
    return 0
end

local function isPower(id)
    local desc = describeMagic(id)
    if desc.type == SPELL_TYPE.ESM3Spell then
        return desc.record.type == core.magic.SPELL_TYPE.Power
    end
    return false
end

function playEffects(target, type, effects, onTarget)
    local addedStatic = {}
    local addedSounds = {}
    for _, effect in pairs(effects) do
        local mgef = core.magic.effects.records[effect.id]
        local school = core.stats.Skill.record(mgef.school).school

        local sound = mgef[type..'Sound']
        if not sound or sound == '' then sound = school[type..'Sound'] end
        if not addedSounds[sound] then
            addedSounds[sound] = true
            if onTarget then
                target:sendEvent('PlaySound3d', {sound = sound})
            else
                core.sendGlobalEvent('PlaySound3d', {sound = sound, position = target.position})
            end
        end

        local static = mgef[type..'Static']

        if not static or static == '' then static = 'vfx_default'..type end
        if not addedStatic[static] then
            addedStatic[static] = true
            local eventParams = {
                model = types.Static.record(static).model,
                options = {
                    vfxId = mgef.id,
                    particleTextureOverride = mgef.particle,
                    loop = false,
                }
            }
            if onTarget then
                target:sendEvent('AddVfx', eventParams)
            else
                eventParams.position = target.position
                core.sendGlobalEvent('SpawnVfx', eventParams)
            end
        end
    end
end

local function targetIsValid(target)
        -- Spells can only be inflicted on Actors and Lockables.
    return target ~=nil and (Actor.objectIsInstance(target) or Lockable.objectIsInstance(target))
end

local function inflict(spell, target, options)
    if not targetIsValid(target) then
        return
    end

    local effects = getEffectsByRange(spell.id, options.range)
    if #effects == 0 or not targetIsValid(target) then
        return
    end

    local targetIsActor = Actor.objectIsInstance(target)
    local casterIsActor = options.caster and Actor.objectIsInstance(options.caster)

    local effectsFilter = {}
    local recastable = false
    for _, effect in pairs(effects) do
        recastable = recastable or not effect.effect.nonRecastable
        if casterIsActor or not effect.casterLinked then
            effectsFilter[#effectsFilter+1] = effect.index
        end
    end
    if targetIsActor and not recastable and Actor.activeSpells(target):isSpellActive(spell.id) then
        options.caster:sendEvent('ShowMessage', { message = '#{sMagicCannotRecast}' })
        return
    end
    if #effectsFilter == 0 then
        return false
    end

    local eventParams = {
        spell = spell,
        options = options
    }
    eventParams.options.effectsFilter = effectsFilter

    target:sendEvent('ApplyMagicEffects', eventParams)
end

return {
    calculateSpellSuccessChanceAndSchool = calculateSpellSuccessChanceAndSchool,
    describeMagic = describeMagic,
    filterByIndex = filterByIndex,
    getBaseEnchantmentCastCost = getBaseEnchantmentCastCost,
    getChance = getChance,
    getEffects = getEffects,
    getEffectsByRange = getEffectsByRange,
    getEnchantmentCastCost = getEnchantmentCastCost,
    getFailureSound = getFailureSound,
    getFatigueCost = getFatigueCost,
    getItemEnchantmentCharge = getItemEnchantmentCharge,
    getProjectileParams = getProjectileParams,
    getSpellCastCost = getSpellCastCost,
    hasAoe = hasAoe,
    hasEffectRange = hasEffectRange,
    inflict = inflict,
    isPower = isPower,
    playEffects = playEffects,
    SPELL_TYPE = SPELL_TYPE,
}
