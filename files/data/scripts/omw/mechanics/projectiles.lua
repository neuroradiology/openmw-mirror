local async = require('openmw.async')
local types = require('openmw.types')
local animation = require('openmw.animation')
local Actor = types.Actor
local Player = types.Player
local Lockable = types.Lockable
local Item = require('openmw.types').Item
local I = require('openmw.interfaces')
local util = require('openmw.util')
local world = require('openmw.world')
local core = require('openmw.core')

local projectiles = {}

function calculateOriginAndOrientation(actor, target)
    local origin = actor.position
    if Actor.objectIsInstance(actor) then
        local halfExtentsZ = actor:getRenderingHalfExtents().z
        origin = origin + util.vector3(0, 0, halfExtentsZ * 2 * util.constants.TorsoHeight)
    end

    local orientation = util.vector3(0,1,0)
    if target then
        local targetPos = target.position
        targetPos = targetPos + util.vector3(0, 0, target:getHalfExtents().z)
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
end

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
        version = 0,
        launchProjectile = launchProjectile,
    },

    eventHandlers = { 
        LaunchProjectile = launchProjectile,
    },
}
