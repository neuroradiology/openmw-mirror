local self = require('openmw.self')
local I = require('openmw.interfaces')
local types = require('openmw.types')
local util = require('openmw.util')
local core = require('openmw.core')
local nearby = require('openmw.nearby')
local auxUtil = require('openmw_aux.util')

local function onStartCombat(target, targetAllies)
    -- Don't add duplicate packages nor add packages to dead actors.
    if types.Actor.isDead(self.object) or I.AI.isInCombat(target) then return end

    -- The target is somehow the same as the actor. Early-out.
    if self.object == target then
        -- We don't care about dialogue filters since the target is invalid.
        -- We still want to play the combat taunt.
        core.dialogue._runDialogueSay(self.object, "attack")
        if not I.AI.isInCombat() then
            types.Actor.stats.ai._resetFriendlyHits(self.object)
        end
        return
    end

    local inCombat = I.AI.isInCombat()
    local shout = not inCombat

    if inCombat then
        local function isInCombatWithOneOf(allies)
            for _, ally in ipairs(allies) do
                if I.AI.isInCombat(ally) then
                    return true
                end
            end
            return false
        end
        if targetAllies and #targetAllies > 0 then
            shout = not isInCombatWithOneOf(targetAllies)
        else
            shout = I.AI.isInCombat(target)
            if not shout then
                local sidingActors = types.Actor._getActorsSidingWith(target)
                shout = not isInCombatWithOneOf(sidingActors)
            end
        end
    end
    if I.AI.startPackage { type = 'Combat', target = target } == false then return end
    if target.type == types.Player then
        -- if guard starts combat with player, guards pursuing player should do the same
        local function getActorClass(actor)
            return actor.type.records[actor.recordId].class
        end
        if getActorClass(self) == 'guard' then
            -- Stops guard from ending combat if player is unreachable
            types.Actor.stats.ai._setHitAttemptActor(self.object, target)
            for _, actor in ipairs(nearby.actors) do
                if actor:isValid() and getActorClass(actor) == 'guard' then
                    actor:sendEvent('OMWGuardStartCombat', { target = target })
                end
            end
        end
    end

    -- Must be done after the target is set up, so that CreatureTargetted dialogue filter works properly
    if shout then
        core.dialogue._runDialogueSay(self.object, "attack")
    end
end

local function onGuardStartCombat(data)
    local activePackage = I.AI.getActivePackage()
    if activePackage and activePackage.type == 'Pursue' then
        if I.AI.startPackage { type = 'Combat', target = data.target } == false then return end
        I.AI.removePackages('Pursue')
        -- Stops guard from ending combat if player is unreachable
        types.Actor.stats.ai._setHitAttemptActor(self.object, data.target)
    end
end

return {
    engineHandlers = {
        _onStartCombat = onStartCombat,
    },
    eventHandlers = {
        OMWGuardStartCombat = onGuardStartCombat
    }
}
