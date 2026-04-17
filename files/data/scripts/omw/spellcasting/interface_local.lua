--- Basic spell casting interface
-- @module SpellCasting
-- @usage require('openmw.interfaces').SpellCasting
local util = require('openmw.util')

return {
    interfaceName = 'SpellCasting',
    interface = {
        --- Interface version
        -- @field [parent=#SpellCasting] #number version
        version = 0,

        --- Spellcast options. Extends ${openmw.types#ActorActiveSpells}
        -- @type SpellCast
        -- @field #string id String id of the spell to cast
        -- @field openmw.core#GameObject item Enchanted item, potion, or ingredient. 1 item will be consumed from the stack for potions/ingredients, charge cost will be consumed from the enchanted item.
        -- @field openmw.core#GameObject target Target (Actor or Lockable)
        -- @field openmw.core#GameObject caster Caster, Will be charged the casting costs and held criminally liable for the consequences of the spellcast
        -- @field openmw.world#ProjectileParams projectile Describes the projectile associated with this spellcast, if any (optional)
        -- @field #boolean failed If true, the spell has failed to cast and will have no effect
        -- @field #boolean noSkill If true, no skill progression will be awarded
        -- @field #boolean godMode If set and true, ignore all casting conditions and costs and always succeed.
        -- @field #boolean breakInvisibility If set and true, breaks invisibility when cast
        -- @field #table animation If set, the animation sequence will play when casting the spell. Contains at least two values, groupname and options, passed as-is to I.AnimationController.playBlendedAnimation.
        --
        --   * `groupname` - Animation groupname, pass as-is to I.AnimationController.playBlendedAnimation.
        --   * `options` - Animation options, pass as-is to I.AnimationController.playBlendedAnimation.
        --
        -- And may contain the following optional parameters:
        --
        --   * `releaseKey` - If present then the spell will be released when this textkey is seen in the animation. If not included, the spell will be release immediately (but the animation will still play). If a release key is set, but is never seen, then the spell is released when the animation ends.
        -- @field #string name If set, overrides the name displayed in the HUD list of active effects
        -- @field #boolean ignoreResistances If set and true, target's resistances will be ignored
        -- @field #boolean ignoreSpellAbsorption If set and true, target's spell absorption will be ignored
        -- @field #boolean ignoreReflect If set and true, target's reflect will be ignored
        -- @field #boolean stackable If set, overrides default stacking behavior. A spell is considered for stacking if it has identical spell ID, caster, and item instance.
        -- @field #boolean released Indicates if this spellcast has already been released or not. Is set when calling releaseSpell(spellcast). Is used by completeSpellcast(spellcast) to determine whether the spell should be relased at that point.
        -- @field #list<openmw.core#gameObject> ignore List of actors that will be ignored by aoe effects

        --- Add new spell cast handler for this actor. Called immediately before the actors casts a spell
        -- and allows modifying any detail of the spellcast. Handlers take a single parameter of type I.Classes.Spellcast
        -- @function [parent=#SpellCasting] addOnSpellCastHandler
        -- @param #function handler The handler.
        addOnSpellCastHandler = function(handler) end,

        --- Breaks invisibility. If used in local scope, always breaks invisibility on self. If used in global scope, an actor must be supplied.
        -- @function [parent=#SpellCasting] breakInvisibility
        -- @param openmw.core#GameObject actor The actor to break invisibility (ignored in local scope)
        breakInvisibility = function() end,

        --- Causes the attached actor to cast a spell.
        -- @function [parent=#SpellCasting] castSpell
        -- @param #SpellCast options A table of options to initialize the spellcast object. Cannot be empty, MUST contain either id or item
        castSpell = function() end,

        --- Convenience function to cast the currently selected spell or enchanted item
        -- @function [parent=#SpellCasting] castSelected
        castSelected = function() end,

        --- Cancels any active spellcasting (no refunds)
        -- @function [parent=#SpellCasting] cancelSpellcast
        cancelSpellcast = function() end,

        --- Check if a power is available for casting
        -- @function [parent=#SpellCasting] canUsePower
        -- @param #string Spell ID.
        canUsePower = function(id) return true end,

        --- Change the interval at which powers are usable. If set to nil, disables power limits.
        -- @function [parent=#SpellCasting] setUsePowerInterval
        -- @param #number In-game Seconds between each power use.
        setUsePowerInterval = function(interval) end,

        --- Resets a specific power's used status, or all powers' if nil.
        -- @function [parent=#SpellCasting] resetPowerUsed
        -- @param #string Spell ID
        resetPowerUsed = function(id) end,

        --- Marks a power as used
        -- @function [parent=#SpellCasting] usePower
        -- @param #string Spell ID
        usePower = function(id) end,

        --- When set to true, spell casting controls will not be processed and are free to be handled by another script.
        -- If you want to override the controls themselves, consider using the [Controls](interface_controls.html) interface instead.
        -- @function [parent=#SpellCasting] overrideSpellcasting
        -- @param #boolean value
        overrideSpellcasting = function(v) end,

        --- Gets the enchantment charge casting cost of the given enchanted item.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostCharge
        -- @param #any Item ID, enchantment ID, or enchanted item object.
        -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
        -- @return #number The cost
        getCostCharge = function(itemOrId, actor) return nil end,

        --- Gets the magicka casting cost of the given spell.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostMagicka
        -- @param #string Spell ID
        -- @return #number The cost
        getCostMagicka = function(id, actor) return nil end,

        --- Gets the fatigue casting cost of the given spell.
        -- Normally this is always 0, but can be affected by GMST values.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostFatigue
        -- @param #string Spell ID
        -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
        -- @return #number The cost
        getCostFatigue = function(id, actor) return nil end,

        --- Gets the item cost of the given spell.
        -- The default implementation always returns 1 for potions/ingredients, and nil for other spells.
        -- This interface function is provided for modding convenience.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostItem
        -- @param #string Spell ID
        -- @return #number The cost
        getCostItem = function(id) return nil end,

        --- Gets the health cost of the given spell.
        -- The default implementation always returns nil.
        -- This interface function is provided for modding convenience.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostHealth
        -- @param #string Spell ID
        -- @return #number The cost
        getCostHealth = function(id) return nil end,

        --- Gets the current charge of the given item.
        -- @function [parent=#SpellCasting] getItemCharge
        -- @param #gameObject
        -- @return #number The amount of charge left in the item
        getItemCharge = function(item) return 0 end,

        --- Gets the success chance of casting the given spell
        -- @function [parent=#SpellCasting] getChance
        -- @param #string id The string id of the spell.
        -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
        -- @return #number The % chance of success, or nil if chance does not apply (e.g. powers, potions, etc.)
        getChance = function(id, actor) return nil end,

        --- Gets the current school of the given spell
        -- @function [parent=#SpellCasting] getSchool
        -- @param #string id The string id of the spell or other magic record
        -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
        -- @return #string The school of the spell. May vary based on caster skill for spells that consist of effects from multiple schools.
        getSchool = function(id, actor) return 'Alteration' end,

        --- Apply all starting costs and conditions for casting a spell.
        -- This include magicka and charge costs, breaking invisibility, and consuming the daily power usage if the spell is a power.
        -- This also marks the actor as busy by setting self.mechanics.upperBodyState to self.mechanics.UPPER_BODY_STATE.Lua
        -- This function is used internally when castSpell() is used and is offered as convenience for modders who are implementing a custom casting sequence.
        -- @function [parent=#SpellCasting] startSpell
        -- @param #SpellCast cast A table of spellcasting options
        -- @return #boolean true if all checks passed and the spell can be cast, false otherwise.
        startSpell = function(spellcast) end,

        --- Releases the spell, inflicting it upon applicable self and touch targets, and launching the projectile if applicable.
        -- This also awards the player character skill progress if applicable.
        -- This function is used internally when castSpell() is used and is offered as convenience for modders who are implementing a custom casting sequence.
        -- @function [parent=#SpellCasting] releaseSpell
        -- @param #SpellCast cast A table of spellcasting options
        releaseSpell = function(spellcast) end,

        --- Completes spellcasting by canceling all ongoing animations from thsi spell and clearing the busy state by setting
        -- self.mechanics.upperBodyState back to self.mechanics.UPPER_BODY_STATE.WeaponReady
        -- This function is used internally when castSpell() is used and is offered as convenience for modders who are implementing a custom casting sequence.
        -- @function [parent=#SpellCasting] completeSpell
        -- @param #SpellCast cast A table of spellcasting options
        completeSpell = function(spellcast) end,

        --- Inflicts magic effects of a spell on the target character, filtered by range.
        -- This function is used internally when castSpell() or releaseSpell() is used and is offered as convenience for modders who are implementing a custom casting sequence.
        -- @function [parent=#SpellCasting] inflict
        -- @param #SpellCast cast A table of spellcasting options
        -- @param #gameObject target The Actor or Lockable to inflict the spell on.
        -- @param openmw.core#SpellRange range The range used to filter effects. If nil, all effects are applied regardless of range.
        inflict = function(spellcast, target, range) end,

        --- @{#SpellCastFormulas}
        -- @field [parent=#SpellCasting] #SpellCastFormulas formulas
        formulas = {
            --- Spellcast formulas.
            -- These functions are used in computing spell costs, success changes, and similar.
            -- These functions should not be used to get the final numbers, and are presented as
            -- utilities for ease of modifying formulas by overriding these.
            -- @type SpellCastFormulas

            --- Calculates the base cast cost of an enchantment. This is the base cost, before adjusting for skill.
            -- @function [parent=#SpellCastFormulas] calculateBaseEnchantmentCastCost
            -- @param openmw.core#gameObject item Enchanted item
            -- @return #number Base casting cost (not adjusted for skill)
            calculateBaseEnchantmentCastCost = function(record) return 0 end,

            --- Calculates the base casting cost of the given spell or enchantment. Note that this is the base casting cost
            -- and should not be used to get the end cost of a spell or enchantment.
            -- @function [parent=#SpellCastFormulas] calculateBaseCastCost
            -- @param #any castable Either a @{openmw.core#Spell} record or a @{openmw.core#Enchantment} record
            -- @param #boolean isEnchantment Set this to true if the record is an enchantment.
            -- @return #number Base casting cost
            calculateBaseCastCost = function(record, isEnchantment) return 0 end,

            --- Calculates the casting cost contribution of the given @{openmw.core#MagicEffectWithParams}
            -- @function [parent=#SpellCastFormulas] calculateEffectCost
            -- @param openmw.core#MagicEffectWithParams effect
            -- @param #boolean isEnchantment Set this to true if the calculation is being done for an enchanted item
            -- @param #boolean isSpellCreation Set this to true if the calculation is being done for spell creation
            -- @return #number Total effect costs
            calculateEffectCost = function(effect, isEnchantment, isSpellCreation) end,

            --- Calculates the diffuse color to use for a projectile made from the list of effects.
            -- Note that this function assumes the effects are already filtered by range.
            -- @function [parent=#SpellCastFormulas] calculateProjectileDiffuseColour
            -- @param #list<openmw.core#MagicEffectWithParams> effects
            -- @return openmw.utils#Vector4 The color
            calculateProjectileDiffuseColour = function(effects) return util.vector4(0,0,0,0) end,

            --- Calculates the projectile speed for a projectile made from the list of effects.
            -- Note that this function assumes the effects are already filtered by range.
            -- @function [parent=#SpellCastFormulas] calculateProjectileSpeed
            -- @param #list<openmw.core#MagicEffectWithParams> effects
            -- @return #number The speed
            calculateProjectileSpeed = function(effects, actor) return 0 end,

            --- Calculates the base spell success chance, and its school.
            -- The reason success chance and school are wrapped into the same function, is that the formula for computing
            -- them overlap.
            -- @function [parent=#SpellCastFormulas] calculateSpellBaseChanceAndSchool
            -- @param #any record Any magic record
            -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
            -- @return #number,#string The success chance and the school
            calculateSpellBaseChanceAndSchool = function(spellRecord, caster) return 0, 'Alteration' end,

            --- Calculates the effective spell success chance.
            -- Note that this function differs from @{SpellCasting#getChance} in that it will compute a chance regardless of magic record type,
            -- while @{SpellCasting#getChance} will only calculate a chance for @{SpellCasting#SpellType.ESM3Spell}.
            -- @function [parent=#SpellCastFormulas] calculateSpellSuccessChance
            -- @param #any record Any magic record
            -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
            -- @return #number,#string The success chance and the school
            calculateSpellSuccessChance = function(spellRecord, caster) return 0 end,

            --- Calculates the casting cost contribution of the given @{openmw.core#MagicEffectWithParams}
            -- @function [parent=#SpellCastFormulas] calculateTotalEffectCost
            -- @param #list<openmw.core#MagicEffectWithParams> effects
            -- @param #boolean isEnchantment Set this to true if the calculation is being done for an enchanted item
            -- @param #boolean isSpellCreation Set this to true if the calculation is being done for spell creation
            -- @return #number Total effect costs
            calculateTotalEffectCost = function(effects, isEnchantment, isSpellCreation) return 0 end,
        },

        --- @{#SpellCastUtils}
        -- @field [parent=#SpellCasting] #SpellCastUtils utils
        utils = {

            --- Spellcast utility functions.
            -- @type SpellCastUtils

            --- Filters the list of effects by their index
            -- @function [parent=#SpellCastUtils] filterByIndex
            -- @param #string id String id of the spell.
            -- @param #list<number> indexes List of numeric indexes
            -- @return #list<openmw.core#MagicEffectWithParams> List of effects
            filterByIndex = function(enams, filter) return {} end,

            --- Filters the list of effects by range
            -- @function [parent=#SpellCastUtils] getEffectsByRange
            -- @param #list<openmw.core#MagicEffectWithParams> effects List of effects to filter
            -- @param openmw.core#SpellRange range The range to get effects for
            -- @return #list<openmw.core#MagicEffectWithParams> New table with a list of effects of the given range
            getEffectsByRange = function(effects, range) return {} end,

            --- Gets the name of the appropriate sound to play on spell failure
            -- @function [parent=#SpellCastUtils] getFailureSound
            -- @param #string id String id of the spell.
            -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
            -- @return #string String id of the sound.
            getFailureSound = function(id, actor) return 'Spell Failure Alteration' end,

            --- Translates any record id into a corresponding magic record, if there is one.
            -- @function [parent=#SpellCastUtils] getMagicRecord
            -- @param #string id String record id
            -- @return #any,SpellCasting#SpellType The record, or nil if ther was none, and a @{SpellCasting#SpellType} corresponding to what kind of record was found.
            getMagicRecord = function(id) return nil end,

            --- Play magic VFX on this actor. This adds the vfx for each effect passed.
            -- @function [parent=#SpellCastUtils] playMagicEffects
            -- @param openmw.core#gameObject target The object the VFX should be played on
            -- @param #string type What type of VFX. This should be the string prefix of a vfx static field of a @{openmw.core#MagicEffect} record. E.g. to play hit effects (which uses @{openmw.core#MagicEffect.hitStatic}), pass 'hit'.
            -- @param #list<openmw.core#MagicEffectWithParams> effects The list of magic effects to play vfx for.
            playMagicEffects = function(target, type, effects) end,

            --- Convenience function for checking if a spell counts as a Power
            -- @function [parent=#SpellCastUtils] isPower
            -- @param #string id String id of the spell.
            -- @return #boolean True if the spell is a power, false otherwise. Always false for enchantments/potions/ingredients.
            isPower = function(id) return false end,

            --- Play casting magic VFX on this actor. This adds the vfx seen on the hands when casting a spell
            -- @function [parent=#SpellCastUtils] playCastingEffects
            -- @param #string id String id of the spell being cast. Can be any spell, enchantment, enchanted item, potion, or ingredient.
            -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
            playCastingEffects = function(record, target) end,


            --- Creates a @{openmw.world#ProjectileParams} from a spell
            -- @function [parent=#SpellCasting] getProjectileParams
            -- @param #string id String id of the spell.
            -- @return openmw.world#ProjectileParams The parameters for creating a projectile from this spell, or nil if the spell has no ranged effects.
            getProjectileParams = function(effects) return {} end,
        },

        --- Enum used to describe what type of spell is being referenced.
        -- @type SpellType
        -- @field #string ESM3Spell
        -- @field #string ESM3Enchant
        -- @field #string ESM3Potion
        -- @field #string ESM3Ingredient

        --- @{#SpellType}
        -- @field [parent=#SpellCasting] #SpellType SPELL_TYPE
    },
}
