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

local function processActor(actor, dt)
    if not NPC.objectIsInstance(actor) then return end

    local submerged = Actor.isSubmerged(actor)
    local hasWaterBreathing = Actor.activeEffects(actor):getEffect(WaterBreathing).magnitude > 0

    if submerged and not hasWaterBreathing then
        local timeLeft
        if Actor.isKnockedDown(actor) then
            timeLeft = 0
        else
            timeLeft = math.max(0, NPC.getBreathTimer(actor) - dt)
        end
        NPC.setBreathTimer(actor, timeLeft)

        if timeLeft == 0 and not world.isGodMode() then
            actor:sendEvent('ModifyStat', { stat = 'health', amount = -fSuffocationDamage * dt })
            if not core.sound.isSoundPlaying(drownSound, actor) then
                actor:sendEvent('PlaySound3d', { sound = drownSound })
            end
            if Player.objectIsInstance(actor) then
                actor:sendEvent('DrownOverlay', {})
            end
        end

        if not Player.objectIsInstance(actor) and timeLeft < fHoldBreathTime / 2 then
            actor:sendEvent('StartAIPackage', { type = 'Breathe', cancelOther = false })
        end
    else
        NPC.setBreathTimer(actor, fHoldBreathTime)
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
