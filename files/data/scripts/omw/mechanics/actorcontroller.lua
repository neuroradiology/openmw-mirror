local self = require('openmw.self')
local async = require('openmw.async')
local util = require('openmw.util')
local core = require('openmw.core')
local nearby = require('openmw.nearby')
local animation = require('openmw.animation')
local types = require('openmw.types')
local Actor = types.Actor
local Player = types.Player
local Item = require('openmw.types').Item
local Potion = require('openmw.types').Potion
local Ingredient = require('openmw.types').Ingredient
local I = require('openmw.interfaces')
local common = require('scripts.omw.mechanics.common')

local isPlayer = Player.objectIsInstance(self)
local ui = nil
if isPlayer then
    ui = require('openmw.ui')
end

local iMaxActivateDist = core.getGMST('iMaxActivateDist')
local fCombatDistance = core.getGMST('fCombatDistance')

local saveData = {}

local function getBaseActivationDistance()
    return iMaxActivateDist
end

local function getEffectiveActivationDistance()
    local activationDistance = I.ActorController.getBaseActivationDistance()
    local telekinesis = Actor.activeEffects(self):getEffect(core.magic.EFFECT_TYPE.Telekinesis)
    if telekinesis then
        activationDistance = activationDistance + common.feetToGameUnits(telekinesis.magnitude)
    end
    
    return activationDistance
end

local function getMeleeTarget()
    -- TODO: Reimplement in lua?
    return nearby.getHitContact(self, fCombatDistance)
end

local function getTouchTarget()
    local origin = nil
    if animation.hasBone(self, "Head") then
        origin = animation.getBoneTransform(self, "Head")
    elseif animation.hasBone(self, "Bip01 Head") then
        origin = animation.getBoneTransform(self, "Bip01 Head")
    else
        origin = self.object.position
    end
    local maxActivationDistance = core.getGMST('iMaxActivateDist')

    local target = nil
    local hitPosition = nil
    local distance = nil

    if isPlayer then
        -- Player should try faced object first
        target, hitPosition = I.ActorController.getFacedObject()
        distance = I.ActorController.getDistanceToFacedObject()
    end

    if not target or distance > maxActivationDistance then
        -- Try regular melee target
        target, hitPosition = I.ActorController.getMeleeTarget()
        distance = (hitPosition - origin):length()
        -- Melee target should not be used to target non-actors
        -- as it cannot deal with detailed shapes.
        if target and not Actor.objectIsInstance(target) then
            target = nil
        end
    end

    if target and distance <= maxActivationDistance then
        -- -- Note: This comment is copied from the original engine code
        -- Touch explosion placement doesn't depend on where the target was "touched".
        -- In Morrowind, it's at 0.7 of the actor's AABB (collision bounding box) height for actors
        -- or at 0.7 of the player's height for non-actors if the player is the caster
        -- This is probably meant to prevent the explosion from being too far above on large objects
        -- but it often puts the explosions way above small objects, so we'll deviate here
        -- and use the object's bounds when reasonable (it's $CURRENT_YEAR, we can afford that)
        -- Note collision object origin is intentionally not used
        local targetHeight = target:getCollisionBoundingBox().halfSize.z * 2
        if isPlayer and not Actor.objectIsInstance(target) then
            targetHeight = math.min(targetHeight, self:getCollisionBoundingBox().halfSize.z * 2)
        end
        return target, util.vector3(target.position.x, target.position.y, target.position.z + targetHeight * 0.7)
    end
    -- TODO: The engine tries a render ray here. Should probably recreate this, but it's async and i'm not
    -- sure what the use case is.
    return nil, nil
end

local function isKnockOut()
    return self.mechanics.characterState == self.mechanics.CHARACTER_STATE.KnockOut
end

local function isKnockDown()
    return self.mechanics.characterState == self.mechanics.CHARACTER_STATE.KnockDown
end

local function isKnockBack()
    return self.mechanics.characterState == self.mechanics.CHARACTER_STATE.KnockBack
end

local function isDead()
    return self.mechanics.characterState == self.mechanics.CHARACTER_STATE.Dead
end

local function isDying()
    return self.mechanics.characterState == self.mechanics.CHARACTER_STATE.Dying
end

local function isDeadOrDying()
    return isDead() or isDying()
end

local function isIncapacitated()
    return isKnockOut() or isKnockDown() or isDeadOrDying()
end

local function isReady()
    return self.mechanics.upperBodyState == self.mechanics.UPPER_BODY_STATE.WeaponEquipped and not (isKnockBack() or isIncapacitated())
end

local function chooseAttackAnimation(stance)
    if stance == Actor.STANCE.Spell then
        return 'spellcast'
    elseif stance == Actor.STANCE.Weapon then
        -- TODO: Dehardcode weapons
        --return common.getWeaponGroup(Actor.getEquipment(self, Actor.EQUIPMENT_SLOT.CarriedRight))
    end
    return ""
