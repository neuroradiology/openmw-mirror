local animation = require('openmw.animation')
local I = require('openmw.interfaces')
local selfObj = require('openmw.self')

local callbacks = {}
local textKeyHandlerInitialized = false

local function textKeyHandler(groupName, key)
    local fullkey = groupName..': '..key
    if callbacks[fullkey] then
        callbacks[fullkey]()
    end
end

local function setTextKeyCallback(groupName, key, callback)
    local fullkey = groupName..': '..key
    callbacks[fullkey] = callback
    if not textKeyHandlerInitialized then
        -- This file must be loadable before the AnimationController, so we cannot assume that
        -- I.AnimationController will exist when this script is loaded. Therefore we defer
        -- the call to addTextKeyHandler.
        I.AnimationController.addTextKeyHandler('', textKeyHandler)
        textKeyHandlerInitialized = true
    end
end

local function unsetTextKeyCallback(groupName, key, callback)
    local fullkey = groupName..': '..key
    if callbacks[fullkey] == callback then
        callbacks[fullkey] = nil
    end
end

local Animation = {
    classname = 'Animation'
}
Animation.__index = Animation

function Animation:new()
    local o = {}
    setmetatable(o, self)
    return o
end

local function deepCopy(tab)
    local new = {}
    if not tab then
        return new
    end
    for k, v in pairs(tab) do
        if type(v) == 'table' then
            v = deepCopy(v)
        end
        new[k] = v
    end
    return new
end

function Animation:create(groupName, params)
    local anim = self:new()
    anim.groupName = groupName
    -- Make a copy of params instead of directly assigning the table.
    anim.params = deepCopy(params)

    if not animation.hasGroup(selfObj, anim.groupName) then
        print('Warning: object['..tostring(selfObj)..'] has no such animation group: '..anim.groupName)
        return nil
    end

    local starttime = anim:getStartTime()
    local stoptime = anim:getStopTime()

    if starttime < 0 or stoptime < 0 or stoptime < starttime then
        print('Warning: animation has invalid start/stop keys startKey='..anim:getStartKey()..', stopKey='..anim:getStopKey()
            ..' with start times '..tostring(starttime)..' and '..tostring(stoptime)..' respectively')
        return nil
    end
    return anim
end

function Animation:getStartKey()
    if self.params.startKey then
        return self.params.startKey
    else
        return "start"
    end
end

function Animation:getStopKey()
    if self.params.stopKey then
        return self.params.stopKey
    else
        return "stop"
    end
end

function Animation:getStartTime()
    local time = animation.getTextKeyTime(selfObj, self.groupName..': '..self:getStartKey())
    if time > 0 then
        return time
    end
    return nil
end

function Animation:getStopTime()
    local time = animation.getTextKeyTime(selfObj, self.groupName..': '..self:getStopKey())
    if time > 0 then
        return time
    end
    return nil
end

function Animation:hasKey(key)
    if not key then return false end
    return self:getTextKeyTime(key) ~= nil
end

function Animation:getTextKeyTime(key)
    local time = animation.getTextKeyTime(selfObj, self.groupName..': '..key)
    if time and time >= self:getStartTime() and time <= self:getStopTime() then
        return time
    end
    return nil
end

function Animation:getTextKeyTimeRelative(key)
    local time = animation.getTextKeyTime(selfObj, self.groupName..': '..key)
    local start = self:getStartTime()
    local stop = self:getStopTime()
    if time >= start and time <= stop then
        return (time - start) / (time - stop)
    end
    return nil
end

function Animation:getCurrentTime()
    if self.state == nil then
        -- Not playing
        return nil
    end

    return animation.getCurrentTime(selfObj, self.groupName)
end

function Animation:getCompletion()
    if self.state == nil then
        -- Not playing
        return nil
    end
    return animation.getCompletion(selfObj, self.groupName)
end

function Animation:isPlaying()
    if self.state == nil then
        -- Not playing
        return false
    end

    local time = self:getCurrentTime()
    return time ~= nil and time >= self:getStartTime() and time < self:getStopTime()
end

function Animation:cancel()
    if self:isPlaying() then animation.cancel(selfObj, self.groupName) end
    if self.callbacks then
        for key, callback in pairs(self.callbacks) do
            unsetTextKeyCallback(self.groupName, key, callback)
        end
    end
end

function Animation:getLoopCount()
    if self:isPlaying() then return animation.getLoopCount(selfObj, self.groupName) end
    return 0
end

function Animation:setCallback(key, callback)

    print('adding a callback for key '..key)
    if self:hasKey(key) then
        if not self.callbacks then self.callbacks = {} end
        self:unsetCallback(key)
        self.callbacks[key] = callback
        return true
    end
    print('failed to add key')
    return false
end

function Animation:unsetCallback(key)
    if self.callbacks then
        if self.callbacks[key] then
            unsetTextKeyCallback(self.groupName, key, callback)
        end
        self.callbacks[key] = nil
    end
end

function Animation:play()
    if self.callbacks then
        for key, callback in pairs(self.callbacks) do
            setTextKeyCallback(self.groupName, key, callback)
        end
    end
    I.AnimationController.playBlendedAnimation(self.groupName, self.params)
    self.state = {}
    self:update()
end

function Animation:update()
    if self.state then
        if self:isPlaying() then
            self.state.completion = self:getCompletion()
            self.state.loopCount = self:getLoopCount()
        elseif self.params.autoDisable then
            self:cancel()
        end
    end
end

function Animation:save()
    local data = {}
    for k, v in pairs(self) do
        if k ~= 'callbacks' and type(k) ~= 'function' then
            data[k] = v
        end
    end
    return data
end

function Animation:load(data)
    return self:create(data)
end

function Animation:resume()
    if self.state then
        -- Resume animation where it was, but also retain original startpoint params
        -- value if there was one
        if not self.params then
            self.params = {
				startPoint = self.state.completion
			}
            self:play()
            self.params = nil
        else
            local originalStartpoint = self.params.startPoint
            self.params.startPoint = self.state.completion
            self:play()
            self.params.startPoint = originalStartpoint
        end
        return true
    end
    return false
end

Animation.DefaultWeaponPriority = {
    [animation.BONE_GROUP.RightArm] = animation.PRIORITY.Weapon,
    [animation.BONE_GROUP.LeftArm] = animation.PRIORITY.Weapon,
    [animation.BONE_GROUP.Torso] = animation.PRIORITY.Weapon,
    [animation.BONE_GROUP.LowerBody] = animation.PRIORITY.WeaponLowerBody
}

return Animation
