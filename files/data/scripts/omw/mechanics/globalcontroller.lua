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
local common = require('scripts.omw.mechanics.common')

-- Settings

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

local function onLaunchProjectile(data)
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

local function onModifyItemCharge(data)
    local amount = data.amount
    local item = data.item
    if item and amount and amount ~= 0 then
        local charge = I.SpellCasting.getItemCharge(item)
        if amount < 0 and charge + amount < 0 then
            amount = -charge
            print('Warning: Tried to consume more charge than available to the item')
        end
        Item.setEnchantmentCharge(item, charge + amount)
    end
end

local function onConsumeItem(data)
    local item = data.item
    local amount = data.amount
    if amount > item.count then
        print('Warning: tried to consume '..tostring(amount)..' '..tostring(item)..'s, but there were only '..tostring(item.count))
        amount = item.count
    end
    item:remove(data.amount)
end

local function onPlaySound3d(data)
    if data.sound then
        core.sound.playSound3d(data.sound, data.position, data.options)
    elseif data.file then
        core.sound.playSoundFile3d(data.file, data.position, data.options)
    end
end

return {
    engineHandlers = {
        onProjectileHit = function(id, result)
            local projectile = projectiles[id]
            if not projectile then return end

            if projectile.spell then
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

    eventHandlers = { 
        LaunchProjectile = onLaunchProjectile,
        ModifyItemCharge = onModifyItemCharge,
        SpawnVfx = function(data)
            world.vfx.spawn(data.model, data.position, data.options)
        end,
        PlaySound3d = onPlaySound3d,
        ConsumeItem = onConsumeItem,
        Lock = function(data)
            Lockable.lock(data.target, data.magnitude)
        end,
        Unlock = function(data)
            Lockable.unlock(data.target)
        end,
    },
}
