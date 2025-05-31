local async = require('openmw.async')
local types = require('openmw.types')
local animation = require('openmw.animation')
local Actor = types.Actor
local Player = types.Player
local Lockable = types.Lockable
local Item = require('openmw.types').Item
local I = require('openmw.interfaces')
local util = require('openmw.util')
local world = require('openmw.world')
local core = require('openmw.core')
local common = require('scripts.omw.spellcasting.common')

-- Settings
local settings = require('scripts.omw.spellcasting.settings')
local areaEffectsHitCaster = false
local function updateSettings()
    areaEffectsHitCaster = settings.spellcasting:get('areaEffectsHitCaster')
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

local function targetIsValid(target)
    return target ~=nil and (Actor.objectIsInstance(target) or Lockable.objectIsInstance(target))
end

local function inflict(spell, target, options)
    local effects = common.getEffectsByRange(spell.id, options.range)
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

    if Actor.objectIsInstance(target) then
        target:sendEvent('ApplyMagicEffects', eventParams)
    else
        eventParams.options.target = target
        core.sendGlobalEvent('ApplyMagicEffects', eventParams)
    end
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

local function explodeSpell(spell, position, options)
    -- Generates a list of affected actors and sends events their way
    local effects = common.getEffectsByRange(spell.id, options.range)
    if not effects or #effects == 0 then
        return
    end

    local casterIsActor = options.caster and Actor.objectIsInstance(options.caster)

    local ignore = options.ignore
    if options.caster and not areaEffectsHitCaster then
        if not ignore then ignore = {} end
        ignore[#ignore + 1] = options.caster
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

    -- Make a template params table so we don't have to rebuilt all of it for each target
    local eventParams = {
        spell = spell,
        options = {
            ignoreResistances = options.ignoreResistances,
            ignoreSpellAbsorption = options.ignoreSpellAbsorption,
            ignoreReflect = options.ignoreReflect,
            caster = options.caster,
            target = object,
        },
    }

    -- For each object compute each effect in range and apply
    for _, object in pairs(objectsInRange) do
        if not tableHasValue(ignore, object) then
            local effectsFilter = {}
            local distance = (object.position - position):length() / util.constants.GameUnitsPerFoot
            for _, effect in pairs(applicableEffects) do
                if distance < effect.area then
                    effectsFilter[#effectsFilter + 1] = effect.index
                end
            end
            eventParams.options.effectsFilter = effectsFilter
            if Actor.objectIsInstance(object) then
                object:sendEvent('ApplyMagicEffects', eventParams)
            else
                core.sendGlobalEvent('ApplyMagicEffects', eventParams)
            end
        end
    end
end

function playEffects(target, type, effects)
    local addedStatic = {}
    local addedSounds = {}
    for _, effect in pairs(effects) do
        local mgef = core.magic.effects.records[effect.id]
        local school = core.stats.Skill.record(mgef.school).school

        local sound = mgef[type..'Sound']
        if not sound or sound == '' then sound = school[type..'Sound'] end
        if not addedSounds[sound] then
            addedSounds[sound] = true
            core.sendGlobalEvent('PlaySound3d', {sound = sound, position = target.position})
        end

        local static = mgef[type..'Static']

        if not static or static == '' then static = 'vfx_default'..type end
        if not addedStatic[static] then
            addedStatic[static] = true
            core.sendGlobalEvent('SpawnVfx', {
                position = target.position,
                model = types.Static.record(static).model,
                options = {
                    vfxId = mgef.id,
                    particleTextureOverride = mgef.texture,
                    loop = false,
                }
            })
        end
    end
end

local function onApplyMagicEffects(data)
    -- Non-actors do not have an active spell store so we have to manually
    -- apply the effects of open/lock spells here.
    local spell = data.spell
    local target = data.target
    if not target or not Lockable.objectIsInstance(target) then
        return
    end

    local effects = common.getEffects(spell.id, data.effectsFilter)

    -- Lockables are only affected by Lock/Unlock spells
    local playEffects = {}
    for _, effect in pairs(effects) do
        if effect.id == core.magic.EFFECT_TYPE.Lock then
            local magnitude = util.randIntUniformClosed(effect.magnitudeMin, effect.magnitudeMax)
            local lockLevel = Lockable.getLockLevel(target)
            if magnitude >= lockLevel or not Lockable.isLocked(target) then
                playEffects[#playEffects + 1] = effect
                Lockable.lock(target, magnitude)
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock', position = target.position})
                if data.caster then
                    data.caster:sendEvent('ShowMessage', { message = '#{sMagicLockSuccess}' })
                end
            end
        end
        if effect.id == core.magic.EFFECT_TYPE.Open and Lockable.isLocked(target) then
            local magnitude = util.randIntUniformClosed(effect.magnitudeMin, effect.magnitudeMax)
            local lockLevel = Lockable.getLockLevel(target)
            if magnitude >= lockLevel then
                playEffects[#playEffects + 1] = effect
                Lockable.unlock(target)
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock', position = target.position})
                if data.caster then
                    data.caster:sendEvent('ShowMessage', { message = '#{sMagicOpenSuccess}' })
                end
            else
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock Fail', position = target.position})
            end
        end
    end

    for _, effect in pairs(playEffects) do
        local mgef = core.magic.effects.records[effect.id]
        vfxLocal[#vfxLocal + 1] = mgef.hitStatic
        -- TODO: Need to add glow to target, but can't do it from global because
        -- we cannot access animations from here.
        --animation.addGlow(target, mgef.color, 1.5)
    end

    if #vfxTargets > 0 then
        playEffects(target, 'hit', playEffects)
    end
end

local function onMagicBoltHit(data)
    local projectile = data.projectile
    local result = data.result
    local spell = projectile.spell
    local options = projectile.options

    local target = result.hitObject
    local haveValidTarget = target and (Actor.objectIsInstance(target) or Lockable.objectIsInstance(target))

    options.caster = projectile.actor
    options.range = core.magic.RANGE.Target

    if haveValidTarget then
        I.SpellCasting.inflict(spell, target, options)
    end

    for _, effect in pairs(common.getEffectsByRange(spell.id, options.range)) do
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

    if common.hasAoe(spell.id, options.range) then
        if haveValidTarget then
            options.ignore = { target }
        end
        I.SpellCasting.explodeSpell(spell, result.hitPos, options)
    end
end

return {
    interfaceName = 'SpellCasting',
    interface = {
        inflict = inflict,
        explodeSpell = explodeSpell,
        getItemCharge = common.getItemEnchantmentCharge,
    },

    eventHandlers = {
        ExplodeSpell = function(data)
            I.SpellCasting.explodeSpell(data.spell, data.position, data.options)
        end,
        ApplyMagicEffects =  onApplyMagicEffects,
        MagicBoltHit = onMagicBoltHit,
        Inflict = function(data)
            I.SpellCasting.inflict(data.spell, data.target, data.options)
        end,
    },
}
