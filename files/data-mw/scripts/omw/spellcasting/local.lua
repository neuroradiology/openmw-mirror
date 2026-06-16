local self = require('openmw.self')
local types = require('openmw.types')
local util = require('openmw.util')
local core = require('openmw.core')
local animation = require('openmw.animation')
local I = require('openmw.interfaces')
local auxUtil = require('openmw_aux.util')
local common = require('scripts.omw.spellcasting.common')
local Actor = types.Actor
local Item = types.Item
local isPlayer = types.Player.objectIsInstance(self)
local actorSpells = Actor.spells(self)

local godMode = function() return false end
if isPlayer then
    -- openmw.debug is only allowed on player scripts
    godMode = function() return require('openmw.debug').isGodMode() end
end

local ui = nil
if isPlayer then
    ui = require('openmw.ui')
end

local l10n = core.l10n('OMWEngine')

local onSpellCastHandlers = {}
local saveData = {}

local function onApplyMagicEffects(options)
    if Actor.isDead(self) then return end
    Actor.activeSpells(self):add(options)
    local effects = I.SpellCasting.utils.filterByIndex(I.SpellCasting.utils.getMagicRecord(options.id).effects, options.effects)
    I.SpellCasting.utils.playMagicEffects(self, 'hit', effects, true)
end

local function onSpellcastComplete(data)
    if I.SkillProgression and data.spellcast then
        local spellcast = data.spellcast
        if spellcast.noSkill or spellcast.failed then
            return
        end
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

local function releaseIfNotReleased(spellcast)
    if not spellcast.released then
        I.SpellCasting.releaseSpell(spellcast)
        self:sendEvent('SpellcastComplete', {spellcast = spellcast})
    end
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
    return {
        groupname = 'spellcast',
        releaseKey = releaseKey,
        options = options,
    }
end

local function applyPower(cast)
    if I.SpellCasting.utils.isPower(cast.id) then
        if not actorSpells:canUsePower(cast.id) then
            self:sendEvent('SpellcastFailed', { message = l10n'PowerAlreadyUsed', spell = {id = cast.id}})
            return false
        else
            I.SpellCasting.markPowerUsed(cast.id)
        end
    end
    return true
end

local function applyCosts(spellcast)
    local costCharge = spellcast.item and I.SpellCasting.getCostCharge(spellcast.item) or nil
    local costMagicka = I.SpellCasting.getCostMagicka(spellcast.id)
    local costFatigue = I.SpellCasting.getCostFatigue(spellcast.id)
    local costHealth = I.SpellCasting.getCostHealth(spellcast.id)

    if costCharge and costCharge > 0 then
        if spellcast.item and costCharge <= Item.itemData(spellcast.item).enchantmentCharge then
            core.sendGlobalEvent('ModifyItemCharge', {amount = -costCharge, item = spellcast.item})
        else
            self:sendEvent('SpellcastFailed', {message = l10n'MagicInsufficientCharge', sound = I.SpellCasting.utils.getFailureSound(spellcast.id)})
            return false
        end
    end

    if costMagicka and costMagicka > 0 then
        local magicka = Actor.stats.dynamic.magicka(self)
        if costMagicka <= magicka.current then
            self:sendEvent('ModifyStat', {stat = 'magicka', amount = -costMagicka})
        else
            -- Note: This case does not play any sounds
            self:sendEvent('SpellcastFailed', {message = l10n'MagicInsufficientSpellPoints'})
            return false
        end
    end

    if costFatigue and costFatigue > 0 then
        self:sendEvent('ModifyStat', {stat = 'fatigue', amount = -costFatigue})
    end

    if costHealth and costHealth > 0 then
        self:sendEvent('ModifyStat', {stat = 'health', amount = costHealth})
    end

    return true
end

local function startSpell(spellcast)
    common.validateSpellcast(spellcast)
    if not applyPower(spellcast) then
        -- For some reason, a power already being used is the one condition where the rest is skipped entirely
        -- So we early out here
        return false
    end

    if spellcast.breakInvisibility then
        I.SpellCasting.breakInvisibility()
    end

    if not spellcast.godMode then
        spellcast.failed = not applyCosts(spellcast)
    end

    return true
end

local function valueOrDefaults(t1, defaults)
    local t2 = defaults
    for k, v in pairs(t1) do
        t2[k] = v
    end
    return t2
end

