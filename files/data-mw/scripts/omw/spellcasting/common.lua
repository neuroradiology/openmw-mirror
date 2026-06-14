local async = require('openmw.async')
local core = require('openmw.core')
local types = require('openmw.types')
local util = require('openmw.util')
local I = require('openmw.interfaces')
local storage = require('openmw.storage')
local Actor = types.Actor
local Potion = types.Potion
local Armor = types.Armor
local Weapon = types.Weapon
local Clothing = types.Clothing
local Ingredient = types.Ingredient
local Lockable = types.Lockable
local Player = types.Player
local NPC = types.NPC
local Book = types.Book
local common = require('scripts.omw.mechanics.common')
local l10n = core.l10n('OMWEngine')
local fEffectCostMult = core.getGMST('fEffectCostMult')

-- Settings
local spellcastingSection = storage.globalSection('OMWSpellcastingGroup')
local settings = {
    areaEffectsHitCaster = false,
    normalizeRaceSpeed = false,
    useMagicItemAnimation = false,
}

local function updateSettings()
    settings.areaEffectsHitCaster = spellcastingSection:get('areaEffectsHitCaster')
    settings.normalizeRaceSpeed = spellcastingSection:get('normalizeRaceSpeed')
    settings.useMagicItemAnimation = spellcastingSection:get('useMagicItemAnimation')
end
spellcastingSection:subscribe(async:callback(updateSettings))
updateSettings()

local SPELL_TYPE = {
    ESM3Spell = 'ESM3Spell',
    ESM3Enchant = 'ESM3Enchant',
    ESM3Potion = 'ESM3Potion',
    ESM3Ingredient = 'ESM3Ingredient',
}

local function validateSpellcast(spellcast)
    if not spellcast then
        error('spellcast must not be nil')
    end
    if not spellcast.id and not spellcast.item then
        error('spellcast must have either a valid record ID or a valid item')
    end
end

local function itemOrIdAsId(itemOrId)
    if type(itemOrId) == 'string' then
        return itemOrId
    else
        return itemOrId.recordId
    end
end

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
    record = Potion.record(id)
    if record then
        return record, SPELL_TYPE.ESM3Potion
    end
    record = Ingredient.record(id)
    if record then
        return record, SPELL_TYPE.ESM3Ingredient
    end

    print('Warning: No such spell: '..tostring(id))

end

-- Calculates the cost of a single effect by vanilla rules
local function calculateEffectCost(effect, isEnchantment, isSpellCreation)
    local mgef = effect.effect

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

    local duration = 1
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
local function calculateTotalEffectCost(effects, isEnchantment, isSpellCreation)
    local totalCost = 0
    for i = 1, #effects do
        local effectCost = math.max(I.SpellCasting.formulas.calculateEffectCost(effects[i], isEnchantment, isSpellCreation), 0)
        -- During spellmaking this factor is applied to the whole spell cost for each ranged effect,
        -- but is only applied on the effect itself in TES:CS.
        if effects[i].range == core.magic.RANGE.Target then
            effectCost = effectCost * 1.5
        end
        totalCost = totalCost + effectCost
    end
    return totalCost
end

local function calculateBaseCastCost(castable, isEnchantment)
    local cost = 0
    if castable.autocalcFlag then
        cost = I.SpellCasting.formulas.calculateTotalEffectCost(castable.effects, isEnchantment, false)
    else
        cost = castable.cost
    end
    return cost
end

local function getCostMagicka(id)
    local cost = I.SpellCasting.formulas.calculateBaseCastCost(I.SpellCasting.utils.getMagicRecord(id), false)
    return cost and math.max(math.floor(cost + 0.5), 1)
end

local function calculateSpellBaseChanceAndSchool(spellRecord, caster)
    local y = nil
    local school = ""
    local lowestSkill = 0
    for _, effect in pairs(spellRecord.effects) do
        local mgef = effect.effect
        local duration = effect.duration

        -- For some reason, vanilla doesn't do all of the same checks on duration/magnitude as
        -- during casting cost calculation. I.e. no duration offset for player, and no checking
        -- whether the spell even has a magnitude or duration before using it. This one check is the only one
        -- vanilla does when determining the spell school.
        if not mgef.isAppliedOnce then
            duration = math.max(1, duration)
        end

        local cost = 0.05 * (duration * (effect.magnitudeMin + effect.magnitudeMax) + effect.area) * mgef.baseCost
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

    local castChance = lowestSkill - I.SpellCasting.getCostMagicka(spellRecord.id) + 0.2 * willpower + 0.1 * luck
    return castChance, school
