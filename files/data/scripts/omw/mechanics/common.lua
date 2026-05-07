local util = require('openmw.util')
local core = require('openmw.core')
local Actor = require('openmw.types').Actor
local Player = require('openmw.types').Player
local NPC = require('openmw.types').NPC
local Creature = require('openmw.types').Creature
local Skill = core.stats.Skill

local function feetToGameUnits(feet)
    return math.ceil(util.constants.GameUnitsPerFoot) * feet
end

local function getSkill(actor, skillId)
    if Creature.objectIsInstance(actor) then
        local specialization = core.stats.Skill.record(skillId).specialization
        local creatureRecord = Creature.record(actor)
        return creatureRecord[specialization..'Skill']
    else
        return NPC.stats.skills[skillId](actor).modified
    end
end

local function getFatigueMultiplier(actor)
    local fatigue = Actor.stats.dynamic.fatigue(actor)
    local current = fatigue.current
    local max = fatigue.base + fatigue.modifier

    local normalized = 0
    if math.floor(max) ~= 0 then
        normalized = 1 - math.max(0, current / max)
    end

    local fFatigueBase = core.getGMST('fFatigueBase')
    local fFatigueMult = core.getGMST('fFatigueMult')
    return fFatigueBase - fFatigueMult * normalized
end

local function getCollisionDistance(actor1, actor2)
    if not (actor1 and actor2) then
        return 0
    end
    local distance = (actor2.position - actor1.position):length()
    distance = distance - actor2:getCollisionBoundingBox().halfSize.y
    distance = distance - actor1:getCollisionBoundingBox().halfSize.y
    return distance
end

return {
    overrideInterface = function(table, base)
        -- copy base but only the entries that aren't already present (overridden)
        for k, v in pairs(base) do
            if table[k] == nil then
                table[k] = v
            end
        end
    end,
    feetToGameUnits = feetToGameUnits,
    getCollisionDistance = getCollisionDistance,
    getSkill = getSkill,
    getFatigueMultiplier = getFatigueMultiplier,
}