local function castSpell(options)
    if not I.ActorController.isReady() then
        error('Tried to cast a spell while actor was not ready')
    end
    common.validateSpellcast(options)

    local spellcast = valueOrDefaults(options, {
        breakInvisibility = true,
        caster = self.object,
        godMode = godMode(),
    })
    saveData.spellcast = spellcast

    if not spellcast.id then
        -- common.validateSpellcast() already checked that item is non-nil in this case
        spellcast.id = spellcast.item.recordId
    end

    local record, type = I.SpellCasting.utils.getMagicRecord(spellcast.id)
    if not record then
        error('Failed to find a magic record for "'..tostring(spellcast.id)..'"')
    end
    if type == I.SpellCasting.SPELL_TYPE.ESM3Enchant and not spellcast.item then
        print('Warning: Tried to cast enchanted item magic without an item')
        return
    end
    if type == I.SpellCasting.SPELL_TYPE.ESM3Spell or (type == I.SpellCasting.SPELL_TYPE.ESM3Enchant and common.settings.useMagicItemAnimation) then
        spellcast.animation = createAnimation(record)
    end

    spellcast.projectile = I.SpellCasting.utils.getProjectileParams(
        I.SpellCasting.utils.getEffectsByRange(record.effects, core.magic.RANGE.Target))

    if auxUtil.callEventHandlers(onSpellCastHandlers, spellcast) or not I.SpellCasting.startSpell(spellcast) then
        -- Spellcasting was stopped before any side effects were applied.
        -- exit and do nothing.
        saveData.spellcast = nil
        return
    end
    if spellcast.animation then
        self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.Lua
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
    releaseIfNotReleased(spellcast)
end

local function getAiCastPackageTarget()
    local target = I.AI.getActiveTarget('Cast')
    if not target then
        return I.AI.getTargets('Cast')[1]
    end
end

local function castSelected()
    local params = {}
    local spell = Actor.getSelectedSpell(self)
    if spell then
        params.id = spell.id
    else
        local item = Actor.getSelectedEnchantedItem(self)
        if item then
            params.item = item
        else
            -- Nothing to cast
            return
        end
    end
    I.SpellCasting.castSpell(params)
end

local function cancelSpellcast(spellcast)
    spellcast = spellcast or saveData.spellcast
    if spellcast then
        if spellcast.animation then
            animation.cancel(self, spellcast.animation.groupname)
        end
        if self.mechanics.upperBodyState == self.mechanics.UPPER_BODY_STATE.Lua then
            self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.WeaponEquipped
        end
        if isPlayer then
            I.ActorController.resetFirstPersonPitch()
        end
    end
    saveData.spellcast = nil
    saveData.releaseKey = nil
    saveData.releaseGroup = nil
end

local function completeSpell(spellcast)
    common.validateSpellcast(spellcast)
    releaseIfNotReleased(spellcast)
    cancelSpellcast(spellcast)
end

local function breakInvisibility()
    Actor.activeEffects(self):remove(core.magic.EFFECT_TYPE.Invisibility)
end

local function updateSpellcast()
    local spellcast = saveData.spellcast
    if spellcast then
        if spellcast.animation then
            self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.Lua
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
    if saveData.spellcast and saveData.releaseGroup then
        if saveData.releaseGroup == groupname and saveData.releaseKey == key then
            releaseIfNotReleased(saveData.spellcast)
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
        actorSpells:setCanUsePower(id, true)
    end
end

local function resetPowerUsed(id)
    if id then
        saveData.powerLastUsed[id] = nil
        actorSpells:setCanUsePower(id, true)
    else
        for id, _ in pairs(saveData.powerLastUsed) do
            actorSpells:setCanUsePower(id, true)
        end
        saveData.powerLastUsed = {}
    end
end

local spellcastingOverridden = false

local function spellcastAllowed()
    return not spellcastingOverridden and I.ActorController.isReady()
end

