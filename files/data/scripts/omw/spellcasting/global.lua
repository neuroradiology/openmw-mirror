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
    local effects = common.getEffectsByRange(spellcast.id, options.range)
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
    local options = copyTable(spellcast)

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
            options.effects = effects
            object:sendEvent('ApplyMagicEffects', options)
        else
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
        common.inflict(spellcast, target, options.range)
    end

    for _, effect in pairs(common.getEffectsByRange(spellcast.id, options.range)) do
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

    if common.hasAoe(spellcast.id, options.range) then
        if haveValidTarget then
            options.ignore[#options.ignore+1] = target
        end
        I.SpellCasting.explodeSpell(spellcast, options)
    end
end

return {
    interfaceName = 'SpellCasting',
    interface = {
        version = 0,
        explodeSpell = explodeSpell,
        getItemCharge = common.getItemEnchantmentCharge,
        inflict = common.inflict,
        breakInvisibility = breakInvisibility,
    },

    eventHandlers = {
        ExplodeSpell = function(data)
            I.SpellCasting.explodeSpell(data.spellcast, data.options)
        end,
        MagicBoltHit = onMagicBoltHit,
    },
}
