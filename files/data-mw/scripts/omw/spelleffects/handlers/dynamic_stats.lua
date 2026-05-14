local core = require('openmw.core')
local types = require('openmw.types')
local I = require('openmw.interfaces')
local defaults = require('scripts.omw.spelleffects.defaults')

local EFFECT_TYPE = core.magic.EFFECT_TYPE

local HEALTH_EFFECTS = {
    [EFFECT_TYPE.DamageHealth]  = true,
    [EFFECT_TYPE.DrainHealth]   = true,
    [EFFECT_TYPE.RestoreHealth] = true,
}

local function maybeSetCombatTarget(source, target, effect)
    if not HEALTH_EFFECTS[effect.id] then return end
    if not (source and types.Player.objectIsInstance(source)) then return end
    if types.Player.objectIsInstance(target) then return end
    types.Player.setCombatTarget(source, target)
end

local function maybeActivateHitOverlay(target, effect)
    if effect.id ~= EFFECT_TYPE.DamageHealth and effect.id ~= EFFECT_TYPE.DrainHealth then return end
    if not types.Player.objectIsInstance(target) then return end
    types.Player.activateHitOverlay(target)
end

local function dynamicHandler(accessor, opts)
    return defaults.standardHandler(function(source, target, spell, effect, tickMagnitude)
        local stat = accessor(target)
        if not stat then return end
        local delta = opts.sign * tickMagnitude
        if spell.affectsBaseValues then
            stat:adjustBase(delta)
        end
        stat:adjustCurrent(delta, opts.allowBelowZero, opts.allowAboveModified)
        maybeSetCombatTarget(source, target, effect)
        maybeActivateHitOverlay(target, effect)
    end)
end

local function damage(accessor, allowBelowZero)
    return dynamicHandler(accessor, { sign = -1, allowBelowZero = allowBelowZero or false, allowAboveModified = true  })
end
local function drain(accessor)   return dynamicHandler(accessor, { sign = -1, allowBelowZero = true, allowAboveModified = true  }) end
local function restore(accessor) return dynamicHandler(accessor, { sign =  1, allowBelowZero = true, allowAboveModified = false }) end
local function fortify(accessor) return dynamicHandler(accessor, { sign =  1, allowBelowZero = true, allowAboveModified = true  }) end

local health = types.Actor.stats.dynamic.health

I.SpellEffects.addHandlerForEffect(EFFECT_TYPE.DamageHealth,    damage(health))
I.SpellEffects.addHandlerForEffect(EFFECT_TYPE.DrainHealth,     drain(health))
I.SpellEffects.addHandlerForEffect(EFFECT_TYPE.RestoreHealth,   restore(health))
I.SpellEffects.addHandlerForEffect(EFFECT_TYPE.FortifyHealth,   fortify(health))
