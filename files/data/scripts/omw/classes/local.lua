return {
    interfaceName = 'Classes',
    interface = {
        version = 0,
        Animation = require('scripts.omw.classes.animation'),
        Spell = require('scripts.omw.classes.spell'),
        Spellcast = require('scripts.omw.classes.spellcast'),
    }
}

--- Classes interface. Used for accessing and overriding @{#Class} objects.
-- Contains the following classes by default:
--
--  * @{#Animation}
--  * @{#Spell}
--  * @{#Spellcast}
--
-- Classes may be added or overriden through overriding the Classes interface.
--
-- @module Classes
-- @usage
-- local I = require('openmw.interfaces')
-- local Spell = I.Classes.Spell
--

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
-- Class that encapsulates spell logic, such as calculating casting costs and chance, translating between spell effect indexes and
-- effect parameters, applying spell effects to objects, exploding AOE spells, and playing magic VFX.
-- Can be used in both local and global context.
-- @type Spell
-- @field #string id (Always) The ID of the Spell record, Potion record, Ingredient record, or Enchanted Item that the spell represents.
-- @field openmw.core#GameObject item (Optional) The enchanted item, potion, or ingredient.
-- @field #list<#number> effects (Optional) List of effect indexes if only a subset of effects used by this spell are to be considered. For example, a spell created from an Ingredient will by default contain effects = {0} because only the first effect is considered by default, while all other types will contain effects = nil.
-- @field #string school (Optional) If present, determines the school of this spell. In some cases this will be nil because potions and ingredients have no school, and spells with multiple effects determine the school dynamically based on actor skills.
-- @field #boolean stackable (Optional) If set and true, the spell may stack.
-- @field #number costCharge (Optional) base number of charge points that will be consumed from item when casting this spell, before adjusting for enchantment skill.
-- @field #number costItem (Optional) number of items that will be consumed when casting this spell.
-- @field #number costMagicka (Optional) number of magicka points that will be consumed when casting this spell
-- @field #number costHealth (Optional) number of health points that will be consumed when casting this spell (by default is always nil).
-- @field #string spellType (Always) which type of spell this instance represents. Will be one of 'ESM3_Spell', 'ESM3_Enchant', 'ESM3_Potion', or 'ESM3_Ingredient'.
-- @field #number chance (Optional) if not nil, the spell must roll 1d100 against this chance.

--- Allocates and initializes a Spell object
-- @function [parent=#Spell] create
-- @param self
-- @param #any itemOrId Must be a @{openmw.core#GameObject} (see @{#Spell.item}) or #string id (see @{#Spell.id})

--- Returns the magic record associated with this spell. This will be one of @{openmw.core#Spell}, @{openmw.core#Enchantment}, @{openmw.types#PotionRecord}, or @{openmw.types#IngredientRecord}
-- @function [parent=#Spell] getMagicRecord
-- @param self
-- @return #any A record, or nil if the spell is not valid.

--- Returns the @{openmw.core#MagicEffectWithParams} records associated with this spell. This may be a subset if filtered by index, either through the .effects field or parameter.
-- @function [parent=#Spell] getEffects
-- @param self
-- @param #list<#number> effectsFilter If not nil, only the effects associated with these indexes will be returned.
-- @return #list<openmw.core#MagicEffectWithParams>

--- Returns the @{openmw.core#MagicEffectWithParams} records associated with this spell, filtered by range. Can also filter by indexes (see #getEffects)
-- @function [parent=#Spell] getEffectsByRange
-- @param self
-- @param #string range Must be one of @{openmw.core#SpellRange}
-- @param #list<#number> effectsFilter If not nil, only the effects associated with these indexes will be returned.
-- @return #list<openmw.core#MagicEffectWithParams>

--- Check if a spell is a power
-- @function [parent=#Spell] isPower()
-- @param self
-- @return true if the spell is a power

--- Get the spell school
-- @function [parent=#Spell] getSchool()
-- @param self
-- @param openmw.types#Actor actor The actor the school will be calculated for. Must not be nil.
-- @return #string The school

--- Returns a serializable table for use onSave.
-- @function [parent=#Spell] save
-- @param self
-- @return #table

--- Load a serialized Spell object.
-- @function [parent=#Spell] load
-- @param self
-- @param #table data
-- @return #Spell

--- Play spellcasting VFX. This adds the vfx seen on the hands when casting a spell
-- @function [parent=#Spell] playCastingEffects()
-- @param self
-- @param openmw.types#Actor actor The actor to play the effects on

--- Returns the cost in charge of this spell when cast by the given actor.
-- By default equal to #Spell.costCharge adjusted by enchant skill, but could be changed by mods overriding this function
-- @function [parent=#Spell] getCostCharge
-- @param self
-- @param openmw.types#Actor actor The actor to calculate cost for
-- @return #number or nil

--- Returns the cost in magicka of this spell when cast by the given actor
-- By default equal to #Spell.costMagicka, but could be changed by mods overriding this function
-- @function [parent=#Spell] getCostMagicka
-- @param self
-- @param openmw.types#Actor actor The actor to calculate cost for
-- @return #number or nil

--- Returns the cost in fatigue of this spell when cast by the given actor
-- By default dependent on the fFatigueSpellBase and fFatigueSpellMult GMST values, both of which default to 0.
-- But could be changed by mods overriding this function.
-- @function [parent=#Spell] getCostFatigue
-- @param self
-- @param openmw.types#Actor actor The actor to calculate cost for
-- @return #number or nil

--- Returns the cost in health of this spell when cast by the given actor
-- By default equal to #Spell.costHealth (default nil), but could be changed by mods overriding this function.
-- @function [parent=#Spell] getCostHealth
-- @param self
-- @param openmw.types#Actor actor The actor to calculate cost for
-- @return #number or nil

--- Returns the cost in items of this spell when cast by the given actor
-- By default equal 1 or nil. But could be changed by mods overriding this function.
-- @function [parent=#Spell] getCostItem
-- @param self
-- @param openmw.types#Actor actor The actor to calculate cost for
-- @return #number or nil

--- Returns the ID of the sound used for spell failure
-- @function [parent=#Spell] getFailureSound
-- @param self
-- @param openmw.types#Actor actor The casting actor. Needed since failure sound normally depends on school which may depend on the actor.
-- @return #number or nil

--- Gets the casting chance of this spell. By default equal to the calculated success chance for ESM3_Spell (nil otherwise), but can be
-- overridden by setting #Spell.chance or overriding this function.
-- @function [parent=#Spell] getChance
-- @param self
-- @param openmw.types#Actor actor The actor to calculate chance for
-- @return #number or nil, the cast chance in % (A number 0-100).

--- Gets the currently available charge of this item.
-- This call is preferrable to Item.getEnchantmentCharge as it accounts for items that have not been initialized.
-- @function [parent=#Spell] getItemCharge
-- @param self
-- @return #number or nil, the currently available charge of the associated enchanted item. Nil if not an enchanted item.

--- Allocates and initializes a @{openmw.world#ProjectileParams} from this spell, if it has any ranged effects.
-- @function [parent=#Spell] getProjectileParams
-- @param self
-- @return openmw.world#ProjectileParams If the spell had any ranged (range=Target) effects, nil otherwise

---
-- Class that encapsulates spellcasting logic, such as applying casting , playing animation, checking and applying power limitations, creating and
-- spawning projectiles, and selecting targets.
-- Can only be used in a local context
-- @type Spellcast
-- @field #Spell spell (Always) The spell being cast
-- @field #boolean breakInvisibility (Default = true) If true, casting this spell will break invisibility. True by default. Set to false or nil to disable invisibility breaking.
-- @field #boolean failed (Varying) If true, the spellcast has failed.
-- @field #string busyState (Always) String identifier of the busy state. This is the state the actor will be set to while the spellcast is playing.
-- @field #boolean playMagicEffects (Default = true) If true, play VFX while casting spell.
-- @field openmw.types#Actor caster (Optional)
-- @field openmw.world#ProjectileParams projectile (Default = varying) If not nil, this projectile will be launched on casting the spell.
-- @field #Animation animation (Default = nil) The animation that will play when casting the spell. If the animation object as a .releasekey variable, spellcast will wait for that key to release the spell.

--- Allocates and initializes a Spellcast object, ready to cast the given spell
-- @function [parent=#Spellcast] create
-- @param self
-- @param openmw.types#Actor actor The casting actor.
-- @param #any spellItemOrId Must be a @{#Spell} or a valid parameter to @{#Spell.create}
-- @return #Spellcast

--- (Local only) Enables animations for this spellcast.
-- @function [parent=#Spellcast] enableAnimation
-- @param self
-- @param #Animation anim Must be a @{#Animation} or nil. If nil, the default spellcast animation is selected based on vanilla rules.

--- (Local only) Disables animations for this spellcast.
-- @function [parent=#Spellcast] disableAnimation
-- @param self

--- (Local only) Checks if the spell is a power, and if so checks if the power has been used and then marks it as used if it had not.
-- May emit the following events:
--
--  * 'SpellcastFailed' - (Local on self) If the power was already used.
--
-- @function [parent=#Spellcast] applyPower
-- @param self
-- @return #boolean false if the spell is a power and the power has already been used, true otherwise.

--- (Local only) Rolls for success if .chance ~= nil
-- May emit the following events:
--
--  * 'SpellcastFailed' - (Local on self) If .chance ~= nil and roll(0, 100) > .chance
--
-- @function [parent=#Spellcast] rollChance
-- @param self
-- @return #boolean false if chance ~= nil and the roll failed

--- (Local only) Checks if actor is able to cover casting costs, and tries to consume said costs with Consume* events.
-- The following events will be emitted by this function if the associated costs are present
--
--  * 'ConsumeMagicka' - (Local on self) If costMagicka > 0, and costMagicka < magicka.current
--  * 'ConsumeHealth' - (Local on self) If costHealth > 0, and costHealth < health.current
--  * 'ConsumeFatigue' - (Local on self) If costMagicka > 0, costMagicka < magicka.current, and fFatigueSpellBase/fFatigueSpellMult > 0 (they are both 0 by default)
--  * 'ConsumeItem' - (Local on self) If casting an item and costItem > 0 (potions and ingredients)
--  * 'ConsumeItemCharge' - (Global) If costCharge > 0 and costCharge < item charge
--  * 'SpellcastFailed' - (Local on self) If actor has insufficient magicka, item charge, or consumable items
--
-- @function [parent=#Spellcast] applyCosts
-- @param self
-- @return #boolean true if the cost checks passed and the spell can be cast, false otherwise.

--- (Local only) Cancels the ongoing spellcast
-- @function [parent=#Spellcast] cancel
-- @param self

--- (Local only) Completes the ongoing spellcast by releasing the spell if it had not been released, and then calling @{#Spellcast.cancel}
-- @function [parent=#Spellcast] complete
-- @param self

--- (Local only) Performs all starting checks and costs, setting @{#Spellcast.failed} to true if any checks failed.
-- @function [parent=#Spellcast] start
-- @param self

--- (Local only) Calls start() and then either releases the spell or plays an animation, depending on the value of @{#Spellcast.animation}. If the animation object has a .releasekey variable, spellcast will wait for that key to release the spell, otherwise the spell will be released instantly.
-- @function [parent=#Spellcast] play
-- @param self

--- (Local only) Makes a check against chance and then finally releases the spell. If @{#Spellcast.failed} ~= true: will try to find a touch target, then apply self and touch effects separately, and finally launch a magic projectile if the spell has any ranged effects.
-- Always emits the following events:
--
--  * 'SpellcastComplete' - (Local on self) Contains the extra parameter failed = @{#Spellcast.failed}, to indicate to the handler whether the spellcast completed successfully or not.
--
-- @function [parent=#Spellcast] release
-- @param self

--- (Local only) Update called each frame while the spellcast is playing.
-- @function [parent=#Spellcast] update
-- @param self
