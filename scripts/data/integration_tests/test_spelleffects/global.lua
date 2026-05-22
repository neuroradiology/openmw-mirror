local testing = require('testing_util')
local core = require('openmw.core')
local util = require('openmw.util')
local types = require('openmw.types')
local world = require('openmw.world')
local I = require('openmw.interfaces')
local debug = require('openmw.debug')

local EFFECT_TYPE = core.magic.EFFECT_TYPE

local health  = types.Actor.stats.dynamic.health
local magicka = types.Actor.stats.dynamic.magicka
local fatigue = types.Actor.stats.dynamic.fatigue

local function caster() return world.players[1] end

local function tick(n)
    for _ = 1, (n or 1) do coroutine.yield() end
end

local cachedTargetRecord = nil
local function getTargetRecord()
    if cachedTargetRecord and types.NPC.records[cachedTargetRecord] then
        return cachedTargetRecord
    end
    local draft = types.NPC.createRecordDraft({
        template = types.NPC.record(world.players[1]),
        name = 'omwtest_target',
    })
    cachedTargetRecord = world.createRecord(draft).id
    return cachedTargetRecord
end

local function makeTarget()
    local player = world.players[1]
    local npc = world.createObject(getTargetRecord())
    npc:teleport(player.cell, player.position + util.vector3(200, 0, 0))
    coroutine.yield()
    return npc
end

local function fillDynamicStats(actor)
    for _, accessor in ipairs({ health, magicka, fatigue }) do
        local stat = accessor(actor)
        stat:adjustCurrent(stat.base + stat.modifier - stat.current)
    end
end

local function pinAbility(actor, spellId)
    types.Actor.spells(actor):add(spellId)
    -- Constant-effect abilities take a frame to register on activeEffects.
    tick(2)
end

local function addTempSpell(target, spellId, opts)
    opts = opts or {}
    types.Actor.activeSpells(target):add({
        id = spellId,
        effects = { 0 },
        caster = opts.caster,
        ignoreReflect = opts.ignoreReflect,
        ignoreSpellAbsorption = opts.ignoreSpellAbsorption,
        ignoreResistances = opts.ignoreResistances,
        skipFx = true,
    })
end

local function isTempSpellActive(actor, spellId)
    return types.Actor.activeSpells(actor):isSpellActive(spellId)
end

local function setupFreshTarget()
    local target = makeTarget()
    fillDynamicStats(target)
    return target
end

local function resetCasterState()
    local p = caster()
    p:teleport('', util.vector3(4096, 4096, 1745), util.transform.identity)
    tick(1)
    fillDynamicStats(p)
end

local function executionerMutator(source, target, spell, effect, tickMagnitude)
    local stat = health(target)
    local missingFraction = 1 - (stat.current / (stat.base + stat.modifier))
    stat:adjustCurrent(-tickMagnitude * (1 + missingFraction))
end
I.SpellEffects.addHandlerForEffect('executionersstrike',
    I.SpellEffects.standardHandler(executionerMutator))

testing.registerGlobalTest('reflect bounces harmful spell back to caster', function()
    resetCasterState()
    local target = setupFreshTarget()
    pinAbility(target, 'omwtest_pin_reflect')

    local spellId = 'omwtest_damage_health'
    local h0 = health(target).current
    addTempSpell(target, spellId, { caster = caster() })
    tick(3)

    testing.expectEqual(isTempSpellActive(caster(), spellId), true,
        'reflected spell should be active on caster')
    testing.expectEqualWithDelta(health(target).current, h0, 1.0,
        'target health should not change when fully reflected')
end)

