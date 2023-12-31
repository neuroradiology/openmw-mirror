local util = require('openmw.util')
local core = require('openmw.core')
local animation = require('openmw.animation')
local Actor = require('openmw.types').Actor
local Player = require('openmw.types').Player
local NPC = require('openmw.types').NPC
local Creature = require('openmw.types').Creature
local Skill = core.stats.Skill

local function feetToGameUnits(feet)
    return math.ceil(util.constants.GameUnitsPerFoot) * feet
end

local function chooseRandomGroup(obj, group)
    local numGroups = 0
    while animation.hasGroup(obj, group..tostring(numGroups + 1)) do
        numGroups = numGroups + 1
    end

    local min = 1
    if animation.hasGroup(obj, group) then
        min = 0
    end

    local selected = util.randIntUniform(min, numGroups)

    if selected == 0 then
        return group
    else
        return group..tostring(selected)
    end
end

local function chooseRandomAttackAnimation(obj)
    local group = "attack"
    if(Actor.isSwimming(obj)) then
        group = "swimattack"
    end
    return chooseRandomGroup(obj, group)
end

local function callHandlers(handlers, data)
    for i = #handlers, 1, -1 do
        if handlers[i](data) == false then
            return false -- skip other handlers
        end
    end
    return true
end

local function getSkill(actor, skillId)
    if not actor then print ('why') end
    if not skillId then print ('why2') end
    print(skillId)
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
    chooseRandomGroup = chooseRandomGroup,
    chooseRandomAttackAnimation = chooseRandomAttackAnimation,
    callHandlers = callHandlers,
    getSkill = getSkill,
    getFatigueMultiplier = getFatigueMultiplier,
}
