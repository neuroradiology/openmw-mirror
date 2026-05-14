local types = require('openmw.types')
local core = require('openmw.core')
local util = require('openmw.util')
local I = require('openmw.interfaces')

local EFFECT_TYPE = core.magic.EFFECT_TYPE
local l10n = core.l10n('SpellEffects')

local MAGICKA_RESISTED = {
    resist   = EFFECT_TYPE.ResistMagicka,
    weakness = EFFECT_TYPE.WeaknessToMagicka,
}

local SPELL_EFFECT_PROTECTIONS = {
    [EFFECT_TYPE.DamageHealth] = MAGICKA_RESISTED,
    [EFFECT_TYPE.DrainHealth]  = MAGICKA_RESISTED,
}

local function getMagnitude(target, effectId)
    if not effectId then return 0 end

    local eff = types.Actor.activeEffects(target):getEffect(effectId)
    return (eff and eff.magnitude) or 0
end

-- Static records may be absent in minimal content sets; skip silently rather than error.
local function playStaticVfx(target, staticId, effectId)
    local rec = types.Static.records[staticId]
    if not rec then return end

    types.Actor.addVfx(target, rec.model, { vfxId = effectId })
end

local function resolveHitSound(rec)
    if rec.hitSound and rec.hitSound ~= '' then return rec.hitSound end
    if not rec.school then return nil end

    local skill = core.stats.Skill.records[rec.school]
    return skill and skill.school and skill.school.hitSound
end

local function resolveHitStatic(rec)
    local id = (rec.hitStatic and rec.hitStatic ~= '') and rec.hitStatic or 'VFX_DefaultHit'
    return types.Static.records[id]
end

local function shouldPlayOneShot(target, spell, effect)
    return not spell.skipFx
        and not effect.removing
        and (spell.temporary or spell.fromEquipment)
end

local function showFullyResistedMessage(source, target)
    if types.Player.objectIsInstance(target) then
        types.Player.showMessage(target, l10n('MagicPCResisted'))
    elseif source and types.Player.objectIsInstance(source) then
        types.Player.showMessage(source, l10n('MagicTargetResisted'))
    end
end

local M = {}

M.SPELL_EFFECT_PROTECTIONS = util.makeStrictReadOnly(SPELL_EFFECT_PROTECTIONS)

function M.calculateResistance(source, target, effect, magnitude)
    if effect.ignoreResistances then return magnitude end

    local protection = SPELL_EFFECT_PROTECTIONS[effect.id]
    if not protection then return magnitude end

    local resistanceMagnitude = getMagnitude(target, protection.resist)
    local weaknessMagnitude = getMagnitude(target, protection.weakness)

    local resistancePercentage = resistanceMagnitude - weaknessMagnitude
    if resistancePercentage == 0 then return magnitude end

    return magnitude * math.max(0, 1 - resistancePercentage / 100)
end

function M.canAbsorb(source, target, spell, effect)
    if effect.ignoreSpellAbsorption then return false end
    if source == nil or source == target or not spell.temporary then return false end
    return true
end

function M.rollAbsorb(target)
    local absorbMag = getMagnitude(target, EFFECT_TYPE.SpellAbsorption)
    if absorbMag <= 0 then return false end
    return math.random(0, 99) < absorbMag
end

function M.applyAbsorb(source, target, spell, effect)
    local cost = core.magic.calcSpellCost(spell.id)
    if cost == 0 and spell.item then
        cost = core.magic.getEffectiveEnchantmentCastCost(spell.item.recordId, source)
    end
    if cost > 0 then
        types.Actor.stats.dynamic.magicka(target):adjustCurrent(cost, true, true)
    end

    playStaticVfx(target, 'VFX_Absorb', EFFECT_TYPE.SpellAbsorption)
    types.Actor.activeSpells(target):removeEffect(spell.activeSpellId, effect.index)
    I.SpellEffects.removeEffect(effect)
end

