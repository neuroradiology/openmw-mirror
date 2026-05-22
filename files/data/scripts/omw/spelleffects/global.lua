local core = require('openmw.core')
local types = require('openmw.types')
local debug = require('openmw.debug')
local world = require('openmw.world')
local I = require('openmw.interfaces')
local auxUtil = require('openmw_aux.util')

local handlersForEffect = {}
local tickRegistry = {}

local function addHandlerForEffect(effectId, handler)
    if not effectId then
        error('I.SpellEffects.addHandlerForEffect: effectId is required')
    end
    if type(handler) ~= 'table'
        or (type(handler.onApply) ~= 'function'
            and type(handler.onTick) ~= 'function'
            and type(handler.onRemove) ~= 'function')
    then
        error('I.SpellEffects.addHandlerForEffect: handler must be a table with at least one of onApply, onTick, onRemove')
    end

    local list = handlersForEffect[effectId]
    if list == nil then
        list = {}
        handlersForEffect[effectId] = list
        core.magic._registerSpellEffectHandler(effectId)
    end
    list[#list + 1] = handler
end

local function tickKey(activeSpellId, effectIndex)
    return activeSpellId .. ':' .. effectIndex
end

local function isGodModePlayer(actor)
    return types.Player.objectIsInstance(actor) and debug.isGodMode()
end

local function listHasTick(list)
    for i = 1, #list do
        if list[i].onTick then return true end
    end
    return false
end

local function registerTick(target, source, spell, effect, list)
    if not listHasTick(list) then return end
    local rec = core.magic.effects.records[effect.id]
    if rec and rec.isAppliedOnce then return end
    local bucket = tickRegistry[target.id]
    if bucket == nil then
        bucket = {}
        tickRegistry[target.id] = bucket
    end
    bucket[tickKey(spell.activeSpellId, effect.index)] = {
        source = source,
        spellId = spell.activeSpellId,
        effectIndex = effect.index,
        effectId = effect.id,
        handlers = list,
    }
end

local function unregisterTick(targetId, activeSpellId, effectIndex)
    local bucket = tickRegistry[targetId]
    if not bucket then return end
    bucket[tickKey(activeSpellId, effectIndex)] = nil
    if next(bucket) == nil then
        tickRegistry[targetId] = nil
    end
end

local function onSpellEffectAdded(source, target, spell, effect)
    local list = handlersForEffect[effect.id]
    if not list then return end

    if not effect.applied then
        if effect.flagInvalid then
            I.SpellEffects.removeEffect(effect)
            return
        end
        local rec = core.magic.effects.records[effect.id]
        if rec and rec.harmful and isGodModePlayer(target) then
            I.SpellEffects.removeEffect(effect)
            return
        end
    end

    for i = #list, 1, -1 do
        local handler = list[i]
        if handler.onApply then
            local ok, result = pcall(handler.onApply, source, target, spell, effect)
            if not ok then
                print('I.SpellEffects onApply error for ' .. tostring(effect.id) .. ': ' .. tostring(result))
            elseif result == false then
                break
            end
        end
    end

    if not effect.removing then
        effect.applied = true
        registerTick(target, source, spell, effect, list)
    end
end

local function onSpellEffectRemoved(source, target, removed)
    unregisterTick(target.id, removed.activeSpellId, removed.effectIndex)

    local list = handlersForEffect[removed.id]
    if not list then return end
    for i = #list, 1, -1 do
        local handler = list[i]
        if handler.onRemove then
            local ok, result = pcall(handler.onRemove, source, target, removed)
            if not ok then
                print('I.SpellEffects onRemove error for ' .. tostring(removed.id) .. ': ' .. tostring(result))
            elseif result == false then
                break
            end
        end
    end
end

local function tickActor(target, dt)
    local bucket = tickRegistry[target.id]
    if not bucket then return end

    local activeSpells = types.Actor.activeSpells(target)
    for key, entry in pairs(bucket) do
        local spell, effect = activeSpells:getEffect(entry.spellId, entry.effectIndex)
        if not spell or not effect then
            bucket[key] = nil
        else
            for i = #entry.handlers, 1, -1 do
                local handler = entry.handlers[i]
                if handler.onTick then
                    local ok, result = pcall(handler.onTick, entry.source, target, spell, effect, dt)
                    if not ok then
                        print('I.SpellEffects onTick error for ' .. tostring(entry.effectId) .. ': ' .. tostring(result))
                    elseif result == false then
                        break
                    end
                end
            end
        end
    end
    if next(bucket) == nil then
        tickRegistry[target.id] = nil
    end
end

local function onUpdate(dt)
    if next(tickRegistry) == nil then return end
    for _, actor in ipairs(world.activeActors) do
        if tickRegistry[actor.id] then
            tickActor(actor, dt)
        end
    end
end

local function isTickRegistered(actor, spell, effect)
    local bucket = tickRegistry[actor.id]
    return bucket ~= nil
        and bucket[tickKey(spell.activeSpellId, effect.index)] ~= nil
end

local function replaySpellEffects(actor, spell)
    for _, effect in ipairs(spell.effects) do
        if handlersForEffect[effect.id]
           and not isTickRegistered(actor, spell, effect) then
            onSpellEffectAdded(spell.caster, actor, spell, effect)
        end
    end
end

-- Re-prime handlers after a save load or when an actor enters the active grid.
-- On save load the Lua tick registry is empty but C++ active spells are restored with
-- effect.applied=true; replaying the effects re-registers them with their handlers, and
-- the dispatcher's effect.applied check skips one-shot side effects.
local function onActorActive(actor)
    if next(handlersForEffect) == nil then return end
    for _, spell in pairs(types.Actor.activeSpells(actor)) do
        replaySpellEffects(actor, spell)
    end
end

local interface = auxUtil.shallowCopy(I.SpellEffects)
interface.addHandlerForEffect = addHandlerForEffect

return {
    interfaceName = 'SpellEffects',
    interface = interface,
    engineHandlers = {
        _onSpellEffectAdded = onSpellEffectAdded,
        _onSpellEffectRemoved = onSpellEffectRemoved,
        onActorActive = onActorActive,
        onUpdate = onUpdate,
    },
}
