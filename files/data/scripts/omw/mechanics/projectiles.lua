local types = require('openmw.types')
local Actor = types.Actor
local NPC = types.NPC
local I = require('openmw.interfaces')
local util = require('openmw.util')
local world = require('openmw.world')
local core = require('openmw.core')

local projectiles = {}

local function getCollisionHeightAdjustedForRenderingScale(actor)
    local halfExtentsZ = actor:getCollisionBoundingBox().halfSize.z
    if NPC.objectIsInstance(actor) then
        -- collision shapes of NPC actors are not scaled by race/gender height.
        -- but in this case we want to scale it
        local npc = NPC.record(actor)
        local race = NPC.races.record(npc.race)
        local height = race.height
        if npc.isMale then
            print('Height['..tostring(actor)..'].m: '..tostring(height.male))
            halfExtentsZ = halfExtentsZ * height.male
        else
            print('Height['..tostring(actor)..'].f: '..tostring(height.female))
            halfExtentsZ = halfExtentsZ * height.female
        end
    end
    return halfExtentsZ * 2
end

local function calculateOriginAndOrientation(actor, target)
    local origin = actor.position
    if Actor.objectIsInstance(actor) then
        origin = origin + util.vector3(0, 0, getCollisionHeightAdjustedForRenderingScale(actor) * util.constants.TorsoHeight)
    end

    local orientation = util.vector3(0,1,0)
    if target then
        local targetPos = target.position
        targetPos = targetPos + util.vector3(0, 0, target:getCollisionBoundingBox().halfSize.z)
        orientation = util.transform.makeRotate(util.vector3(0, 1, 0), targetPos - origin)
    elseif Actor.objectIsInstance(actor) then
        orientation = actor.rotation
    end

    return origin, orientation
end

local function launchProjectile(data)
    local origin = data.origin
    local orientation = data.orientation
    if not origin or not orientation then
        origin, orientation = calculateOriginAndOrientation(data.actor, data.target)
    end

    local id = world.launchProjectile(data.actor, origin, orientation, data.options)
    if id then
        projectiles[id] = data
    end

    return id
end

--- Projectiles interface
-- @module Projectiles
-- @usage require('openmw.interfaces').Projectiles
return {
    engineHandlers = {
        onProjectileHit = function(id, result)
            local projectile = projectiles[id]
            if not projectile then
                -- Projectile not managed by this script, ignore it
                return
            end

            if projectile.spellcast then
                core.sendGlobalEvent('MagicBoltHit', {id = id, result = result, projectile = projectile})
            elseif projectile.bolt then
                -- TODO:
            else
                print('Warning: Unknown projectile')
            end
        end,

        onSave = function() return projectiles end,
        onLoad = function(data, initData)
            if data then
                projectiles = data
            end
        end,
    },

    interfaceName = 'Projectiles',
    interface = {
        --- Interface version
        -- @field [parent=#Projectiles] #number version
        version = 0,

        --- Launch a new projectile
        -- @function [parent=#Projectiles] addOnSpellStartHandler
        -- @param #table options List of options.
        --
        --   * `actor` - The actor that should be consider as responsible for the projectile. The engine will not consider this actor for collisions.
        --   * `options` - See @{openmw.world#ProjectileParams}
        --   * `origin` - Spatial location where the projectile will be launched from.
        --   * `orientation` - The direction the projectile should travel
        --   * `target` - If set, and either origin or orientation is not, origin will be automatically calculatede based on the casting actor, and direction will be set to the direction of the target from the casting actor.
        --
        -- @return #string The ID of the newly generated lua projectile. Can be matched in the onProjectileHit engine handler and related events.
        launchProjectile = launchProjectile,
    },

    eventHandlers = { 
        LaunchProjectile = launchProjectile,
    },
}
