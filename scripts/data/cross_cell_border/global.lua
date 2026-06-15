local util = require('openmw.util')
local world = require('openmw.world')
local common = require('common')

local function startMoveAcrossExteriorWorld()
    player:teleport('', util.vector3(player.position.x, player.position.y, 10000), util.vector3(0, 0, 0))
    coroutine.yield()
    player:sendEvent('startMoveAcrossExteriorWorld')
end

local function setPlayer(value)
    player = value
end

return {
    engineHandlers = {
        onUpdate = common.makeCoroutineWithErrorReporting(startMoveAcrossExteriorWorld),
        onPlayerAdded = setPlayer,
    },
}