-- Empty damage table bypasses armor, difficulty, and blood; only AI wake, hostile flag, and crime detection are needed for magic damage.
function M.notifyHit(source, target, effect)
    if source == nil or target == source then return end

    local rec = core.magic.effects.records[effect.id]
    if not (rec and rec.harmful) then return end

    target:sendEvent('Hit', {
        damage = {},
        sourceType = 'magic',
        attacker = source,
        successful = true,
    })
end

function M.applyVanillaHitFx(target, spell, effect)
    local rec = core.magic.effects.records[effect.id]
    if not rec then return end

    local oneShot = shouldPlayOneShot(target, spell, effect)

    if oneShot then
        local hitSound = resolveHitSound(rec)
        if hitSound then
            core.sound.playSound3d(hitSound, target)
        end
    end

    -- Continuous VFX represent persistent state, so they play even when one-shot fx are suppressed.
    if not (oneShot or rec.continuousVfx) then return end

    local hitStatic = resolveHitStatic(rec)
    if not (hitStatic and hitStatic.model and hitStatic.model ~= '') then return end

    types.Actor.addVfx(target, hitStatic.model, {
        vfxId = effect.id,
        loop = rec.continuousVfx,
        particleTextureOverride = rec.particle,
    })
end

function M.canReflect(source, target, spell, effect)
    if effect.ignoreReflect then return false end
    if source == nil or source == target or not spell.temporary then return false end

    local rec = core.magic.effects.records[effect.id]
    if rec and rec.unreflectable then return false end
    return true
end

function M.rollReflect(target)
    local reflectMag = getMagnitude(target, EFFECT_TYPE.Reflect)
    if reflectMag <= 0 then return false end
    return math.random(0, 99) < reflectMag
end

function M.applyReflect(source, target, spell, effect)
    playStaticVfx(target, 'VFX_Reflect', EFFECT_TYPE.Reflect)

    types.Actor.activeSpells(source):add({
        id = spell.id,
        caster = core.getClassicReflectedAbsorbSpells() and source or target,
        effects = { effect.index },
        ignoreReflect = true,
        ignoreSpellAbsorption = true,
        skipFx = false,
    })

    types.Actor.activeSpells(target):removeEffect(spell.activeSpellId, effect.index)
    I.SpellEffects.removeEffect(effect)
end

local function rollResisted(source, target, spell, effect)
    local rolled = math.random(effect.minMagnitude, effect.maxMagnitude)
    local magnitude = I.SpellEffects.calculateResistance(source, target, effect, rolled)
    if rolled > 0 and magnitude == 0 then
        showFullyResistedMessage(source, target)
        types.Actor.activeSpells(target):remove(spell.activeSpellId)
        I.SpellEffects.removeEffect(effect)
        return nil
    end
    return magnitude
end

function M.standardHandler(mutatorFn)
    return {
        onApply = function(source, target, spell, effect)
            local se = I.SpellEffects
            local rec = core.magic.effects.records[effect.id]
            local appliedOnce = rec and rec.isAppliedOnce

            if effect.applied then
                return
            end

            if se.canReflect(source, target, spell, effect) and se.rollReflect(target) then
                se.applyReflect(source, target, spell, effect)
                return
            end
            if se.canAbsorb(source, target, spell, effect) and se.rollAbsorb(target) then
                se.applyAbsorb(source, target, spell, effect)
                return
            end

            se.notifyHit(source, target, effect)

            local magnitude = rollResisted(source, target, spell, effect)
            if magnitude == nil then return end

            se.applyVanillaHitFx(target, spell, effect)
            effect.magnitude = magnitude

            if appliedOnce then
                mutatorFn(source, target, spell, effect, magnitude)
            end
        end,
        onTick = function(source, target, spell, effect, dt)
            local rec = core.magic.effects.records[effect.id]
            if rec and rec.isAppliedOnce then return end

            I.SpellEffects.notifyHit(source, target, effect)

            local magnitude = rollResisted(source, target, spell, effect)
            if magnitude == nil then return end

            effect.magnitude = magnitude
            mutatorFn(source, target, spell, effect, magnitude * dt)
        end,
    }
end

return M
