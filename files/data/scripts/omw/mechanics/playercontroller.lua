local self = require('openmw.self')
local core = require('openmw.core')
local camera = require('openmw.camera')
local nearby = require('openmw.nearby')
local types = require('openmw.types')
local ui = require('openmw.ui')
local util = require('openmw.util')
local input = require('openmw.input')
local debug = require('openmw.debug')
local I = require('openmw.interfaces')

local common = require('scripts.omw.mechanics.common')

local facedObject = nil
local facedObjectUpdateTime = -1
local distanceToFacedObject = -1
local baseInterface = nil  -- will be assigned by `onInterfaceOverride`

local cell = nil
local autodoors = {}

local function updateFacedObject()
    local time = core.getSimulationTime()

    -- Make sure we only perform this potentially expensive action once per frame.
    if input.isProcessingInputEvents() and facedObjectUpdateTime < time then
        facedObjectUpdateTime = time
        
        local screenPos = util.vector2(0.5, 0.5)
        local worldVector = camera.viewportToWorldVector(screenPos)
        local origin = camera.getPosition()
        local activationDistance = I.ActorController.getEffectiveActivationDistance()
        local cameraDistance = camera.getThirdPersonDistance()
        activationDistance = activationDistance + cameraDistance
        local targetPoint = origin + worldVector * activationDistance
        facedObject = nearby.castRenderingRay(origin, targetPoint, {ignore = self})
        
        if facedObject and facedObject.hit then
            local hitVector = facedObject.hitPos - origin
            distanceToFacedObject = hitVector:length() - cameraDistance
        else
            distanceToFacedObject = -1
        end
    end
end

local function getFacedObject()
    updateFacedObject()
    if(facedObject.hit) then
        return facedObject.hitObject, facedObject.hitPos
    end
end

local function getDistanceToFacedObject()
    return distanceToFacedObject
end

local function onCellChange()
    autodoors = {}
    for _, door in ipairs(nearby.doors) do
        if door.type == types.ESM4Door and types.ESM4Door.record(door).isAutomatic then
            autodoors[#autodoors + 1] = door
        end
    end
end

local autodoorActivationDist = 300

local lastAutoActivation = 0
local function processAutomaticDoors()
    if core.getRealTime() - lastAutoActivation < 2 then
        return
    end
    for _, door in ipairs(autodoors) do
        if door.enabled and (door.position - self.position):length() < autodoorActivationDist then
            print('Automatic activation of', door)
            door:activateBy(self)
            lastAutoActivation = core.getRealTime()
        end
    end
end

local pitchStates = {
    [self.mechanics.UPPER_BODY_STATE.None] = true,
    [self.mechanics.UPPER_BODY_STATE.Equipping] = true,
    [self.mechanics.UPPER_BODY_STATE.Unequipping] = true,
    [self.mechanics.UPPER_BODY_STATE.WeaponEquipped] = true,
}

local pitchFactor = 0
local function processFirstPersonPitch(dt)
    if pitchStates[self.mechanics.upperBodyState] then
        pitchFactor = math.max(0, pitchFactor - 0.5 * dt)
    else
        pitchFactor = 1
    end
    local rotateFactor = 0.75 + 0.25 * pitchFactor
    I.AnimationController.setFirstPersonPitch(rotateFactor * self.object.rotation:getPitch())
end

local function resetFirstPersonPitch()
    pitchFactor = 1
end

local function onUpdate(dt)
    if dt <= 0 then
        return
    end

    if self.cell ~= cell then
        cell = self.cell
        onCellChange()
    end
    processAutomaticDoors()
    processFirstPersonPitch(dt)
end
local function onFrame(dt)
    updateFacedObject()
end


local interface = {
    getFacedObject = getFacedObject,
    getDistanceToFacedObject = getDistanceToFacedObject,
    resetFirstPersonPitch = resetFirstPersonPitch,
}

return {
    interfaceName = 'ActorController',
    interface = interface,
    
    engineHandlers = {
        onFrame = onFrame,
        onInterfaceOverride = function(base) 
            baseInterface = base
            interface = common.overrideInterface(interface, base)
        end,
        onUpdate = onUpdate,
    },

    eventHandlers = {
        ShowMessage = function(data)
            if data.message then ui.showMessage(data.message) end
        end
    },
}

