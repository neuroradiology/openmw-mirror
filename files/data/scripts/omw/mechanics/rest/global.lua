local async = require 'openmw.async'
local core = require 'openmw.core'
local storage = require 'openmw.storage'
local time = require 'openmw_aux.time'
local types = require 'openmw.types'
local util = require 'openmw.util'
local world = require 'openmw.world'

local I = require 'openmw.interfaces'

local auxUtil = require 'openmw_aux.util'

local gameSettings = {}
local restSettings = storage.globalSection('SettingsGlobalOMWDynamicStats')
local function copySettings()
    for k, v in pairs(restSettings:asTable()) do
        gameSettings[k] = v
    end
end
copySettings()
restSettings:subscribe(async:callback(copySettings))

local restHandlers = {}
local function getLoadedCells()
    local result, _ = auxUtil.mapFilter(world.cells, function(cell) return cell.isLoaded end)
    return result
end

local function getHealthPerHourOfSleep(actor)
    return actor.type.stats.attributes.endurance(actor).modified * 0.1
end

local function getMagickaPerHourOfSleep(actor)
    return actor.type.stats.attributes.intelligence(actor).modified * gameSettings.fRestMagicMult
end

local function getFatiguePerHourOfSleep(actor)
    local endurance = actor.type.stats.attributes.endurance(actor).modified
    local normalizedEncumbrance = util.clamp(actor.type.getEncumbrance(actor) / actor.type.getCapacity(actor), 0.0, 1.0)

    local fatiguePerSecond = (
            gameSettings.fFatigueReturnBase + gameSettings.fFatigueReturnMult * (1 - normalizedEncumbrance)
        ) *
        (gameSettings.fEndFatigueMult * endurance)

    return fatiguePerSecond * time.hour
end

local function getStuntedMagickaDuration(actor)
    local remainingTime = 0.0
    local activeSpells = actor.type.activeSpells(actor)

    for _, spell in pairs(activeSpells) do
        for _, effect in ipairs(spell.effects) do
            if effect.id == core.magic.EFFECT_TYPE.StuntedMagicka then
                if not effect.duration then return -1.0 end
                remainingTime = math.max(remainingTime, effect.durationLeft or 0.0)
            end
        end
    end

    return remainingTime
end

local function getCappedStat(dynamicStat, modifiedValue)
    if dynamicStat.current + modifiedValue > dynamicStat.base then
        return dynamicStat.base - dynamicStat.current
    else
        return modifiedValue
    end
end

local function restoreDynamicStats(actor, hours, sleep)
    if actor.type.isDead(actor) then return end
    local dynamicStats = actor.type.stats.dynamic
    local restored = {}

    if sleep then
        local health, magicka = I.Rest.getHealthPerHourOfSleep(actor), I.Rest.getMagickaPerHourOfSleep(actor)

        local healthRestored = getCappedStat(dynamicStats.health(actor), health * hours)
        if healthRestored > 0 then
            restored.health = healthRestored
        end

        local restoreHours = hours
        local stunted = actor.type.activeEffects(actor):getEffect(core.magic.EFFECT_TYPE.StuntedMagicka).magnitude > 0

        if stunted then
            local remainingTime = getStuntedMagickaDuration(actor)

            if remainingTime > 0 then
                local timeScale = core.getGameTimeScale()

                if timeScale == 0.0 then timeScale = 1.0 end

                restoreHours = math.max(0.0, hours - remainingTime * timeScale / time.hour)
            elseif remainingTime == -1 then
                restoreHours = 0
            end
        end

        if restoreHours > 0 then
            local magickaRestored = getCappedStat(dynamicStats.magicka(actor), magicka * restoreHours)

            if magickaRestored > 0 then
                restored.magicka = magickaRestored
            end
        end
    end

    local fatigue = dynamicStats.fatigue(actor)

    if fatigue.current < fatigue.base then
        local fatiguePerHour = I.Rest.getFatiguePerHourOfSleep(actor)

        local fatigueRestored = getCappedStat(fatigue, fatiguePerHour * hours)
        if fatigueRestored > 0 then
            restored.fatigue = fatigueRestored
        end
    end

    if next(restored) ~= nil then
        if not auxUtil.callEventHandlers(restHandlers, actor, restored, sleep) then
            actor:sendEvent('RestRestore', restored)
        end
    end
end

local function restoreIfValid(actorObject, hours, sleep)
    if not actorObject:isValid() or actorObject.count <= 0 then return end
    restoreDynamicStats(actorObject, hours, sleep)
    return true
end

local function restInLoadedCells(hours, sleep)
    local duration = hours * time.hour
    local timeScale = core.getGameTimeScale()

    if timeScale ~= 0.0 then
        duration = duration / timeScale
    end

    local eventData = { duration = duration }
    for _, cell in ipairs(getLoadedCells()) do
        for _, objectList in ipairs { cell:getAll(types.Player), cell:getAll(types.NPC), cell:getAll(types.Creature) } do
            for _, actor in ipairs(objectList) do
                if restoreIfValid(actor, hours, sleep) then
                    actor:sendEvent('OMWUpdateMagicEffects', eventData)
                end
            end
        end
    end

    world.advanceTime(hours)
end

return {
    interfaceName = 'Rest',
    interface = {
        addRestHandler = function(handler)
            restHandlers[#restHandlers + 1] = handler
        end,
        getFatiguePerHourOfSleep = getFatiguePerHourOfSleep,
        getHealthPerHourOfSleep = getHealthPerHourOfSleep,
        getMagickaPerHourOfSleep = getMagickaPerHourOfSleep,
        triggerRest = restInLoadedCells,
    },
    eventHandlers = {
        triggerRest = restInLoadedCells
    }
}