end

local function onSave()
    local saveData = {}
    if action and action.save then saveData.action = action:save() end
    return saveData
end

local function onLoad(data, initData)
    if data then
        if data.action and data.action.classname then
            action = I.Classes[data.action.classname].load(data.action)
        end
    end
end

local function onUpdate(dt)
end

-- Player should update on onFrame() to react to player inputs on the same frame
local engineHandlers = {
    onSave = onSave,
    onLoad = onLoad,
}
if isPlayer then
    engineHandlers.onFrame = onUpdate
else
    engineHandlers.onUpdate = onUpdate
end

return {
    engineHandlers = engineHandlers,

    --- Basic actor mechanics interface
    -- @module ActorController
    -- @usage require('openmw.interfaces').ActorController
    interfaceName = 'ActorController',
    interface = {
        --- Interface version
        -- @field [parent=#ActorController] #number version
        version = 0,
        
        --- ActorController Package
        -- @type Package

        --- Determines an appropriate attack animation based on the current stance of the actor
        -- @function [parent=#ActorController] chooseAttackAnimation
        -- @return #string Animation groupName
        chooseAttackAnimation = chooseAttackAnimation,

        --- Get the base activation distance of this actor, unaffected by any active magic effects.
        -- @function [parent=#ActorController] getBaseActivationDistance
        -- @return #number
        getBaseActivationDistance = getBaseActivationDistance,
        
        --- Get the effective activation distance of this actor, accounting for any active magic effects.
        -- @function [parent=#ActorController] getEffectiveActivationDistance
        -- @return #number
        getEffectiveActivationDistance = getEffectiveActivationDistance,
        
        --- Get the current melee target of this actor
        -- @function [parent=#ActorController] getMeleeTarget
        -- @return openmw.types#Actor or nil
        getMeleeTarget = getMeleeTarget,

        --- Get the current touch target of this actor
        -- @function [parent=#ActorController] getTouchTarget
        -- @return openmw.types#Actor or nil
        getTouchTarget = getTouchTarget,

        --- Get whether the character is ready to perform an attack or cast a spell
        -- This checks whether the upper body state is in the proper "weaponequipped" state, and no negative
        -- character state is set that prevents readiness.
        -- @function [parent=#ActorController] isReady
        -- @return #boolean
        isReady = isReady,
        
        --- Get whether the character is currently knocked out
        -- Caused by negative fatigue.
        -- @function [parent=#ActorController] isKnockOut
        -- @return #boolean
        isKnockOut = isKnockOut, 
        
        --- Get whether the character is currently knocked down
        -- Caused by failing an agility check when taking massive damage in combat
        -- @function [parent=#ActorController] isKnockDown
        -- @return #boolean
        isKnockDown = isKnockDown, 
        
        --- Get whether the character is currently knocked back (recoiling)
        -- Caused by being hit in combat
        -- @function [parent=#ActorController] isKnockBack
        -- @return #boolean
        isKnockBack = isKnockBack, 
        
        --- Get whether the character is dead
        -- True when the character is finished dying (death animation is complete)
        -- @function [parent=#ActorController] isDead
        -- @return #boolean
        isDead = isDead, 
        
        --- Get whether the character is currently dying
        -- True when the character has died but is not done playing the death animation
        -- @function [parent=#ActorController] isDying
        -- @return #boolean
        isDying = isDying, 
        
        --- Default implementation is equal to isDying() | isDead()
        -- @function [parent=#ActorController] isDeadOrDying
        -- @return #boolean
        isDeadOrDying = isDeadOrDying, 
        
        --- Get whether the character is currently incapacitated
        -- The default implementation is equal to isDeadOrDying() | isKnockDown() | isKnockOut()
        -- @function [parent=#ActorController] isIncapacitated
        -- @return #boolean
        isIncapacitated = isIncapacitated,
    },

    eventHandlers = {
        ModifyStat = function(data)
            local stat = Actor.stats.dynamic[data.stat](self)
            stat.current = stat.current + data.amount
        end,
        PlaySound3d = function(data)
            if data.sound then
                core.sound.playSound3d(data.sound, self, data.options)
            else
                core.sound.playSoundFile3d(data.file, self, data.options)
            end
        end,
        BreakInvisibility = function(data)
            I.SpellCasting.breakInvisibility()
        end,
        Unequip = function(data)
            local equipment = Actor.getEquipment(self)
            if data.item then
                for slot, item in pairs(equipment) do
                    if item == data.item then
                        equipment[slot] = nil
                    end
                end
            elseif data.slot then
                equipment[slot] = nil
            end
            Actor.setEquipment(self, equipment)
        end,
    },
}
