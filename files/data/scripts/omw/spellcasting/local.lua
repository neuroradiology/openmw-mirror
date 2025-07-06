--- Basic spell casting interface
-- @module SpellCasting
-- @usage require('openmw.interfaces').SpellCasting

local self = require('openmw.self')
local async = require('openmw.async')
local types = require('openmw.types')
local util = require('openmw.util')
local core = require('openmw.core')
local animation = require('openmw.animation')
local I = require('openmw.interfaces')
local common = require('scripts.omw.spellcasting.common')
local Actor = types.Actor
local Potion = types.Potion
local Ingredient = types.Ingredient
local Item = types.Item
local isPlayer = types.Player.objectIsInstance(self)

local godMode = function() return false end
if isPlayer then
    -- openmw.debug is only allowed on player scripts
    godMode = function() return require('openmw.debug').isGodMode() end
end

local ui = nil
if isPlayer then
    ui = require('openmw.ui')
end

local settings = require('scripts.omw.spellcasting.settings')
local useMagicItemAnimation = false
local function updateSettings()
    useMagicItemAnimation = settings.spellcasting:get('useMagicItemAnimation')
end
settings.spellcasting:subscribe(async:callback(updateSettings))

local onSpellCastHandlers = {}
local saveData = {}

local function onApplyMagicEffects(options)
    if Actor.isDead(self) then return end
    Actor.activeSpells(self):add(options)
    local effects = I.SpellCasting.utils.filterByIndex(I.SpellCasting.utils.getMagicRecord(options.id).effects, options.effects)
    I.SpellCasting.utils.playMagicEffects(self, 'hit', effects)
end

local function onSpellcastComplete(data)
    if I.SkillProgression and not data.failed then
        local spellcast = data.spellcast
        local _, type = I.SpellCasting.utils.getMagicRecord(spellcast.id)
        if type == I.SpellCasting.SPELL_TYPE.ESM3Spell then
            local school = I.SpellCasting.getSchool(spellcast.id)
            I.SkillProgression.skillUsed(school, {useType = I.SkillProgression.SKILL_USE_TYPES.Spellcast_Success})
        elseif type == I.SpellCasting.SPELL_TYPE.ESM3Enchant then
            I.SkillProgression.skillUsed('enchant', {useType = I.SkillProgression.SKILL_USE_TYPES.Enchant_UseMagicItem})
        elseif type == I.SpellCasting.SPELL_TYPE.ESM3Ingredient then
            I.SkillProgression.skillUsed('alchemy', {useType = I.SkillProgression.SKILL_USE_TYPES.Alchemy_UseIngredient})
        end
    end
end

local function onSpellcastFailed(data)
    if isPlayer and data.message then
        ui.showMessage(data.message)
    end
    if data.sound then
        core.sound.playSound3d(data.sound, self)
    end
end

local function onSpellCast(cast)
    for i = #onSpellCastHandlers, 1, -1 do
        if onSpellCastHandlers[i](cast) == false then
            return false -- skip other handlers
        end
    end
    return true
end

local function rollChance(spellcast)
    local chance = I.SpellCasting.getChance(spellcast.id)
    if chance then
        return util.randIntUniform(0, 100) < chance
    end

    return true
end

local function createAnimation(record)
    local effects = record.effects
    -- Animation is chosen based on the range of the first effect only
    local range = effects[1].range
    if range == core.magic.RANGE.Touch then
        range = 'touch'
    elseif range == core.magic.RANGE.Target then
        range = 'target'
    else
        range = 'self'
    end
    local options = {
        startKey = range..' start',
        stopKey = range..' stop',
        priority = I.AnimationController.defaultWeaponPriority,
    }
    if not animation.getTextKeyTime(self, 'spellcast: '..options.startKey)
        or not animation.getTextKeyTime(self, 'spellcast: '..options.stopKey)
        then
        options.startKey = 'start'
        options.stopKey = 'stop'
    end

    local releaseKey = range..' release'
    if not animation.getTextKeyTime(self, 'spellcast: '..releaseKey) then
        releaseKey = nil
    end
    --return I.AnimationController.AnimationObject:create('spellcast', options)
    return {
        groupname = 'spellcast',
        releaseKey = releaseKey,
        options = options,
    }
