local async = require('openmw.async')
local types = require('openmw.types')
local Actor = types.Actor
local Player = types.Player
local Lockable = types.Lockable
local Item = require('openmw.types').Item
local I = require('openmw.interfaces')
local util = require('openmw.util')
local world = require('openmw.world')
local core = require('openmw.core')
local auxUtil = require('openmw_aux.util')
local common = require('scripts.omw.spellcasting.common')

-- Settings
local settings = require('scripts.omw.spellcasting.settings')
local areaEffectsHitCaster = false
local normalizeRaceSpeed = false
local function updateSettings()
    areaEffectsHitCaster = settings.spellcasting:get('areaEffectsHitCaster')
    normalizeRaceSpeed = settings.spellcasting:get('normalizeRaceSpeed')
end
settings.spellcasting:subscribe(async:callback(updateSettings))
updateSettings()

local function tableHasValue(table, value)
    if table == nil then return false end
    for _, v in pairs(table) do
        if v == value then return true end
    end
    return false
end

local function copyTable(table)
    local t = {}
    for k, v in pairs(table) do
        t[k] = v
    end
    return t
end

local function targetIsValid(target)
    return target ~=nil and (Actor.objectIsInstance(target) or Lockable.objectIsInstance(target))
end

function explodeEffect(position, effect)
    local mgef = core.magic.effects.records[effect.id]
    local areaStatic = mgef.areaStatic
    if areaStatic == nil or areaStatic == "" then
        areaStatic = "VFX_DefaultArea"
    end

    -- Although we are in a global context, allowing us to call core.vfx.spawn directly,
    -- spawn an event to allow custom handlers.
    core.sendGlobalEvent('SpawnVfx', {
        model = types.Static.record(areaStatic).model,
        position = position,
        options = {
            particleTextureOverride = mgef.texture,
            scale = effect.area * 2,
        },
    })

    local areaSound = mgef.areaSound
    if areaSound == nil or areaSound == "" then
        local school = core.stats.Skill.record(mgef.school).school
        areaSound = school.areaSound
    end
    core.sendGlobalEvent('PlaySound3d', {sound = areaSound, position = position})
end

