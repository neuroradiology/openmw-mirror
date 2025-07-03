---
-- Animation controller interface
-- @module AnimationController
-- @usage local anim = require('openmw.animation')
-- local I = require('openmw.interfaces')
--
-- -- play spellcast animation
-- I.AnimationController.playBlendedAnimation('spellcast', { startKey = 'self start', stopKey = 'self stop', priority = {
--      [anim.BONE_GROUP.RightArm] = anim.PRIORITY.Weapon,
--      [anim.BONE_GROUP.LeftArm] = anim.PRIORITY.Weapon,
--      [anim.BONE_GROUP.Torso] = anim.PRIORITY.Weapon,
--      [anim.BONE_GROUP.LowerBody] = anim.PRIORITY.WeaponLowerBody
--      } })
--
-- @usage -- react to the spellcast release textkey
-- I.AnimationController.addTextKeyHandler('spellcast', function(groupName, key)
--     -- Note, Lua is 1-indexed so have to subtract 1 less than the length of 'release'
--     if key.sub(key, #key - 6) == 'release' then
--         print('Abra kadabra!')
--     end
-- end)
--
-- @usage -- Add a text key handler that will react to all keys
-- I.AnimationController.addTextKeyHandler('', function(groupName, key)
--     if key.sub(key, #key - 2) == 'hit' and not key.sub(key, #key - 7) == ' min hit' then
--         print('Hit!')
--     end
-- end)
--
-- @usage -- Make a handler that changes player attack speed based on current fatigue
-- I.AnimationController.addPlayBlendedAnimationHandler(function (groupName, options)
--     local stop = options.stopKey
--     if #stop > 10 and stop.sub(stop, #stop - 10) == ' max attack' then
--         -- This is an attack wind up animation, scale its speed by attack
--         local fatigue = Actor.stats.dynamic.fatigue(self)
--         local factor = 1 - fatigue.current / fatigue.base
--         speed = 1 - factor * 0.8
--         options.speed = speed
--     end
-- end)
--

---
-- Animation parameters, forwarded to @{openmw.animation#playBlendedAnimation}
-- All fields are optional and have defaults as documented for @{openmw.animation#playBlendedAnimation}
-- @type AnimationParams
-- @field #boolean autoDisable (Optional)
-- @field #number blendMask (Optional)
-- @field #boolean forceLoop (Optional)
-- @field #number loops (Optional)
-- @field #any priority (Optional)
-- @field #number speed (Optional)
-- @field #string startKey (Optional)
-- @field #number startPoint (Optional)
-- @field #string stopKey (Optional)


local anim = require('openmw.animation')
local self = require('openmw.self')

local playBlendedHandlers = {}
local function onPlayBlendedAnimation(groupName, options)    
    for i = #playBlendedHandlers, 1, -1 do
        if playBlendedHandlers[i](groupName, options) == false then
            return
        end
    end
end

local function playBlendedAnimation(groupName, options)
    onPlayBlendedAnimation(groupName, options)
    if options.skip then
        return
    end
    anim.playBlended(self, groupName, options)
end

local textKeyHandlers = {}
local function onAnimationTextKey(groupName, key)
    local handlers = textKeyHandlers[groupName]
    if handlers then
        for i = #handlers, 1, -1 do
            if handlers[i](groupName, key) == false then
                return
            end
        end
    end
    handlers = textKeyHandlers['']
    if handlers then
        for i = #handlers, 1, -1 do
            if handlers[i](groupName, key) == false then
                return
            end
        end
    end
end

local function initialize()
    self:_enableLuaAnimations(true)
end

-- We get a call to onInactive immediately before onActive when
-- loading, so we have to guard this otherwise we end up wiping out the
-- save data before having a chance to use it
local hasBeenActive = false

local function onActive()
    if not hasBeenActive then
        -- The script is loaded before the actor's CharacterController object is initialized, therefore
        -- we have to delay this initialization step or the call to _enableLuaAnimations won't have any effect.
        initialize()
        hasBeenActive = true
    end
end
return {
    engineHandlers = { 
        _onPlayAnimation = playBlendedAnimation,
        _onAnimationTextKey = onAnimationTextKey,
        onActive = onActive,
    },
    
    interfaceName = 'AnimationController',
    -- @context local
    
    interface = {
        --- Interface version
        -- @field [parent=#AnimationController] #number version
        version = 0,
        
        --- AnimationController Package
        -- @type Package
        
        --- Make this actor play an animation. Makes a call to @{openmw.animation#playBlended}, after invoking handlers added through addPlayBlendedAnimationHandler
        -- @function [parent=#AnimationController] playBlendedAnimation
        -- @param #string groupName The animation group to be played
        -- @param #AnimationParams options The table of play options that will be passed to @{openmw.animation#playBlended}
        playBlendedAnimation = playBlendedAnimation,

        --- Add new playBlendedAnimation handler for this actor
        -- If `handler(groupName, options)` returns false, other handlers for
        -- the call will be skipped.
        -- @function [parent=#AnimationController] addPlayBlendedAnimationHandler
        -- @param #function handler The handler.
        addPlayBlendedAnimationHandler = function(handler)
            playBlendedHandlers[#playBlendedHandlers + 1] = handler
        end,

        --- Add new text key handler for this actor
        -- While playing, some animations emit text key events. Register a handle to listen for all
        -- text key events associated with this actor's animations.
        -- If `handler(groupName, key)` returns false, other handlers for
        -- the call will be skipped.
        -- @function [parent=#AnimationController] addTextKeyHandler
        -- @param #string groupName Name of the animation group to listen to keys for. If the empty string or nil, all keys will be received
        -- @param #function handler The handler.
        addTextKeyHandler = function(groupName, handler)
            if not groupName then
                groupName = ""
            end
            local handlers = textKeyHandlers[groupName]
            if handlers == nil then
                handlers = {}
                textKeyHandlers[groupName] = handlers
            end
            handlers[#handlers + 1] = handler
        end,

        defaultWeaponPriority = {
            [anim.BONE_GROUP.RightArm] = anim.PRIORITY.Weapon,
            [anim.BONE_GROUP.LeftArm] = anim.PRIORITY.Weapon,
            [anim.BONE_GROUP.Torso] = anim.PRIORITY.Weapon,
            [anim.BONE_GROUP.LowerBody] = anim.PRIORITY.WeaponLowerBody
        },
    },

    eventHandlers = {
        AddVfx = function(data)
            anim.addVfx(self, data.model, data.options)
        end,
    }
}