end

local function applyPower(cast)
    if I.SpellCasting.utils.isPower(cast.id) then
        if not I.SpellCasting.canUsePower(cast.id) then
            self:sendEvent('SpellcastFailed', { message = '#{sPowerAlreadyUsed}', spell = {id = cast.id}})
            return false
        else
            I.SpellCasting.usePower(cast.id)
        end
    end
    return true
end

local function itemOrIdAsId(itemOrId)
    if type(itemOrId) == 'string' then
        return itemOrId
    else
        return itemOrId.type.record(itemOrId).id
    end
end

local function applyCosts(spellcast)
    if spellcast.godMode then return true end

    local costCharge = spellcast.item and I.SpellCasting.getCostCharge(spellcast.item) or nil
    local costMagicka = I.SpellCasting.getCostMagicka(spellcast.id)
    local costFatigue = I.SpellCasting.getCostFatigue(spellcast.id)
    local costItem = I.SpellCasting.getCostItem(spellcast.id)
    local costHealth = I.SpellCasting.getCostHealth(spellcast.id)

    if costCharge and costCharge > 0 then
        if spellcast.item and costCharge <= I.SpellCasting.getItemCharge(spellcast.item) then
            core.sendGlobalEvent('ModifyItemCharge', {amount = -costCharge, item = spellcast.item})
        else
            self:sendEvent('SpellcastFailed', {message = '#{sMagicInsufficientCharge}', sound = I.SpellCasting.utils.getFailureSound(spellcast.id)})
            return false
        end
    end

    if costMagicka and costMagicka > 0 then
        local magicka = Actor.stats.dynamic.magicka(self)
        if costMagicka <= magicka.current then
            self:sendEvent('ModifyStat', {stat = 'magicka', amount = -costMagicka})
        else
            -- Note: This case does not play any sounds
            self:sendEvent('SpellcastFailed', {message = '#{sMagicInsufficientSP}'})
            return false
        end
    end

    if costFatigue and costFatigue > 0 then
        self:sendEvent('ModifyStat', {stat = 'fatigue', amount = -costFatigue})
    end

    if costHealth and costHealth > 0 then
        self:sendEvent('ModifyStat', {stat = 'health', amount = costHealth})
    end

    if costItem and costItem > 0 then
        core.sendGlobalEvent('ConsumeItem', {amount = costItem, item = spellcast.item, actor = self.object})
    end

    return true
end

local function startSpell(spellcast)
    if not applyPower(spellcast) then
        -- For some reason, a power already being used is the one condition where the rest is skipped entirely
        -- So we early out here
        return false
    end

    self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.Lua

    if spellcast.breakInvisibility then
        I.SpellCasting.breakInvisibility()
    end

    spellcast.failed = not applyCosts(spellcast)

    return true
end

