--- Customize how magic effects apply to actors.
--
-- A handler responds to three events in an effect's life on a target:
--  * `onApply` fires once when the effect lands. It runs the one-shot pipeline
--    (reflect/absorb roll, hit notification, FX, magnitude roll for AppliedOnce effects).
--  * `onTick` fires every frame the effect is active. Skip for AppliedOnce effects.
--  * `onRemove` fires once when the effect ends (duration expired, purged, or unloaded).
--
-- Handlers for the same effect id chain in last-in-first-out order. A handler that returns
-- `false` from any callback stops the remaining handlers for that event.
--
-- The piece of an effect that actually changes the target is its "mutation": DamageHealth
-- subtracts from health, FortifyAttribute raises a modifier, RestoreFatigue tops up fatigue.
-- The rest (reflect, spell absorption, hit notification, resistance scaling, FX) is shared
-- across effects. `I.SpellEffects.standardHandler(mutatorFn)` builds a handler that runs the
-- shared behavior and calls your mutator at the right point. The individual building blocks
-- (`canReflect`, `applyReflect`, `calculateResistance`, `applyVanillaHitFx`, etc.) are exposed on
-- `I.SpellEffects` directly for handlers that need finer control.
--
-- After a save load, `onApply` fires again for every effect that was applied before saving.
-- Check `effect.applied` to distinguish a replay (true) from a first application (false);
-- skip one-shot side effects on replay.
--
-- @module SpellEffects
-- @context global
-- @usage local I = require('openmw.interfaces')
-- local types = require('openmw.types')
--
-- -- Retuning a vanilla effect: scale incoming damage. Register a handler whose onTick
-- -- runs before the standard library's; mutate effect.magnitude and let the chain continue.
-- I.SpellEffects.addHandlerForEffect(core.magic.EFFECT_TYPE.DamageHealth, {
--     onApply = function() end,
--     onTick = function(source, target, spell, effect, dt)
--         effect.magnitude = effect.magnitude * 1.5
--     end,
-- })
--
-- -- Implementing a brand-new effect: declare the magic effect record from a LOAD: context
-- -- script (where `openmw.content` is available), then register the handler from a global
-- -- script. `standardHandler` runs the shared pipeline (reflect, absorb, resistance, VFX)
-- -- and calls your mutator with the per-tick magnitude.
-- local content = require('openmw.content') -- LOAD: context only
-- content.magicEffects.records.executionersstrike = {
--     template = content.magicEffects.records.damagehealth,
--     name = "Executioner's Strike",
-- }
-- local function executionerMutator(source, target, spell, effect, tickMagnitude)
--     local health = types.Actor.stats.dynamic.health(target)
--     local maxHealth = health.base + health.modifier
--     local missingFraction = 1 - (health.current / maxHealth)
--     health:adjustCurrent(-tickMagnitude * (1 + missingFraction))
-- end
-- I.SpellEffects.addHandlerForEffect('executionersstrike',
--     I.SpellEffects.standardHandler(executionerMutator))

---
-- A handler must define at least one of `onApply`, `onTick`, `onRemove`. Any callback may
-- return `false` to short-circuit the rest of the chain for that event.
-- @type SpellEffectHandler
-- @field #function onApply Fires once when the effect lands on a target. Signature
-- `(source, target, spell, effect)`. After a save load, fires again for every previously-applied
-- effect; check `effect.applied` (true on replay, false on first application) and skip
-- one-shot side effects accordingly.
-- @field #function onTick Fires every frame the effect is active. Signature
-- `(source, target, spell, effect, dt)`. Skip for AppliedOnce effects (the engine still
-- fires `onApply` and `onRemove` for those).
-- @field #function onRemove Fires once when the effect ends. Signature
-- `(source, target, removed)`. `removed` is a snapshot table with `activeSpellId`,
-- `effectIndex`, `id`, and `magnitude` (the live effect wrapper is no longer valid).