testing.registerGlobalTest('reflect skipped when ignoreReflect set', function()
    resetCasterState()
    local target = setupFreshTarget()
    pinAbility(target, 'omwtest_pin_reflect')

    local spellId = 'omwtest_damage_health'
    local h0 = health(target).current
    addTempSpell(target, spellId, { caster = caster(), ignoreReflect = true })
    tick(5)

    testing.expectEqual(isTempSpellActive(target, spellId), true,
        'spell with ignoreReflect should remain on target')
    testing.expectGreaterThan(h0 - health(target).current, 0.05,
        'damage should land when reflect is bypassed')
end)

testing.registerGlobalTest('absorb removes spell and refunds target magicka', function()
    resetCasterState()
    local target = setupFreshTarget()
    pinAbility(target, 'omwtest_pin_absorb')

    -- Drain target magicka so the absorb refund is observable below the cap.
    magicka(target):adjustCurrent(-50)
    local m0 = magicka(target).current

    addTempSpell(target, 'omwtest_damage_health', { caster = caster() })
    tick(3)

    testing.expectGreaterThan(magicka(target).current - m0, 0,
        'target magicka should be restored on absorb')
end)

testing.registerGlobalTest('partial resist halves applied magnitude', function()
    resetCasterState()
    local function measureDamage(pinSpell)
        local target = setupFreshTarget()
        if pinSpell then pinAbility(target, pinSpell) end
        local h0 = health(target).current
        local t0 = core.getSimulationTime()
        addTempSpell(target, 'omwtest_damage_health', { caster = caster() })
        tick(20)
        return h0 - health(target).current, core.getSimulationTime() - t0
    end

    local damageNoResist, dtBaseline = measureDamage(nil)
    local damageWithResist, dtResist = measureDamage('omwtest_pin_resist50')

    testing.expectGreaterThan(damageNoResist, 0, 'baseline damage must register')
    testing.expectGreaterThan(damageWithResist, 0, 'resisted damage should still register a fraction')

    local ratio = (damageWithResist / dtResist) / (damageNoResist / dtBaseline)
    testing.expectGreaterThan(ratio, 0.3, 'resisted rate should be roughly half, not near-zero')
    testing.expectLessOrEqual(ratio, 0.7, 'resisted rate should be roughly half, not full')
end)

testing.registerGlobalTest('fully resisted spell is removed', function()
    resetCasterState()
    local target = setupFreshTarget()
    pinAbility(target, 'omwtest_pin_resist100')

    local spellId = 'omwtest_damage_health'
    local h0 = health(target).current
    addTempSpell(target, spellId, { caster = caster() })
    tick(5)

    testing.expectEqual(isTempSpellActive(target, spellId), false,
        'fully resisted spell should be removed')
    testing.expectEqualWithDelta(health(target).current, h0, 0.5,
        'fully resisted spell should not damage health')
end)

testing.registerGlobalTest('damage health', function()
    resetCasterState()
    local target = setupFreshTarget()
    local before = health(target).current
    addTempSpell(target, 'omwtest_damage_health', { caster = caster() })
    tick(10)
    testing.expectGreaterThan(before - health(target).current, 0.05, 'damage should reduce health')
end)

testing.registerGlobalTest('drain health', function()
    resetCasterState()
    local target = setupFreshTarget()
    local before = health(target).current
    addTempSpell(target, 'omwtest_drain_health', { caster = caster() })
    tick(10)
    testing.expectGreaterThan(before - health(target).current, 0.05, 'drain should reduce health')
end)

testing.registerGlobalTest('restore health', function()
    resetCasterState()
    local target = setupFreshTarget()
    health(target):adjustCurrent(-30)
    local before = health(target).current
    addTempSpell(target, 'omwtest_restore_health', { caster = caster() })
    tick(10)
    testing.expectGreaterThan(health(target).current - before, 0.05, 'restore should raise health')
end)

testing.registerGlobalTest('fortify health', function()
    resetCasterState()
    local target = setupFreshTarget()
    local before = health(target).current
    addTempSpell(target, 'omwtest_fortify_health', { caster = caster() })
    tick(5)
    testing.expectGreaterThan(health(target).current - before, 0.5,
        'fortify should raise health past the normal cap')
end)