local function releaseSpell(spellcast)
    if not spellcast then spellcast = saveData.spellcast end
    if not spellcast then
        print('Warning: Unexpected call to releaseSpell()')
        return
    end
    spellcast.released = true

    if not spellcast.failed and not spellcast.godMode then
        if not rollChance(spellcast) then
            cast.failed = true
            self:sendEvent('SpellcastFailed', {
                message = '#{sMagicSkillFail}',
                sound = I.SpellCasting.utils.getFailureSound(spellcast.id),
                spellcast = spellcast,
            })
        end
    end

    if not spellcast.failed then
        local touchTarget = nil
        local touchHitPosition = nil
        touchTarget, touchHitPosition = I.ActorController.getTouchTarget()
        local eventParams = {
            spellcast = spellcast,
            options = {
                caster = spellcast.caster,
                ignoreResistances = spellcast.godMode or spellcast.ignoreResistances,
                ignoreSpellAbsorption = spellcast.godMode or spellcast.ignoreSpellAbsorption,
                ignoreReflect = spellcast.godMode or spellcast.ignoreReflect,
            },
        }

        local record = I.SpellCasting.utils.getMagicRecord(spellcast.id)
        if common.hasEffectRange(record.effects, core.magic.RANGE.Self) then
            I.SpellCasting.inflict(spellcast, self, core.magic.RANGE.Self)
            if common.hasAoe(record.effects, core.magic.RANGE.Self) then
                core.sendGlobalEvent('ExplodeSpell', {
                    spellcast = spellcast,
                    options = {
                        range = core.magic.RANGE.self,
                        position = self.position,
                    }
                })
            end
        end

        if touchTarget and common.hasEffectRange(record.effects, core.magic.RANGE.Touch) then
            I.SpellCasting.inflict(spellcast, touchTarget, core.magic.RANGE.Touch)
            if common.hasAoe(record.effects, core.magic.RANGE.Touch) then
                spellcast.ignore[#spellcast.ignore+1] = touchTarget
                core.sendGlobalEvent('ExplodeSpell', {
                    spellcast = spellcast,
                    options = {
                        range = core.magic.RANGE.self,
                        position = touchHitPosition,
                    }
                })
                spellcast.ignore[#spellcast.ignore] = nil
            end
        end

        -- Can't launch a magic projectile underwater
        if spellcast.projectile and not Actor.isSwimming(self) then
            core.sendGlobalEvent('LaunchProjectile', {
                actor = self,
                spellcast = spellcast,
                options = spellcast.projectile,
                target = spellcast.target,
            })
        end
        self:sendEvent('SpellcastComplete', {spellcast = spellcast})
    end
end

local function castSpell(itemOrId)
    if not I.ActorController.isReady() then
        return
    end

    local spellcast = {}
    saveData.spellcast = spellcast

    if type(itemOrId) == 'string' then
        spellcast.id = itemOrId
    else
        spellcast.id = itemOrId.type.record(itemOrId).id
        spellcast.item = itemOrId
    end

    local record, type = I.SpellCasting.utils.getMagicRecord(spellcast.id)
    if type ~= I.SpellCasting.SPELL_TYPE.ESM3Spell and not spellcast.item then
        print('Warning: Tried to cast item magic without an item')
        return
    end

    if type == I.SpellCasting.SPELL_TYPE.ESM3Spell or (type == I.SpellCasting.SPELL_TYPE.ESM3Enchant and useMagicItemAnimation) then
        spellcast.animation = createAnimation(record)
    end

    spellcast.godMode = godMode()
    spellcast.projectile = I.SpellCasting.getProjectileParams(
        I.SpellCasting.utils.getEffectsByRange(record.effects, core.magic.RANGE.Target))
    spellcast.breakInvisibility = true
    spellcast.caster = self
    self.mechanics.castingScriptedSpell = false

    if not onSpellCast(spellcast) or not I.SpellCasting.startSpell(spellcast) then
        -- Spellcasting was stopped before any side effects were applied.
        -- exit and do nothing.
        saveData.spellcast = nil
        return
    end
    if spellcast.animation then
        I.SpellCasting.utils.playCastingEffects(record)
        I.SpellCasting.utils.playMagicEffects(self, 'cast', record.effects)
        I.AnimationController.playBlendedAnimation(spellcast.animation.groupname, spellcast.animation.options)
        if spellcast.animation.releaseKey then
            -- Release will wait until the releaseKey is seen in the animation (or the animation ends)
            -- set these values aside to simplify the animation key check
            saveData.releaseGroup = spellcast.animation.groupname
            saveData.releaseKey = spellcast.animation.releaseKey
            return
        end
    end
    releaseSpell(spellcast)
    return
end

local function castSelected()
    local castable = Actor.getSelectedSpell(self)
    if castable then
        castable = castable.id
    else
        castable = Actor.getSelectedEnchantedItem(self)
    end
    if castable then
        I.SpellCasting.castSpell(castable)
    end
end

local function cancelSpellcast(spellcast)
    if not spellcast then spellcast = saveData.spellcast end
    if spellcast then
        if spellcast.animation then
            animation.cancel(self, spellcast.animation.groupname)
        end

        self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.WeaponEquipped
    end
    saveData.spellcast = nil
    saveData.releaseKey = nil
    saveData.releaseGroup = nil
end

local function completeSpell(spellcast)
    if not spellcast then spellcast = saveData.spellcast end
    if not spellcast then
        print('Warning: Unexpected call to completeSpell()')
        return
    end
    if not spellcast.released then
        I.SpellCasting.releaseSpell(spellcast)
    end
    cancelSpellcast(spellcast)
end

local function breakInvisibility()
    Actor.activeEffects(self):remove(core.magic.EFFECT_TYPE.Invisibility)
end

local function updateSpellcast()
    local spellcast = saveData.spellcast
    if spellcast then
        if spellcast.animation then
            local gn = spellcast.animation.groupname
            if not animation.isPlaying(self, gn) or animation.getCompletion(self, gn) >= 1 then
                completeSpell(spellcast)
                return
            end
        else
            completeSpell(spellcast)
        end
    end
end

I.AnimationController.addTextKeyHandler('', function(groupname, key)
    if saveData.releaseGroup then
        if saveData.releaseGroup == groupname and saveData.releaseKey == key then
            I.SpellCasting.releaseSpell(saveData.spellcast)
        end
    end
end)

-- Note that we do not save usePowerInterval in onSave()/onLoad() because we want it to reset back to default
-- if a mod that changed it gets removed
local usePowerInterval = 24*60*60
-- For the same reason, we save when the power was last used and not how long until next use
saveData.powerLastUsed = {}

local function updatePowerUsed()
    local toRemove = {}
    local limit = core.getGameTime() - usePowerInterval
    for id, lastUsed in pairs(saveData.powerLastUsed) do
        if lastUsed < limit then
            toRemove[#toRemove + 1] = id
        end
    end
    for _, id in pairs(toRemove) do
        saveData.powerLastUsed[id] = nil
    end
end

local function resetPowerUsed(id)
    if id then
        saveData.powerLastUsed[id] = nil
    else
        saveData.powerLastUsed = {}
    end
end

local spellcastingOverridden = false

local function spellcastAllowed()
    return not spellcastingOverridden and I.ActorController.isReady()
end

local function onUpdate(dt)
    updatePowerUsed()
    updateSpellcast()
    if not (self.controls.use == 0) then
        if Actor.getStance(self) == Actor.STANCE.Spell and spellcastAllowed() then
            I.SpellCasting.castSelected()
            self.controls.use = 0
        end
    end
end

local function onSave()
    -- TODO: Store animation time so we can resume mid animation
    return saveData
end

local function initialize()
    updateSettings()
end

local function onInit(initData)
    initialize()
end

local function onLoad(data, initData)
    initialize()
    if data then
        saveData = data
        if not saveData.powerLastUsed then saveData.powerLastUsed = {} end
    end
end

return {
    engineHandlers = {
        onUpdate = onUpdate,
        onInit = onInit,
        onLoad = onLoad,
    },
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
        addOnSpellCastHandler = function(handler)
            onSpellCastHandlers[#onSpellCastHandlers+1] = handler
        end,

        --- Breaks invisibility. If used in local scope, always breaks invisibility on self. If used in global scope, an actor must be supplied.
        -- @function [parent=#SpellCasting] breakInvisibility
        -- @param openmw.core#GameObject actor The actor to break invisibility (ignored in local scope)
        breakInvisibility = breakInvisibility,

        --- Causes the attached actor to cast a spell.
        -- @function [parent=#SpellCasting] castSpell
        -- @param #any spell A #Spell class, a spell id, an enchanted item or id, a potion or id, or ingredient or id.
        castSpell = castSpell,

        --- Convenience function to cast the currently selected spell or enchanted item
        -- @function [parent=#SpellCasting] castSelected
        castSelected = castSelected,

        --- Cancels any active spellcasting (no refunds)
        -- @function [parent=#SpellCasting] cancelSpellcast
        cancelSpellcast = cancelSpellcast,

        --- Check if a power is available for casting
        -- @function [parent=#SpellCasting] canUsePower
        -- @param #string Spell ID.
        canUsePower = function(id) return saveData.powerLastUsed[id] == nil end,

        --- Change the interval at which powers are usable. If set to nil, disables power limits.
        -- @function [parent=#SpellCasting] setUsePowerInterval
        -- @param #number In-game Seconds between each power use.
        setUsePowerInterval = function(interval) usePowerInterval = interval end,

        --- Resets a specific power's used status, or all powers' if nil.
        -- @function [parent=#SpellCasting] resetPowerUsed
        -- @param #string Spell ID
        resetPowerUsed = resetPowerUsed,

        --- Marks a power as used
        -- @function [parent=#SpellCasting] usePower
        -- @param #string Spell ID
        usePower = function(id) saveData.powerLastUsed[id] = core.getGameTime() end,

        --- When set to true, spell casting controls will not be processed and are free to be handled by another script.
        -- If you want to override the controls themselves, consider using the [Controls](interface_controls.html) interface instead.
        -- @function [parent=#SpellCasting] overrideSpellcasting
        -- @param #boolean value
        overrideSpellcasting = function(v) spellcastingOverridden = v end,

        --- Gets the enchantment charge casting cost of the given enchanted item.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostCharge
        -- @param #any Item ID, enchantment ID, or enchanted item object.
        -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
        -- @return #number The cost
        getCostCharge = function(itemOrId, actor)
            return common.getCostCharge(itemOrIdAsId(itemOrId), actor or self)
        end,

        --- Gets the magicka casting cost of the given spell.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostMagicka
        -- @param #string Spell ID
        -- @return #number The cost
        getCostMagicka = common.getCostMagicka,

        --- Gets the fatigue casting cost of the given spell.
        -- Normally this is always 0, but can be affected by GMST values.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostFatigue
        -- @param #string Spell ID
        -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
        -- @return #number The cost
        getCostFatigue = function(id, actor)
            return common.getCostFatigue(id, actor or self)
        end,

        --- Gets the item cost of the given spell.
        -- The default implementation always returns 1 for potions/ingredients, and nil for other spells.
        -- This interface function is provided for modding convenience.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostItem
        -- @param #string Spell ID
        -- @return #number The cost
        getCostItem = common.getCostItem,

        --- Gets the health cost of the given spell.
        -- The default implementation always returns nil.
        -- This interface function is provided for modding convenience.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostHealth
        -- @param #string Spell ID
        -- @return #number The cost
        getCostHealth = function(id)
            return nil
        end,

        --- Gets the current charge of the given item.
        -- @function [parent=#SpellCasting] getItemCharge
        -- @param #gameObject
        -- @return #number The amount of charge left in the item
        getItemCharge = common.getItemCharge,

        --- Gets the success chance of casting the given spell
        -- @function [parent=#SpellCasting] getChance
        -- @param #string id The string id of the spell.
        -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
        -- @return #number The % chance of success, or nil if chance does not apply (e.g. powers, potions, etc.)
        getChance = function(id, actor) common.getChance(id, actor or self) end,

        --- Gets the current school of the given spell
        -- @function [parent=#SpellCasting] getSchool
        -- @param #string id The string id of the spell or other magic record
        -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
        -- @return #string The school of the spell. May vary based on caster skill for spells that consist of effects from multiple schools.
        getSchool = function(id, actor)
            local record = I.SpellCasting.utils.getMagicRecord(id)
            local _, school = I.SpellCasting.formulas.calculateSpellBaseChanceAndSchool(record, actor or self)
            return school
        end,

        --- Creates a @{openmw.world#ProjectileParams} from a spell
        -- @function [parent=#SpellCasting] getProjectileParams
        -- @param #string id String id of the spell.
        -- @return openmw.world#ProjectileParams The parameters for creating a projectile from this spell, or nil if the spell has no ranged effects.
        getProjectileParams = common.getProjectileParams,

        --- Apply all starting costs and conditions for casting a spell.
        -- This include magicka and charge costs, breaking invisibility, and consuming the daily power usage if the spell is a power.
        -- This also marks the actor as busy by setting self.mechanics.upperBodyState to self.mechanics.UPPER_BODY_STATE.Lua
        -- This function is used internally when castSpell() is used and is offered as convenience for modders who are implementing a custom casting sequence.
        -- @function [parent=#SpellCasting] startSpell
        -- @param #SpellCast cast A table of spellcasting options
        -- @return #boolean true if all checks passed and the spell can be cast, false otherwise.
        startSpell = startSpell,

        --- Releases the spell, inflicting it upon applicable self and touch targets, and launching the projectile if applicable.
        -- This also awards the player character skill progress if applicable.
        -- This function is used internally when castSpell() is used and is offered as convenience for modders who are implementing a custom casting sequence.
        -- @function [parent=#SpellCasting] releaseSpell
        -- @param #SpellCast cast A table of spellcasting options
        -- @return #number The amount of charge left in the item
        releaseSpell = releaseSpell,

        --- Completes spellcasting by canceling all ongoing animations from thsi spell and clearing the busy state by setting
        -- self.mechanics.upperBodyState back to self.mechanics.UPPER_BODY_STATE.WeaponReady
        -- This function is used internally when castSpell() is used and is offered as convenience for modders who are implementing a custom casting sequence.
        -- @function [parent=#SpellCasting] completeSpell
        -- @param #SpellCast cast A table of spellcasting options
        -- @return #number The amount of charge left in the item
        completeSpell = completeSpell,

        --- Inflicts magic effects of a spell on the target character, filtered by range.
        -- This function is used internally when castSpell() or releaseSpell() is used and is offered as convenience for modders who are implementing a custom casting sequence.
        -- @function [parent=#SpellCasting] inflict
        -- @param #SpellCast cast A table of spellcasting options
        -- @param #gameObject target The Actor or Lockable to inflict the spell on.
        -- @param openmw.core#SpellRange range The range used to filter effects. If nil, all effects are applied regardless of range.
        inflict = common.inflict,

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
            calculateBaseEnchantmentCastCost = common.calculateBaseEnchantmentCastCost,

            --- Calculates the base casting cost of the given spell or enchantment. Note that this is the base casting cost
            -- and should not be used to get the end cost of a spell or enchantment.
            -- @function [parent=#SpellCastFormulas] calculateBaseCastCost
            -- @param #any castable Either a @{openmw.core#Spell} record or a @{openmw.core#Enchantment} record
            -- @param #boolean isEnchantment Set this to true if the record is an enchantment.
            -- @return #number Base casting cost
            calculateBaseCastCost = common.calculateBaseCastCost,

            --- Calculates the casting cost contribution of the given @{openmw.core#MagicEffectWithParams}
            -- @function [parent=#SpellCastFormulas] calculateEffectCost
            -- @param openmw.core#MagicEffectWithParams effect
            -- @param #boolean isEnchantment Set this to true if the calculation is being done for an enchanted item
            -- @param #boolean isSpellCreation Set this to true if the calculation is being done for spell creation
            -- @return #number Total effect costs
            calculateEffectCost = common.calculateEffectCost,

            --- Calculates the diffuse color to use for a projectile made from the list of effects.
            -- Note that this function assumes the effects are already filtered by range.
            -- @function [parent=#SpellCastFormulas] calculateProjectileDiffuseColour
            -- @param #list<openmw.core#MagicEffectWithParams> effects
            -- @return openmw.utils#Vector4 The color
            calculateProjectileDiffuseColour = common.calculateProjectileDiffuseColour,

            --- Calculates the projectile speed for a projectile made from the list of effects.
            -- Note that this function assumes the effects are already filtered by range.
            -- @function [parent=#SpellCastFormulas] calculateProjectileSpeed
            -- @param #list<openmw.core#MagicEffectWithParams> effects
            -- @return #number The speed
            calculateProjectileSpeed = function(effects, actor)
                return common.calculateProjectileSpeed(effects, actor or self)
            end,

            --- Calculates the base spell success chance, and its school.
            -- The reason success chance and school are wrapped into the same function, is that the formula for computing
            -- them overlap.
            -- @function [parent=#SpellCastFormulas] calculateSpellBaseChanceAndSchool
            -- @param #any record Any magic record
            -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
            -- @return #number,#string The success chance and the school
            calculateSpellBaseChanceAndSchool = function(spellRecord, actor)
                return common.calculateSpellBaseChanceAndSchool(spellRecord, actor or self)
            end,

            --- Calculates the effective spell success chance.
            -- Note that this function differs from @{SpellCasting#getChance} in that it will compute a chance regardless of magic record type,
            -- while @{SpellCasting#getChance} will only calculate a chance for @{SpellCasting#SpellType.ESM3Spell}.
            -- @function [parent=#SpellCastFormulas] calculateSpellSuccessChance
            -- @param #any record Any magic record
            -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
            -- @return #number,#string The success chance and the school
            calculateSpellSuccessChance = function(spellRecord, actor)
                return common.calculateSpellSuccessChance(spellRecord, actor or self)
            end,

            --- Calculates the casting cost contribution of the given @{openmw.core#MagicEffectWithParams}
            -- @function [parent=#SpellCastFormulas] calculateTotalEffectCost
            -- @param #list<openmw.core#MagicEffectWithParams> effects
            -- @param #boolean isEnchantment Set this to true if the calculation is being done for an enchanted item
            -- @param #boolean isSpellCreation Set this to true if the calculation is being done for spell creation
            -- @return #number Total effect costs
            calculateTotalEffectCost = common.calculateTotalEffectCost,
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
            filterByIndex = common.filterByIndex,

            --- Filters the list of effects by range
            -- @function [parent=#SpellCastUtils] getEffectsByRange
            -- @param #list<openmw.core#MagicEffectWithParams> effects List of effects to filter
            -- @param openmw.core#SpellRange range The range to get effects for
            -- @return #list<openmw.core#MagicEffectWithParams> New table with a list of effects of the given range
            getEffectsByRange = common.getEffectsByRange,

            --- Gets the name of the appropriate sound to play on spell failure
            -- @function [parent=#SpellCastUtils] getFailureSound
            -- @param #string id String id of the spell.
            -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
            -- @return #string String id of the sound.
            getFailureSound = function(id, actor)
                common.getFailureSound(id, actor or self)
            end,

            --- Translates any record id into a corresponding magic record, if there is one.
            -- @function [parent=#SpellCastUtils] getMagicRecord
            -- @param #string id String record id
            -- @return #any,SpellCasting#SpellType The record, or nil if ther was none, and a @{SpellCasting#SpellType} corresponding to what kind of record was found.
            getMagicRecord = common.getMagicRecord,

            --- Play magic VFX on this actor. This adds the vfx for each effect passed.
            -- @function [parent=#SpellCastUtils] playMagicEffects
            -- @param openmw.core#gameObject target The object the VFX should be played on
            -- @param #string type What type of VFX. This should be the string prefix of a vfx static field of a @{openmw.core#MagicEffect} record. E.g. to play hit effects (which uses @{openmw.core#MagicEffect.hitStatic}), pass 'hit'.
            -- @param #list<openmw.core#MagicEffectWithParams> effects The list of magic effects to play vfx for.
            playMagicEffects = common.playMagicEffects,

            --- Convenience function for checking if a spell counts as a Power
            -- @function [parent=#SpellCastUtils] isPower
            -- @param #string id String id of the spell.
            -- @return #boolean True if the spell is a power, false otherwise. Always false for enchantments/potions/ingredients.
            isPower = common.isPower,

            --- Play casting magic VFX on this actor. This adds the vfx seen on the hands when casting a spell
            -- @function [parent=#SpellCastUtils] playCastingEffects
            -- @param #string id String id of the spell being cast. Can be any spell, enchantment, enchanted item, potion, or ingredient.
            -- @param openmw.core#GameObject caster The casting actor. Defaults to self in local scope.
            playCastingEffects = function(id, actor)
                common.playCastingEffects(id, actor or self)
            end,
        },

        --- Enum used to describe what type of spell is being referenced.
        -- @type SpellType
        -- @field #string ESM3Spell
        -- @field #string ESM3Enchant
        -- @field #string ESM3Potion
        -- @field #string ESM3Ingredient

        --- @{#SpellType}
        -- @field [parent=#SpellCasting] #SpellType SPELL_TYPE
        SPELL_TYPE = common.SPELL_TYPE,
    },

    eventHandlers = {
        ApplyMagicEffects = onApplyMagicEffects,
        SpellcastFailed = onSpellcastFailed,
        SpellcastComplete = onSpellcastComplete,
    },
}