end

local function calculateSpellSuccessChance(spellRecord, caster)
    local chance, school = I.SpellCasting.formulas.calculateSpellBaseChanceAndSchool (spellRecord, caster)

    local silence = Actor.activeEffects(caster):getEffect(core.magic.EFFECT_TYPE.Silence)
    if silence and silence.magnitude > 0 then return 0, school end

    if spellRecord.type ~= core.magic.SPELL_TYPE.Spell then
        return 100, school
    end

    if spellRecord.alwaysSucceedFlag then return 100, school end

    local sound = Actor.activeEffects(caster):getEffect(core.magic.EFFECT_TYPE.Sound)

    if sound then
        chance = chance - sound.magnitude
    end

    chance = chance * common.getFatigueMultiplier(caster)
    return math.max(chance,0), school
end

local function calculateIngredientSuccessChance(effect, caster)
    local skill = common.getSkill(caster, 'alchemy')
    local intelligence = Actor.stats.attributes.intelligence(caster).modified
    local luck = Actor.stats.attributes.luck(caster).modified
    local fatigueMultiplier = common.getFatigueMultiplier(caster)
    return (skill + (intelligence / 5) + (luck / 10)) * fatigueMultiplier
end

local function calculateBaseEnchantmentCastCost(record)
    local cost = I.SpellCasting.formulas.calculateBaseCastCost(record, true)
    return math.max(cost, 1)
end
--- Return effects filtered by range
local function getEffectsByRange(effects, range)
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
    local _, type = I.SpellCasting.utils.getMagicRecord(id)
    local school = I.SpellCasting.getSchool(id, actor)
    if type == I.SpellCasting.SPELL_TYPE.ESM3Enchant then
        return core.stats.Skill.record(school).school.failureSound
    elseif type == I.SpellCasting.SPELL_TYPE.ESM3Spell then
        return 'Spell Failure '..school
    end
    return nil
end

local function getChance(id, actor)
    local record, type = I.SpellCasting.utils.getMagicRecord(id)
    if type == I.SpellCasting.SPELL_TYPE.ESM3Spell then
        local chance = I.SpellCasting.formulas.calculateSpellSuccessChance(record, actor)
        return math.min(chance, 100)
    end
    if type == I.SpellCasting.SPELL_TYPE.ESM3Ingredient then
        local chance = I.SpellCasting.formulas.calculateIngredientSuccessChance(record.effects[1], actor)
        return math.min(chance, 100)
    end
    return nil
end

local function hasEffectRange(effects, range)
    return #getEffectsByRange(effects, range) > 0
end

local function hasAoe(effects, range)
    for _, effect in pairs(getEffectsByRange(effects, range)) do
        if effect.area > 0 then
            return true
        end
    end
    return false
end