testing.registerGlobalTest('custom spell effect', function()
    resetCasterState()
    local function measureRate(hpFraction)
        local target = setupFreshTarget()
        local stat = health(target)
        if hpFraction < 1 then stat:adjustCurrent(-(stat.base + stat.modifier) * (1 - hpFraction)) end
        local start = stat.current
        local t0 = core.getSimulationTime()
        addTempSpell(target, 'omwtest_executioners_strike', { caster = caster() })
        tick(5)
        return (start - health(target).current) / (core.getSimulationTime() - t0)
    end

    -- At 100% HP the missing-HP multiplier is ~1; at 50% it's ~1.5. The tick window stays above
    -- zero HP, so the floor at zero doesn't skew the rate.
    local fullRate = measureRate(1.0)
    local lowRate  = measureRate(0.5)

    testing.expectGreaterThan(fullRate, 0, 'full-HP rate should register')
    testing.expectGreaterThan(lowRate, fullRate * 1.3, 'low-HP rate should scale up')
end)

testing.registerGlobalTest('god mode bypasses harmful effect on player', function()
    resetCasterState()
    local p = caster()
    if not debug.isGodMode() then debug.toggleGodMode() end

    local h0 = health(p).current
    types.Actor.activeSpells(p):add({
        id = 'omwtest_damage_health',
        effects = { 0 },
        skipFx = true,
    })
    tick(10)

    testing.expectEqualWithDelta(health(p).current, h0, 0.5,
        'god mode should bypass harmful damage')

    debug.toggleGodMode()
    testing.expectEqual(debug.isGodMode(), false, 'failed to disable god mode after test')
end)

local lifoHandlerActive = false
local lifoHandlerCalled = false
I.SpellEffects.addHandlerForEffect(EFFECT_TYPE.DamageHealth, {
    onApply = function() end,
    onTick = function()
        if not lifoHandlerActive then return end
        lifoHandlerCalled = true
        return false
    end,
})

testing.registerGlobalTest('mod handler runs LIFO and can short-circuit chain', function()
    resetCasterState()
    local target = setupFreshTarget()

    lifoHandlerCalled = false
    lifoHandlerActive = true
    local h0 = health(target).current
    addTempSpell(target, 'omwtest_damage_health', { caster = caster() })
    tick(5)
    lifoHandlerActive = false

    testing.expectEqual(lifoHandlerCalled, true, 'mod handler should run')
    testing.expectEqualWithDelta(health(target).current, h0, 0.5,
        'returning false should stop the standard handler from applying damage')
end)

local replayHandlerActive = false
local replayCallLog = {}
I.SpellEffects.addHandlerForEffect(EFFECT_TYPE.DamageHealth, {
    onApply = function(source, target, spell, effect)
        if not replayHandlerActive then return end
        table.insert(replayCallLog, effect.applied)
    end,
})

-- The production replay path (onActorActive walking active spells on scene entry) only fires
-- after save load, which the integration framework can't easily simulate. This verifies the
-- invariant replay-aware handlers depend on: the first onApply sees effect.applied as false,
-- and a later same-batch onApply sees it as true (the engine re-queues until Lua flips the flag).
testing.registerGlobalTest('effect.applied transitions to true after first dispatch', function()
    resetCasterState()
    local target = setupFreshTarget()

    replayCallLog = {}
    replayHandlerActive = true
    addTempSpell(target, 'omwtest_damage_health', { caster = caster() })
    tick(5)
    replayHandlerActive = false

    testing.expectEqual(replayCallLog[1], false, 'first onApply: effect.applied should be false')
    testing.expectEqual(replayCallLog[#replayCallLog], true,
        'after dispatch settles: effect.applied should be true')
end)

return {
    engineHandlers = {
        onUpdate = testing.updateGlobal,
    },
    eventHandlers = testing.globalEventHandlers,
}
