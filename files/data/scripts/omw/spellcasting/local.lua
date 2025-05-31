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

local function playCastingEffects(id)
    -- Vanilla uses the last magic effect in the list to texture the vfx.
    local effects = common.getEffects(id)
    local lastEffect = effects[#effects]
    local effectRecord = core.magic.effects.records[lastEffect.id]
    local eventParams = {
        model = types.Static.record('VFX_Hands').model,
        options = {
            bonename = 'Bip01 L Hand',
            particuleTextureOverride = lastEffect.effect.particle,
            spell = {id = id}
        },
    }
    self:sendEvent('AddVfx', eventParams)
    eventParams.options.bonename = 'Bip01 R Hand'
    self:sendEvent('AddVfx', eventParams)
end

local function onApplyMagicEffects(data)
    if Actor.isDead(self) then return end

    local spell = data.spell
    local options = {
        id = spell.id,
        item = spell.item,
    }
    for k, v in pairs(data.options) do
        options[k] = v
    end
    Actor.activeSpells(self):add(options)

    local effects = common.filterByIndex(common.getEffects(spell.id), options.effectsFilter)
    I.SpellCasting.playMagicEffects('hit', effects)
end

local function playMagicEffects(type, effects)
    local addedStatic = {}
    local addedSounds = {}
    for _, effect in pairs(effects) do
        local mgef = core.magic.effects.records[effect.id]
        local school = core.stats.Skill.record(mgef.school).school

        local sound = mgef[type..'Sound']
        if not sound or sound == '' then sound = school[type..'Sound'] end
        if not addedSounds[sound] then
            addedSounds[sound] = true
            self:sendEvent('PlaySound3d', {sound = sound})
        end

        local static = mgef[type..'Static']

        if not static or static == '' then static = 'vfx_default'..type end
        if not addedStatic[static] then
            addedStatic[static] = true
            self:sendEvent('AddVfx', {
                model = types.Static.record(static).model,
                options = {
                    vfxId = mgef.id,
                    particuleTextureOverride = mgef.particle,
                    loop = false,
                },
            })
        end
    end
end

local function onSpellcastComplete(data)
    if I.SkillProgression and not data.failed then
        local spell = data.spell
        local desc = common.describeMagic(spell.id)
        if desc.type == common.SPELL_TYPE.ESM3Spell then
            local _, school = common.calculateSpellSuccessChanceAndSchool(self, common.describeMagic(spell.id).record)
            I.SkillProgression.skillUsed(school, {useType = I.SkillProgression.SKILL_USE_TYPES.Spellcast_Success})
        elseif desc.type == common.SPELL_TYPE.ESM3Enchant then
            I.SkillProgression.skillUsed('enchant', {useType = I.SkillProgression.SKILL_USE_TYPES.Enchant_UseMagicItem})
        elseif desc.type == common.SPELL_TYPE.ESM3Ingredient then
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

local function rollChance(cast)
    local chance = common.getChance(cast.id, self)
    if chance then
        return util.randIntUniform(0, 100) < chance
    end

    return true
end

local function createAnimation(id)
    local effects = common.getEffects(id)
    local range = effects[1].range
    if range == core.magic.RANGE.Touch then
        range = 'touch'
    elseif range == core.magic.RANGE.Target then
        range = 'target'
    else
        range = 'self'
    end
    local params = {
        startKey = range..' start',
        stopKey = range..' stop',
        releasekey = range..' release',
        priority = I.AnimationController.defaultWeaponPriority,
    }
    if not animation.getTextKeyTime(self, 'spellcast: '..params.startKey)
        or not animation.getTextKeyTime(self, 'spellcast: '..params.stopKey)
        then
        params.startKey = 'start'
        params.stopKey = 'stop'
    end
    return I.AnimationController.AnimationObject:create('spellcast', params)
end

local function applyPower(cast)
    if common.isPower(cast.id) then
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

local function getCostCharge(itemOrId)
    return common.getEnchantmentCastCost(itemOrIdAsId(itemOrId), self)
end

local function getCostFatigue(id)
    return common.getFatigueCost(id, self)
end

local function getCostItem(id)
    local desc = common.describeMagic(id)
    if desc.type == common.SPELL_TYPE.ESM3Potion or desc.type == common.SPELL_TYPE.ESM3Ingredient then
        return 1
    end
    return nil
end

local function getCostHealth(id)
    return nil
end

local function applyCosts(cast)
    if cast.godMode then return true end

    local costCharge = cast.item and I.SpellCasting.getCostCharge(cast.item) or nil
    local costMagicka = I.SpellCasting.getCostMagicka(cast.id)
    local costFatigue = I.SpellCasting.getCostFatigue(cast.id)
    local costItem = I.SpellCasting.getCostItem(cast.id)
    local costHealth = I.SpellCasting.getCostHealth(cast.id)

    if costCharge and costCharge > 0 then
        if cast.item and costCharge <= I.SpellCasting.getItemCharge(cast.item) then
            core.sendGlobalEvent('ModifyItemCharge', {amount = -costCharge, item = cast.item})
        else
            self:sendEvent('SpellcastFailed', {message = '#{sMagicInsufficientCharge}', sound = spell:getFailureSound()})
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
        core.sendGlobalEvent('ConsumeItem', {amount = costItem, item = cast.item, actor = self.object})
    end

    return true
end

local function startCast(cast)
    if not applyPower(cast) then
        -- For some reason, a power already being used is the one condition where the rest is skipped entirely
        -- So we early out here
        return false
    end

    self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.Lua

    if cast.breakInvisibility then
        self:sendEvent('BreakInvisibility', {reason = 'spellcast', spell = {id = cast.id, item = cast.item}})
    end

    cast.failed = not applyCosts(cast)

    return true
end

local function releaseSpell()
    local cast = saveData.currentCast
    if not cast then
        print('Warning: Unexpected call to releaseSpell()')
        return
    end
    local spell = { id = cast.id, item = cast.item }

    cast.released = true
    if not cast.failed and not cast.godMode then
        if not rollChance(cast) then
            print('Rollfailed')
            cast.failed = true
            self:sendEvent('SpellcastFailed', {
                message = '#{sMagicSkillFail}',
                sound = common.getFailureSound(cast.id, self),
                spell = spell,
            })
        end
    end

    if not cast.failed then
        local touchTarget = nil
        local touchHitPosition = nil
        touchTarget, touchHitPosition = I.ActorController.getTouchTarget()
        local eventParams = {
            spell = spell,
            options = {
                caster = self,
                ignoreResistances = cast.godMode or cast.ignoreResistances,
                ignoreSpellAbsorption = cast.godMode or cast.ignoreSpellAbsorption,
                ignoreReflect = cast.godMode or cast.ignoreReflect,
            },
        }

        if common.hasEffectRange(cast.id, core.magic.RANGE.Self) then
            eventParams.options.range = core.magic.RANGE.Self
            eventParams.target = self
            core.sendGlobalEvent('Inflict', eventParams)
            if common.hasAoe(cast.id, core.magic.RANGE.Self) then
                eventParams.position = self.position
                eventParams.options.ignore = {self}
                core.sendGlobalEvent('ExplodeSpell', eventParams)
            end
        end

        if touchTarget and common.hasEffectRange(cast.id, core.magic.RANGE.Touch) then
            eventParams.options.range = core.magic.RANGE.Touch
            eventParams.target = touchTarget
            core.sendGlobalEvent('Inflict', eventParams)
            if common.hasAoe(cast.id, core.magic.RANGE.Touch) then
                eventParams.position = touchHitPosition
                eventParams.options.ignore = {touchTarget}
                core.sendGlobalEvent('ExplodeSpell', eventParams)
            end
        end

        -- Can't launch a magic projectile underwater
        if cast.projectile and not Actor.isSwimming(self) then
            core.sendGlobalEvent('LaunchProjectile', {
                actor = self,
                spell = spell,
                options = cast.projectile,
                target = cast.target,
            })
        end
        self:sendEvent('SpellcastComplete', {spell = {id = cast.id, item = cast.item}, failed = self.failed})
    end
end

local function castSpell(itemOrId)
    if not I.ActorController.isReady() then
        return nil
    end

    local cast = {}
    saveData.currentCast = cast

    if type(itemOrId) == 'string' then
        cast.id = itemOrId
    else
        cast.id = itemOrId.type.record(itemOrId).id
        cast.item = itemOrId
    end

    local desc = common.describeMagic(cast.id)
    if desc.type == common.SPELL_TYPE.ESM3Spell or (desc.type == common.SPELL_TYPE.ESM3Enchant and useMagicItemAnimation) then
        cast.animation = createAnimation(cast.id)
    end

    cast.godMode = godMode()
    cast.projectile = common.getProjectileParams(cast.id)
    cast.breakInvisibility = true
    self.mechanics.castingScriptedSpell = false

    if not onSpellCast(cast) or not startCast(cast) then
        return false
    end
    if cast.animation then
        I.SpellCasting.playCastingEffects(cast.id)
        I.SpellCasting.playMagicEffects('cast', common.getEffects(cast.id))
        local hasCallback = cast.animation:setCallback(cast.animation.params.releasekey, function()
            releaseSpell()
        end)
        cast.animation:play()
        if hasCallback then
            return true
        end
    end
    releaseSpell()
    return true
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

local function cancelSpellcast()
    local cast = saveData.currentCast
    if cast then
        if cast.animation then
            cast.animation:cancel()
        end

        self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.WeaponEquipped
    end
    saveData.currentCast = nil
end

local function completeSpellcast()
    local cast = saveData.currentCast
    if cast then
        if not cast.released then
            releaseSpell()
        end
        cancelSpellcast()
    end
end

local function updateSpellcast()
    local cast = saveData.currentCast
    if cast then
        if not cast.animation then
            completeSpellcast()
        else
            cast.animation:update()
            if not cast.animation:isPlaying() then
                completeSpellcast()
                return
            end
        end
    end
end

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

        --- Add new spell cast handler for this actor. Called immediately before the actors casts a spell
        -- and allows modifying any detail of the spellcast. Handlers take a single parameter of type I.Classes.Spellcast
        -- @function [parent=#SpellCasting] addOnSpellCastHandler
        -- @param #function handler The handler.
        addOnSpellCastHandler = function(handler)
            onSpellCastHandlers[#onSpellCastHandlers+1] = handler
        end,

        --- Causes the attached actor to cast a spell.
        -- Creates a #Spellcast object from the provided magic source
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

        --- Play magic VFX on this actor. This adds the vfx seen on the body when casting or hit by a spell
        -- @function [parent=#SpellCasting] playMagicEffects
        -- @param #string type What type of effect to play. Must be one of 'hit' or 'cast'.
        -- @param #any effects list of @{openmw.core#MagicEffectWithParams} List of spell effects to play. FIXME: #list<openmw.core#MagicEffectWithParams> is being rejected as type here by lua docs, why?
        playMagicEffects = playMagicEffects,

        --- Play casting magic VFX on this actor. This adds the vfx seen on the hands when casting a spell
        -- @function [parent=#SpellCasting] playCastingEffects
        -- @param #string id String id of the spell being cast. Can be any spell, enchantment, enchanted item, potion, or ingredient.
        playCastingEffects = playCastingEffects,

        --- Gets the enchantment charge casting cost of the given enchanted item.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostCharge
        -- @param #any Item ID, enchantment ID, or enchanted item object.
        -- @return #number The cost
        getCostCharge = getCostCharge,

        --- Gets the magicka casting cost of the given spell.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostMagicka
        -- @param #string Spell ID
        -- @return #number The cost
        getCostMagicka = common.getSpellCastCost,

        --- Gets the fatigue casting cost of the given spell.
        -- Normally this is always 0, but can be affected by GMST values.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostFatigue
        -- @param #string Spell ID
        -- @return #number The cost
        getCostFatigue = getCostFatigue,

        --- Gets the item cost of the given spell.
        -- The default implementation always returns 1 for potions/ingredients, and nil for other spells.
        -- This interface function is provided for modding convenience.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostFatigue
        -- @param #string Spell ID
        -- @return #number The cost
        getCostItem = getCostItem,

        --- Gets the health cost of the given spell.
        -- The default implementation always returns nil.
        -- This interface function is provided for modding convenience.
        -- Only available in local or player context
        -- @function [parent=#SpellCasting] getCostFatigue
        -- @param #string Spell ID
        -- @return #number The cost
        getCostHealth = getCostHealth,

        --- Gets the current charge of the given item.
        -- @function [parent=#SpellCasting] getItemCharge
        -- @param #gameObject
        -- @return #number The amount of charge left in the item
        getItemCharge = common.getItemEnchantmentCharge,
    },

    eventHandlers = {
        ApplyMagicEffects = onApplyMagicEffects,
        SpellcastFailed = onSpellcastFailed,
        SpellcastComplete = onSpellcastComplete,
        BreakInvisibility = function(data)
            Actor.activeEffects(self):remove(core.magic.EFFECT_TYPE.Invisibility)
        end,
    },
}