local function playCastingEffects(record, target)
    -- Vanilla uses the last magic effect in the list to texture the vfx.
    local effects = record.effects
    if #effects > 0 then
        local lastEffect = effects[#effects]
        local eventParams = {
            model = types.Static.record('VFX_Hands').model,
            options = {
                particleTextureOverride = lastEffect.effect.particle,
            },
        }
        local bones = {'Bip01 R Hand', 'Bip01 L Hand'}
        for _, bone in ipairs(bones) do
            if animation.hasBone(target, bone) then
                eventParams.options.boneName = bone
                target:sendEvent('AddVfx', eventParams)
            end
        end
    end
end

local function onUpdate()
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
    if saveData.spellcast and saveData.spellcast.animation then
        local anim = saveData.spellcast.animation
        if animation.isPlaying(self, anim.groupname) then
            saveData.animationState = {
                completion = animation.getCompletion(self, anim.groupname)
            }
        end
    end
    return saveData
end

local function onLoad(data)
    if data then
        saveData = data
        if not saveData.powerLastUsed then
            saveData.powerLastUsed = {}
        else
            for id, _ in pairs(saveData.powerLastUsed) do
                actorSpells:setCanUsePower(id, false)
            end
        end
        if saveData.animationState then
            local groupname = saveData.spellcast.animation.groupname
            local options = auxUtil.shallowCopy(saveData.spellcast.animation.options or {})
            options.startPoint = saveData.animationState.completion
            I.AnimationController.playBlendedAnimation(groupname, options)
            saveData.animationState = nil
            -- self.mechanics has not been initialized with actual values yet, so we cannot update upper body state here
        end
    end
end

local function onConsume(item)
    -- Cast using id instead of item since the item may be deleted now
    I.SpellCasting.castSpell{id = item.recordId, target = self.object, stackable = true}
end

local function markPowerUsed(id)
    if common.isPower(id) then
        saveData.powerLastUsed[id] = core.getGameTime()
        actorSpells:setCanUsePower(id, false)
    else
        print('Warning: Tried to set non-power '..tostring(id)..' as used')
    end
end


local interface = auxUtil.shallowCopy(I.SpellCasting)
interface.formulas = auxUtil.shallowCopy(I.SpellCasting.formulas)
interface.utils = auxUtil.shallowCopy(I.SpellCasting.utils)

interface.addOnSpellCastHandler = function(handler)
    onSpellCastHandlers[#onSpellCastHandlers+1] = handler
end
interface.breakInvisibility = breakInvisibility
interface.castSpell = castSpell
interface.castSelected = castSelected
interface.cancelSpellcast = cancelSpellcast
interface.setUsePowerInterval = function(interval) usePowerInterval = interval end
interface.resetPowerUsed = resetPowerUsed
interface.markPowerUsed = markPowerUsed
interface.overrideSpellcasting = function(v) spellcastingOverridden = v end
interface.getCostCharge = function(itemOrId, actor)
    return common.getCostCharge(itemOrId, actor or self)
end
interface.getCostMagicka = common.getCostMagicka
interface.getCostFatigue = function(id, actor)
    return common.getCostFatigue(id, actor or self)
end
interface.getCostHealth = function(_)
    return nil
end
interface.getChance = function(id, actor) return common.getChance(id, actor or self) end
interface.getSchool = function(id, actor)
    local record = I.SpellCasting.utils.getMagicRecord(id)
    local _, school = I.SpellCasting.formulas.calculateSpellBaseChanceAndSchool(record, actor or self)
    return school
end
interface.startSpell = startSpell
interface.releaseSpell = function(spellcast) common.releaseSpell(spellcast, spellcast.caster or self) end
interface.completeSpell = completeSpell
interface.inflict = common.inflict
interface.SPELL_TYPE = common.SPELL_TYPE

interface.formulas.calculateBaseEnchantmentCastCost = common.calculateBaseEnchantmentCastCost
interface.formulas.calculateBaseCastCost = common.calculateBaseCastCost
interface.formulas.calculateEffectCost = common.calculateEffectCost
interface.formulas.calculateIngredientSuccessChance = function(effect, actor)
    return common.calculateIngredientSuccessChance(effect, actor or self)
end
interface.formulas.calculateProjectileDiffuseColor = common.calculateProjectileDiffuseColor
interface.formulas.calculateProjectileSpeed = function(effects, actor)
    return common.calculateProjectileSpeed(effects, actor or self)
end
interface.formulas.calculateSpellBaseChanceAndSchool = function(spellRecord, actor)
    return common.calculateSpellBaseChanceAndSchool(spellRecord, actor or self)
end
interface.formulas.calculateSpellSuccessChance = function(spellRecord, actor)
    return common.calculateSpellSuccessChance(spellRecord, actor or self)
end
interface.formulas.calculateTotalEffectCost = common.calculateTotalEffectCost

interface.utils.filterByIndex = common.filterByIndex
interface.utils.getEffectsByRange = common.getEffectsByRange
interface.utils.getFailureSound = function(id, actor)
    return common.getFailureSound(id, actor or self)
end
interface.utils.getMagicRecord = common.getMagicRecord
interface.utils.playMagicEffects = common.playMagicEffects
interface.utils.isPower = common.isPower
interface.utils.playCastingEffects = function(id, actor)
    playCastingEffects(id, actor or self)
end
interface.utils.getProjectileParams = function(effects, actor)
    return common.getProjectileParams(effects, actor or self)
end

return {
    engineHandlers = {
        onUpdate = onUpdate,
        onLoad = onLoad,
        onSave = onSave,
        onConsume = onConsume,
    },
    interfaceName = 'SpellCasting',
    interface = interface,

    eventHandlers = {
        ApplyMagicEffects = onApplyMagicEffects,
        SpellcastFailed = onSpellcastFailed,
        SpellcastComplete = onSpellcastComplete,
        CastSpell = function(options)
            I.SpellCasting.castSpell(options)
        end,
    },
}
