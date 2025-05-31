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

---
-- Animation state, used in save/load to save/restore state
-- @type AnimationState
-- @field #number loopcount Remaining loops
-- @field #number completion Current progress in the animation cycle (from 0 to 1)

---
-- Animation class that encapsulates some animation logic, such as key management, playback management, and state save/load.
-- Can only be used in a local context.
-- @type Animation
-- @field #string groupName (Always) The animation group
-- @field #AnimationParams params (Optional) The animation parameters. Set if parameters were supplied only.
-- @field #AnimationState state (When playing) If set, the animation is currently active and this field contains the animation state
-- @field #table DefaultWeaponPriority (Always, from metatable). This is the default set of priorities used by combat attack animations

--- Create a new Animation object from groupName and (optional) parameters.
-- @function [parent=#Animation] create
-- @param self
-- @param openmw.types#Actor actor (Required) Animation actor. This is the actor that will be playing the animation.
-- @param #string groupName (Required) Animation groupName.
-- @param #AnimationParams params (Optional) Animation parameters.
-- @return #Animation A new Animation object. Nil if invalid groupName or startKey/stopKey

---
-- @function [parent=#Animation] getStartKey
-- @param self
-- @return #string The start key of this animation. Defaults to "start" if not included in params.

---
-- @function [parent=#Animation] getStopKey
-- @param self
-- @return #string The stop key of this animation. Defaults to "stop" if not included in params.

---
-- @function [parent=#Animation] getStopTime
-- @param self
-- @return #number The absolute time of the stop key

---
-- @function [parent=#Animation] getStartTime
-- @param self
-- @return #number The absolute time of the start key

--- Check if this animation has the given key and the key is within (start, stop)
-- @function [parent=#Animation] hasKey
-- @param self
-- @param #string key
-- @return #boolean

--- Get the absolute time of the given key if this animation has the given key and the key is within (start, stop)
-- @function [parent=#Animation] getTextKeyTime
-- @param self
-- @param #string key
-- @return #number Time, or nil if the animation does not contain the key

--- Get the relative time of the given key if this animation has the given key and the key is within (start, stop)
-- @function [parent=#Animation] getTextKeyTime
-- @param self
-- @param #string key
-- @return #number A number in the range (0, 1) representing the relative time between start and stop of this key.

--- Get the current absolute time of animation playback, or nil if the animation is not playing
-- @function [parent=#Animation] getCurrentTime
-- @param self
-- @return #number Time, or nil if the animation isn't playing

--- Get the current completion of the animation playback.
-- @function [parent=#Animation] getCompletion
-- @param self
-- @return #number a value between 0 and 1, or nil if the animation is not playing.

--- Whether the animation is currently active and progressing. Note that this function will return false
-- once the end of the animation has been reached, even if autoDisable ~= true. You can check if an animation
-- is in such a finished stage by checking getDone().
-- @function [parent=#Animation] isPlaying
-- @param self
-- @return #boolean true if the animation is playing, false otherwise.

--- Cancel the animation and remove all active state.
-- @function [parent=#Animation] cancel
-- @param self

--- Get the remaining number of loops of this animation if it is playing, 0 otherwise.
-- @function [parent=#Animation] getLoopCount
-- @param self
-- @return #number The number of remaining loops

--- Sets a callback for the given text key. The callback takes no parameters.
-- @function [parent=#Animation] setCallback
-- @param self
-- @param #string key The key, must exist within the animation sequence for the call to succeed.
-- @param #function callback The callback.
-- @return true if the callback was successfully added, false otherwise.
-- @usage
-- -- Example usage taken from the spellcast class
-- if self.animation then
--      self.spell:playCastingEffects(self.caster)
--      self.spell:playMagicEffects(self.caster, 'cast')
--      local hasCallback = self.animation:setCallback(self.animation.params.releasekey, function()
--          self:release()
--      end)
--      self.animation:play()
--      if hasCallback then
--          return
--      end
--  end

--- Removes a callback associated with the given key
-- @function [parent=#Animation] unsetCallback
-- @param self
-- @param #string key

--- Plays this animation.
-- @function [parent=#Animation] play
-- @param self

--- Update call. Should be called each frame while playing.
-- @function [parent=#Animation] update
-- @param self

--- Returns a serializable table for use onSave. Note this table discards all callbacks since callbacks are not serializable.
-- @function [parent=#Animation] save
-- @param self
-- @return #table

--- Load a serialized Animation object. Note that this does not resume the animation if it was saved while playing.
-- If the animation was playing, the loaded animation will have a .state member. Add back any callbacks and call resume() to restart the animation where it was saved.
-- @function [parent=#Animation] load
-- @param self
-- @param #table data
-- @return #Animation

--- Resumes playback of the animation if it was playing when the game was saved.
-- Must be called once the actor has become active and not sooner, and is
-- @function [parent=#Animation] resume
-- @param self
-- @return #boolean true if an animation was resumed, false otherwise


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

local initialized = false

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
        -- @param #table options The table of play options that will be passed to @{openmw.animation#playBlended}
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

        AnimationObject = require('scripts.omw.mechanics.animationobject'),
    },

    eventHandlers = {
        AddVfx = function(data)
            anim.addVfx(self, data.model, data.options)
        end,
    }
}
