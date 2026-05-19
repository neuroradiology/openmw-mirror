local world = require('openmw.world')
local core = require('openmw.core')
local types = require('openmw.types')

local Actor = types.Actor
local NPC = types.NPC
local Player = types.Player

local fHoldBreathTime = core.getGMST('fHoldBreathTime')
local fSuffocationDamage = core.getGMST('fSuffocationDamage')
local WaterBreathing = core.magic.EFFECT_TYPE.WaterBreathing
local drownSound = 'drown'

local function getBreathTimer(actor)
    local t = NPC._getBreathTimer(actor)
    return t == -1 and fHoldBreathTime or t
end

local function isUnderwater(actor)
    local waterLevel = actor.cell and actor.cell.waterLevel
    return waterLevel ~= nil and actor.position.z < waterLevel
end

local function processActor(actor, dt)
    if not NPC.objectIsInstance(actor) then return end
    if Actor.isDead(actor) then return end
    if not Actor.isInActorsProcessingRange(actor) then return end

    local submerged = Actor._isSubmerged(actor)
    local koUnderwater = Actor._isKnockedOut(actor) and isUnderwater(actor)
    local hasWaterBreathing = Actor.activeEffects(actor):getEffect(WaterBreathing).magnitude > 0

    if (submerged or koUnderwater) and not hasWaterBreathing then
        local timeLeft
        if koUnderwater then
            timeLeft = 0
        else
            timeLeft = math.max(0, getBreathTimer(actor) - dt)
        end
        NPC._setBreathTimer(actor, timeLeft)

        if timeLeft == 0 then
            if Player.objectIsInstance(actor) then
                actor:sendEvent('DrownDamage', { amount = fSuffocationDamage * dt, sound = drownSound })
            else
                actor:sendEvent('ModifyStat', { stat = 'health', amount = -fSuffocationDamage * dt })
                if not core.sound.isSoundPlaying(drownSound, actor) then
                    core.sound.playSound3d(drownSound, actor)
                end
            end
        end

        if not Player.objectIsInstance(actor) and timeLeft < fHoldBreathTime / 2 then
            actor:sendEvent('StartAIPackage', { type = 'Breathe', cancelOther = false })
        end
    else
        NPC._setBreathTimer(actor, fHoldBreathTime)
    end
end

return {
    engineHandlers = {
        onUpdate = function(dt)
            if dt <= 0 then return end
            for _, actor in ipairs(world.activeActors) do
                processActor(actor, dt)
            end
        end,
    },
}