local function explodeSpell(spellcast, options)
    -- Generates a list of affected actors and sends events their way
    local record = I.SpellCasting.utils.getMagicRecord(spellcast.id)
    local effects = I.SpellCasting.utils.getEffectsByRange(record.effects, options.range)
    if not effects or #effects == 0 then
        return
    end

    local position = options.position
    if not position then
        if spellcast.target then
            position = spellcast.target.position
        else
            print('Warning: Tried to explode a spell with no target or position')
            return
        end
    end

    local casterIsActor = spellcast.caster and Actor.objectIsInstance(spellcast.caster)

    local ignore = options.ignore
    if spellcast.caster and not areaEffectsHitCaster then
        if not ignore then ignore = {} end
        ignore[#ignore + 1] = spellcast.caster
    end

    local applicableEffects = {}
    local maxArea = 0
    -- First generate a list of applicable effects and compute maxArea
    for _, effect in pairs(effects) do
        if effect.area > 0 and (casterIsActor or not effect.casterLinked) then
            applicableEffects[#applicableEffects + 1] = effect
            maxArea = math.max(effect.area, maxArea)
            explodeEffect(position, effect)
        end
    end
    if #applicableEffects == 0 then
        return false
    end

    -- If maxArea == 0, this means there was no AOE so we can exit early.
    if maxArea <= 0 then return end

    -- Get all objects within maxArea
    local objectsInRange = world.getObjectsInRange(position, maxArea * util.constants.GameUnitsPerFoot)
    local eventOptions = copyTable(spellcast)

    -- For each object compute each effect in range and apply
    for _, object in pairs(objectsInRange) do
        if not tableHasValue(ignore, object) then
            local effects = {}
            local distance = (object.position - position):length() / util.constants.GameUnitsPerFoot
            for _, effect in pairs(applicableEffects) do
                if distance < effect.area then
                    effects[#effects + 1] = effect.index
                end
            end
            eventOptions.effects = effects
            object:sendEvent('ApplyMagicEffects', eventOptions)
        else
        end
    end
end

local function breakInvisibility(actor)
    Actor.activeEffects(actor):remove(core.magic.EFFECT_TYPE.Invisibility)
end

local function onMagicBoltHit(data)
    local projectile = data.projectile
    local result = data.result
    local spellcast = projectile.spellcast

    local target = result.hitObject
    local haveValidTarget = target and (Actor.objectIsInstance(target) or Lockable.objectIsInstance(target))
    local options = {
        position = result.hitPos,
        range = core.magic.RANGE.Target,
        ignore = spellcast.ignore or {},
    }

    if haveValidTarget then
        I.SpellCasting.inflict(spellcast, target, options.range)
    end

    local record = I.SpellCasting.utils.getMagicRecord(spellcast.id)
    local effects = I.SpellCasting.utils.getEffectsByRange(record.effects, options.range)
    for _, effect in pairs(effects) do
        if not (effect.area > 0 or haveValidTarget) then
            -- Non-aoe effects spawn a magical orb when the magic bolt misses
            local mgef = core.magic.effects.records[effect.id]
            local static = mgef.areaStatic
            if static == nil or static == "" then
                static = "VFX_DefaultArea"
            end
            core.sendGlobalEvent('SpawnVfx', {
                model = types.Static.record(static).model,
                position = result.hitPos,
                options = { particleTextureOverride = mgef.texture }
            })
        end
    end

    if common.hasAoe(effects) then
        if haveValidTarget then
            options.ignore[#options.ignore+1] = target
        end
        I.SpellCasting.explodeSpell(spellcast, options)
    end
end

local function itemOrIdAsId(itemOrId)
    if type(itemOrId) == 'string' then
        return itemOrId
    else
        return itemOrId.type.record(itemOrId).id
    end
end

local interface = auxUtil.shallowCopy(I.SpellCasting)
interface.formulas = auxUtil.shallowCopy(I.SpellCasting.formulas)
interface.utils = auxUtil.shallowCopy(I.SpellCasting.utils)

interface.breakInvisibility = breakInvisibility
interface.explodeSpell = explodeSpell
interface.getCostCharge = function(itemOrId, actor)
    return common.getCostCharge(itemOrIdAsId(itemOrId), actor)
end
interface.getCostMagicka = common.getCostMagicka
interface.getCostFatigue = function(id, actor)
    return common.getCostFatigue(id, actor)
end
interface.getCostItem = common.getCostItem
interface.getCostHealth = function(id)
    return nil
end
interface.getSchool = function(id, actor)
    local record = I.SpellCasting.utils.getMagicRecord(id)
    local _, school = I.SpellCasting.formulas.calculateSpellBaseChanceAndSchool(record, actor)
    return school
end
interface.inflict = common.inflict
interface.SPELL_TYPE = common.SPELL_TYPE

interface.formulas.calculateBaseEnchantmentCastCost = common.calculateBaseEnchantmentCastCost
interface.formulas.calculateBaseCastCost = common.calculateBaseCastCost
interface.formulas.calculateEffectCost = common.calculateEffectCost
interface.formulas.calculateProjectileDiffuseColor = common.calculateProjectileDiffuseColor
interface.formulas.calculateProjectileSpeed = function(effects, actor) common.calculateProjectileSpeed(effects, actor, normalizeRaceSpeed) end
interface.formulas.calculateSpellBaseChanceAndSchool = common.calculateSpellBaseChanceAndSchool
interface.formulas.calculateSpellSuccessChance = common.calculateSpellSuccessChance
interface.formulas.calculateTotalEffectCost = common.calculateTotalEffectCost

interface.utils.filterByIndex = common.filterByIndex
interface.utils.getEffectsByRange = common.getEffectsByRange
interface.utils.getFailureSound = function(id, actor) common.getFailureSound(id, actor) end
interface.utils.getMagicRecord = common.getMagicRecord
interface.utils.getProjectileParams = function(effects, actor) common.getProjectileParams(effects, actor, false) end
interface.utils.playMagicEffects = common.playMagicEffects
interface.utils.isPower = common.isPower
interface.utils.playCastingEffects = common.playCastingEffects


return {
    interfaceName = 'SpellCasting',
    interface = interface,

    eventHandlers = {
        ExplodeSpell = function(data)
            I.SpellCasting.explodeSpell(data.spellcast, data.options)
        end,
        MagicBoltHit = onMagicBoltHit,
    },
}