---
-- Read-only map from magic-effect id to the resistance pair used by `calculateResistance`.
-- Each entry has the shape `{ resist = effectId, weakness = effectId }`. Effect ids absent
-- from the map are not scaled.
-- @field [parent=#SpellEffects] #table SPELL_EFFECT_PROTECTIONS

---
-- Returns true when the effect is eligible to be reflected. Intended for use from `onApply`.
-- @function [parent=#SpellEffects] canReflect
-- @param openmw.core#GameObject source
-- @param openmw.core#GameObject target
-- @param openmw.core#ActiveSpell spell
-- @param openmw.core#ActiveSpellEffect effect

---
-- Returns true when the reflect roll succeeds.
-- @function [parent=#SpellEffects] rollReflect
-- @param openmw.core#GameObject target

---
-- Rebuilds the effect onto the caster, removes it from the target, plays the Reflect VFX,
-- and marks the effect for removal (see `removeEffect`).
-- @function [parent=#SpellEffects] applyReflect
-- @param openmw.core#GameObject source
-- @param openmw.core#GameObject target
-- @param openmw.core#ActiveSpell spell
-- @param openmw.core#ActiveSpellEffect effect

---
-- Returns true when the effect is eligible to be absorbed. Intended for use from `onApply`.
-- @function [parent=#SpellEffects] canAbsorb
-- @param openmw.core#GameObject source
-- @param openmw.core#GameObject target
-- @param openmw.core#ActiveSpell spell
-- @param openmw.core#ActiveSpellEffect effect

---
-- Returns true when the absorb roll succeeds.
-- @function [parent=#SpellEffects] rollAbsorb
-- @param openmw.core#GameObject target

---
-- Adds the spell's cost to the target's magicka, removes the effect from the target,
-- plays the Absorb VFX, and marks the effect for removal (see `removeEffect`).
-- @function [parent=#SpellEffects] applyAbsorb
-- @param openmw.core#GameObject source
-- @param openmw.core#GameObject target
-- @param openmw.core#ActiveSpell spell
-- @param openmw.core#ActiveSpellEffect effect

---
-- Returns the magnitude after the target's Resist and Weakness effects. Returns the input
-- unchanged when the effect has no resistance entry or `effect.ignoreResistances` is set.
-- Callers store the result back into `effect.magnitude`.
-- @function [parent=#SpellEffects] calculateResistance
-- @param openmw.core#GameObject source
-- @param openmw.core#GameObject target
-- @param openmw.core#ActiveSpellEffect effect
-- @param #number magnitude

---
-- Wakes the target's AI, marks `source` as hostile, and reports a crime when applicable.
-- No-op when source is `nil`, source equals target, or the effect is not harmful.
-- @function [parent=#SpellEffects] notifyHit
-- @param openmw.core#GameObject source
-- @param openmw.core#GameObject target
-- @param openmw.core#ActiveSpellEffect effect

---
-- Plays the spell's impact VFX and hit sound on the target. Looping continuous VFX play
-- regardless of `spell.skipFx`; one-shot hit sound and impact static are suppressed when it
-- is set.
-- @function [parent=#SpellEffects] applyVanillaHitFx
-- @param openmw.core#GameObject target
-- @param openmw.core#ActiveSpell spell
-- @param openmw.core#ActiveSpellEffect effect

---
-- Builds a handler table that runs Morrowind's vanilla behavior and invokes
-- `mutatorFn(source, target, spell, effect, tickMagnitude)` at the right point: once from
-- `onApply` for AppliedOnce effects, or each `onTick` for continuous effects with
-- `tickMagnitude = magnitude * dt`.
-- @function [parent=#SpellEffects] standardHandler
-- @param #function mutatorFn

return {
    interfaceName = 'SpellEffects',
    interface = {
        --- Interface version
        -- @field [parent=#SpellEffects] #number version
        version = 0,

        --- Marks an effect for removal on the next engine tick. Sets `effect.removing`
        -- and zeroes `effect.timeLeft` — the engine's cleanup pass requires both, so
        -- setting only `removing` would linger the effect at zero magnitude until its
        -- natural duration expires.
        -- @function [parent=#SpellEffects] removeEffect
        -- @param openmw.core#ActiveSpellEffect effect
        removeEffect = function(effect)
            effect.timeLeft = 0
            effect.removing = true
        end,

        --- Register a handler for the given magic effect.
        -- Multiple handlers can be added to the same effect; the most recently added one
        -- runs first, and a handler that returns `false` stops any remaining handlers for
        -- that event.
        -- @function [parent=#SpellEffects] addHandlerForEffect
        -- @param #string effectId The effect's record id, usually
        -- `core.magic.EFFECT_TYPE.<Name>`.
        -- @param #SpellEffectHandler handler
        addHandlerForEffect = function(effectId, handler) end,
    },
}