local function calculateProjectileSpeed(effects, actor)
    if #effects == 0 then
        return 0
    end
    local speed = 0

    for _, effect in pairs(effects) do
        local mgef = effect.effect
        speed = speed + mgef.speed
    end
    speed = (speed / #effects) * core.getGMST('fTargetSpellMaxSpeed')

    if not settings.normalizeRaceSpeed and actor and NPC.objectIsInstance(actor) then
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

local function calculateProjectileDiffuseColor(effects)
    local color = util.vector4(0,0,0,0)
    if #effects == 0 then
        return color
    end
    for _, effect in pairs(effects) do
        local mgef = effect.effect
        color = color + mgef.color:asRgba()
    end
    return color / #effects
end

local function modelFromWeapon(id)
    local record = Weapon.record(id)
    if record then
        return record.model
    else
        return ''
    end
end

local function getProjectileParams(effects, actor)
    if not effects or #effects == 0 then
        -- Nothing to make a projectile from
        return nil
    end

    local p = {}
    p.sounds = {}
    if #effects == 1 then
        local mgef = effects[1].effect
        p.model = modelFromWeapon(mgef.bolt or 'VFX_DefaultBolt')
        if mgef.boltSound and mgef.boltSound ~= '' then
            p.sounds[#p.sounds+1] = mgef.boltSound
        else
            p.sounds[#p.sounds+1] = core.stats.Skill.record(mgef.school).school.boltSound
        end
    else
        p.model = modelFromWeapon('VFX_Multiple'..tostring(#effects))
        p.attachments = {}
        for index, value in pairs(effects) do
            local key = string.format("Dummy%02d", index)
            local mgef = value.effect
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
    p.speed = I.SpellCasting.formulas.calculateProjectileSpeed(effects, actor)
    p.diffuseColor = calculateProjectileDiffuseColor(effects)
    p.rotationSpeed = math.pi * 2
    p.rotationAxis = util.vector3(0, -1, 0)
    p.removeOnActorDeath = true
    if #effects == 1 then
        -- Particle texture is only used when #effects == 1
        p.texture = effects[1].effect.particle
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

local function getCostCharge(itemOrId, actor)
    local record = I.SpellCasting.utils.getMagicRecord(itemOrIdAsId(itemOrId))
    local cost = I.SpellCasting.formulas.calculateBaseEnchantmentCastCost(record)
    if cost and cost > 0 and actor and Actor.objectIsInstance(actor) then
        local skillLevel = common.getSkill(actor, 'enchant')
        return math.max(0, cost - (cost / 100) * (skillLevel - 10))
    end
    return cost or 0
end

local function getNormalizedEncumbrance(actor)
    local capacity = Actor.getCapacity(actor)
    local encumbrance = Actor.getEncumbrance(actor)
    if capacity == 0 then
        -- Intentional deviation: Morrowind doesn't do this
        -- but handling (0 / 0) as 1.0 encumbrance feels like a clear oversight
        if encumbrance == 0 then
            return 0
        end

        -- Another deviation: handle (non-zero encumbrance / zero capacity) as "overencumbered"
        -- Morrowind uses 1, but this means that for zero capacity,
        -- normalized encumbrance cannot be used to detect overencumbrance
        return 1 + 1e-6
    end
    return encumbrance / capacity
end

local function getCostFatigue(id, actor)
    if Actor.objectIsInstance(actor) then
        local costMagicka = I.SpellCasting.getCostMagicka(id)
        if costMagicka and costMagicka > 0 then
            local normalizedEncumbrance = getNormalizedEncumbrance(actor);
            return costMagicka * (core.getGMST('fFatigueSpellBase') + normalizedEncumbrance * core.getGMST('fFatigueSpellMult'));
        end
    end
    return 0
end

local function isPower(id)
    local record, type = I.SpellCasting.utils.getMagicRecord(id)
    if type == I.SpellCasting.SPELL_TYPE.ESM3Spell then
        return record.type == core.magic.SPELL_TYPE.Power
    end
    return false
end

local function playMagicEffects(target, type, effects, allowEffectLoop)
    local addedStatic = {}
    local addedSounds = {}
    for _, effect in pairs(effects) do
        local mgef = effect.effect
        local school = core.stats.Skill.record(mgef.school).school

        local sound = mgef[type..'Sound']
        if not sound or sound == '' then sound = school[type..'Sound'] end
        if sound and not addedSounds[sound] then
            addedSounds[sound] = true
            if Actor.objectIsInstance(target) then
                target:sendEvent('PlaySound3d', {sound = sound})
            else
                core.sendGlobalEvent('PlaySound3d', {sound = sound, position = target.position})
            end
        end

        local static = mgef[type..'Static']
        local loop = mgef.continuousVfx and allowEffectLoop

        if not static or static == '' then static = 'vfx_default'..type end
        if not addedStatic[static] then
            addedStatic[static] = true
            local eventParams = {
                model = types.Static.record(static).model,
                options = {
                    vfxId = mgef.id,
                    particleTextureOverride = mgef.particle,
                    loop = loop,
                }
            }
            if Actor.objectIsInstance(target) then
                target:sendEvent('AddVfx', eventParams)
            else
                eventParams.position = target.position
                core.sendGlobalEvent('SpawnVfx', eventParams)
            end
        end
        if not Actor.objectIsInstance(target) then
            target:sendEvent('AddGlow', {
                color = mgef.color,
                duration = 1.5
            })
        end
    end
end

local function targetIsValid(target)
        -- Spells can only be inflicted on Actors and Lockables.
    return target ~= nil and (Actor.objectIsInstance(target) or Lockable.objectIsInstance(target))
end

local lockableEffects = {
    [core.magic.EFFECT_TYPE.Lock] = true,
    [core.magic.EFFECT_TYPE.Open] = true,
}

local function filterApplicableEffects(indexes, effects, target)
    local applicableIndexes = {}
    local isLockable = types.Lockable.objectIsInstance(target)
    for i = #indexes, 1, -1 do
        local effect = effects[indexes[i] + 1]
        local isLockableEffect = lockableEffects[effect.id] == true
        if isLockableEffect == isLockable then
            applicableIndexes[#applicableIndexes+1] = indexes[i]
        end
    end
    return applicableIndexes
end

local function inflict(spellcast, target, range)
    if not targetIsValid(target) then
        return
    end

    local record, type = I.SpellCasting.utils.getMagicRecord(spellcast.id)

    local enams = getEffectsByRange(record.effects, range)
    if #enams == 0 or not targetIsValid(target) then
        return
    end
    if type == I.SpellCasting.SPELL_TYPE.ESM3Ingredient then
        -- Ingredients only inflict the first entry
        enams = {
            enams[1]
        }
    end

    local targetIsActor = Actor.objectIsInstance(target)
    local casterIsActor = spellcast.caster and Actor.objectIsInstance(spellcast.caster)

    local effects = {}
    local recastable = false
    for _, enam in pairs(enams) do
        recastable = recastable or not enam.effect.nonRecastable
        if casterIsActor or not enam.casterLinked then
            effects[#effects+1] = enam.index
        end
    end
    if casterIsActor and targetIsActor and not recastable and Actor.activeSpells(target):isSpellActive(spellcast.id) then
        spellcast.caster:sendEvent('ShowMessage', { message = l10n'MagicCannotRecast' })
        return
    end
    effects = filterApplicableEffects(effects, record.effects, target)
    if #effects == 0 then
        return
    end

    local options = {}
    for k,v in pairs(spellcast) do
        options[k] = v
    end
    options.effects = effects
    target:sendEvent('ApplyMagicEffects', options)
end

local function touchExplodePosition(caster, target)
    -- Non-actor casters explode spells at the base of the target.
    if caster and not Actor.objectIsInstance(caster) then
        return target.position
    end

    -- -- Note: This comment is copied from the original engine code
    -- Touch explosion placement doesn't depend on where the target was "touched".
    -- In Morrowind, it's at 0.7 of the actor's AABB (collision bounding box) height for actors
    -- or at 0.7 of the player's height for non-actors if the player is the caster
    -- This is probably meant to prevent the explosion from being too far above on large objects
    -- but it often puts the explosions way above small objects, so we'll deviate here
    -- and use the object's bounds when reasonable (it's $CURRENT_YEAR, we can afford that)
    -- Note collision object origin is intentionally not used
    local targetHeight = target:getCollisionBoundingBox().halfSize.z * 2
    if (caster and Player.objectIsInstance(caster)) and not Actor.objectIsInstance(target) then
        targetHeight = math.min(targetHeight, caster:getCollisionBoundingBox().halfSize.z * 2)
    end
    return util.vector3(target.position.x, target.position.y, target.position.z + targetHeight * 0.7)
end

local function rollChance(spellcast)
    if spellcast.caster and Actor.objectIsInstance(spellcast.caster) then
        local chance = I.SpellCasting.getChance(spellcast.id, spellcast.caster)
        if chance then
            return math.random(0, 99) < chance
        end
    end
    return true
end

local function getTarget(spellcast)
    if spellcast.target then
        return spellcast.target
    end
    if I.ActorController then
        return I.ActorController.getTouchTarget()
    end
    return nil
end

local function releaseSpell(spellcast)
    validateSpellcast(spellcast)
    spellcast.released = true
    local caster = spellcast.caster
    local casterIsActor = caster and Actor.objectIsInstance(caster)
    local casterIsSwimming = casterIsActor and Actor.isSwimming(caster)
    local record, type = I.SpellCasting.utils.getMagicRecord(spellcast.id)

    if not spellcast.failed and not spellcast.godMode then
        if not rollChance(spellcast) then
            spellcast.failed = true
            if caster then
                local message = nil
                local sound = nil
                if type == I.SpellCasting.SPELL_TYPE.ESM3Spell then
                    message = l10n'MagicSkillFail'
                    sound = I.SpellCasting.utils.getFailureSound(spellcast.id)
                elseif type == I.SpellCasting.SPELL_TYPE.ESM3Ingredient then
                    message = l10n('MagicIngredientFail', {ingredientName = I.SpellCasting.utils.getMagicRecord(spellcast.id).name})
                end
                caster:sendEvent('SpellcastFailed', {
                    message = message,
                    sound = sound,
                    spellcast = spellcast,
                })
            end
        end
    end

    if not spellcast.failed then
        local record = I.SpellCasting.utils.getMagicRecord(spellcast.id)
        if caster and hasEffectRange(record.effects, core.magic.RANGE.Self) then
            I.SpellCasting.inflict(spellcast, caster, core.magic.RANGE.Self)
            if hasAoe(record.effects, core.magic.RANGE.Self) then
                core.sendGlobalEvent('ExplodeSpell', {
                    spellcast = spellcast,
                    options = {
                        range = core.magic.RANGE.Self,
                        position = caster.position,
                    }
                })
            end
        end

        local target = getTarget(spellcast)
        if target and hasEffectRange(record.effects, core.magic.RANGE.Touch) then
            local hitPos = touchExplodePosition(caster, target)
            I.SpellCasting.inflict(spellcast, target, core.magic.RANGE.Touch)
            if hasAoe(record.effects, core.magic.RANGE.Touch) then
                core.sendGlobalEvent('ExplodeSpell', {
                    spellcast = spellcast,
                    options = {
                        range = core.magic.RANGE.Touch,
                        position = hitPos,
                        ignore = {
                            [target.id] = true
                        }
                    }
                })
            end
        end

        -- Can't launch a magic projectile underwater
        if spellcast.projectile and not casterIsSwimming then
            core.sendGlobalEvent('LaunchProjectile', {
                actor = caster,
                spellcast = spellcast,
                options = spellcast.projectile,
                target = target,
            })
        end
    end
end

return {
    calculateBaseEnchantmentCastCost = calculateBaseEnchantmentCastCost,
    calculateBaseCastCost = calculateBaseCastCost,
    calculateEffectCost = calculateEffectCost,
    calculateIngredientSuccessChance = calculateIngredientSuccessChance,
    calculateProjectileDiffuseColor = calculateProjectileDiffuseColor,
    calculateProjectileSpeed = calculateProjectileSpeed,
    calculateSpellBaseChanceAndSchool = calculateSpellBaseChanceAndSchool,
    calculateSpellSuccessChance = calculateSpellSuccessChance,
    calculateTotalEffectCost = calculateTotalEffectCost,
    filterApplicableEffects = filterApplicableEffects,
    filterByIndex = filterByIndex,
    getChance = getChance,
    getEffectsByRange = getEffectsByRange,
    getCostCharge = getCostCharge,
    getCostFatigue = getCostFatigue,
    getCostMagicka = getCostMagicka,
    getFailureSound = getFailureSound,
    getMagicRecord = getMagicRecord,
    getProjectileParams = getProjectileParams,
    hasAoe = hasAoe,
    hasEffectRange = hasEffectRange,
    inflict = inflict,
    isPower = isPower,
    playMagicEffects = playMagicEffects,
    settings = settings,
    validateSpellcast = validateSpellcast,
    releaseSpell = releaseSpell,
    targetIsValid = targetIsValid,
    SPELL_TYPE = SPELL_TYPE,
}
