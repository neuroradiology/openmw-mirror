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

-- Actors we have already told to start the Breathe AI package, keyed by id.
-- The package is non-cancellable and self-completes once breath recovers above
-- fHoldBreathTime / 2, so we mirror that lifecycle here to avoid re-sending the
-- StartAIPackage event every frame.
local breathingActors = {}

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
    if Actor.isDead(actor) then
        breathingActors[actor.id] = nil
        return
    end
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

        if not Player.objectIsInstance(actor) then
            if timeLeft < fHoldBreathTime / 2 then
                if not breathingActors[actor.id] then
                    actor:sendEvent('StartAIPackage', { type = 'Breathe', cancelOther = false })
                    breathingActors[actor.id] = true
                end
            else
                -- Breath has recovered above the threshold, so the Breathe
                -- package has self-completed; allow it to be issued again.
                breathingActors[actor.id] = nil
            end
        end
    else
        NPC._setBreathTimer(actor, fHoldBreathTime)
        breathingActors[actor.id] = nil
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
