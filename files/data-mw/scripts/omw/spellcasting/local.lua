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
local auxUtil = require('openmw_aux.util')
local common = require('scripts.omw.spellcasting.common')
local Actor = types.Actor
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
local normalizeRaceSpeed = false
local function updateSettings()
    useMagicItemAnimation = settings.spellcasting:get('useMagicItemAnimation')
    normalizeRaceSpeed = settings.spellcasting:get('normalizeRaceSpeed')
end
settings.spellcasting:subscribe(async:callback(updateSettings))

local onSpellCastHandlers = {}
local saveData = {}

local function validateSpellcast(spellcast)
    if not spellcast then
        error('spellcast must not be nil')
    end
    if not spellcast.id and not spellcast.item then
        error('spellcast must have either a valid record ID or a valid item')
    end
end

local function onApplyMagicEffects(options)
    if Actor.isDead(self) then return end
    Actor.activeSpells(self):add(options)
    local effects = I.SpellCasting.utils.filterByIndex(I.SpellCasting.utils.getMagicRecord(options.id).effects, options.effects)
    I.SpellCasting.utils.playMagicEffects(self, 'hit', effects)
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

local function rollChance(spellcast)
    local chance = I.SpellCasting.getChance(spellcast.id)
    if chance then
        return math.random(0, 99) < chance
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
    validateSpellcast(spellcast)
    if not applyPower(spellcast) then
        -- For some reason, a power already being used is the one condition where the rest is skipped entirely
        -- So we early out here
        return false
    end

    self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.Lua

    if spellcast.breakInvisibility then
        I.SpellCasting.breakInvisibility()
    end

    if not spellcast.godMode then
        spellcast.failed = not applyCosts(spellcast)
    end

    return true
end

local function touchExplodePosition(target)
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
    util.vector3(target.position.x, target.position.y, target.position.z + targetHeight * 0.7)
end

local function releaseSpell(spellcast)
    validateSpellcast(spellcast)
    spellcast.released = true

    if not spellcast.failed and not spellcast.godMode then
        if not rollChance(spellcast) then
            spellcast.failed = true
            self:sendEvent('SpellcastFailed', {
                message = '#{sMagicSkillFail}',
                sound = I.SpellCasting.utils.getFailureSound(spellcast.id),
                spellcast = spellcast,
            })
        end
    end

    if not spellcast.failed then
        local record = I.SpellCasting.utils.getMagicRecord(spellcast.id)
        if common.hasEffectRange(record.effects, core.magic.RANGE.Self) then
            I.SpellCasting.inflict(spellcast, self, core.magic.RANGE.Self)
            if common.hasAoe(record.effects, core.magic.RANGE.Self) then
                core.sendGlobalEvent('ExplodeSpell', {
                    spellcast = spellcast,
                    options = {
                        range = core.magic.RANGE.Self,
                        position = self.position,
                    }
                })
            end
        end

        local target = spellcast.target
        if not target then
            target = I.ActorController.getTouchTarget()
        end
        if target and common.hasEffectRange(record.effects, core.magic.RANGE.Touch) then
            local hitPos = touchExplodePosition(target)
            I.SpellCasting.inflict(spellcast, target, core.magic.RANGE.Touch)
            if common.hasAoe(record.effects, core.magic.RANGE.Touch) then
                spellcast.ignore = spellcast.ignore or {}
                spellcast.ignore[#spellcast.ignore+1] = target
                core.sendGlobalEvent('ExplodeSpell', {
                    spellcast = spellcast,
                    options = {
                        range = core.magic.RANGE.Touch,
                        position = hitPos,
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
                target = target,
            })
        end
    end
end

local function valueOr(v1, v2)
    if v1 == nil then
        return v2
    else
        return v1
    end
end


local function valueOrDefaults(t1, defaults)
    local t2 = {}
    for k, v in pairs(t1) do
        t2[k] = valueOr(v, defaults[k])
    end
    return t2
end

local function castSpell(options)
    if not I.ActorController.isReady() then
        return
    end
    validateSpellcast(options)

    local spellcast = valueOrDefaults(options, {
        breakInvisibility = true,
        caster = self.object,
        godMode = godMode(),
    })
    saveData.spellcast = spellcast

    if not spellcast.id then
        -- validateSpellcast() already checked that item is non-nil in this case
        spellcast.id = spellcast.item.recordId
    end

    local record, type = I.SpellCasting.utils.getMagicRecord(spellcast.id)
    if not record then
        error('Failed to find a magic record for "'..tostring(spellcast.id)..'"')
    end
    if type ~= I.SpellCasting.SPELL_TYPE.ESM3Spell and not spellcast.item then
        print('Warning: Tried to cast item magic without an item')
        return
    end

    if type == I.SpellCasting.SPELL_TYPE.ESM3Spell or (type == I.SpellCasting.SPELL_TYPE.ESM3Enchant and useMagicItemAnimation) then
        spellcast.animation = createAnimation(record)
    end

    spellcast.projectile = I.SpellCasting.utils.getProjectileParams(
        I.SpellCasting.utils.getEffectsByRange(record.effects, core.magic.RANGE.Target))
    spellcast.breakInvisibility = true
    spellcast.caster = self
    spellcast.godMode = spellcast.godMode or godMode()

    if auxUtil.callEventHandlers(onSpellCastHandlers, spellcast) or not I.SpellCasting.startSpell(spellcast) then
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
    if self.mechanics.castingScriptedSpell then
        -- Scripted spells never fail and do not provide XP
        params.godMode = true
        params.noSkill = true

        if not isPlayer then
            params.target = getAiCastPackageTarget()
        end

        self.mechanics.castingScriptedSpell = false
    end
    I.SpellCasting.castSpell(params)
end

local function cancelSpellcast(spellcast)
    spellcast = spellcast or saveData.spellcast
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
    validateSpellcast(spellcast)
    if not spellcast then
        print('Warning: Unexpected call to completeSpell()')
        return
    end
    releaseIfNotReleased(spellcast)
    cancelSpellcast(spellcast)
end

local function breakInvisibility()
    Actor.activeEffects(self):remove(core.magic.EFFECT_TYPE.Invisibility)
end

local function updateSpellcast()
    local spellcast = saveData.spellcast
    if spellcast then
        self.mechanics.upperBodyState = self.mechanics.UPPER_BODY_STATE.Lua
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

local function initialize()
    updateSettings()
end

local function onInit()
    initialize()
end

local function onLoad(data)
    initialize()
    if data then
        saveData = data
        if not saveData.powerLastUsed then
            saveData.powerLastUsed = {}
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
interface.canUsePower = function(id) return saveData.powerLastUsed[id] == nil end
interface.setUsePowerInterval = function(interval) usePowerInterval = interval end
interface.resetPowerUsed = resetPowerUsed
interface.usePower = function(id) saveData.powerLastUsed[id] = core.getGameTime() end
interface.overrideSpellcasting = function(v) spellcastingOverridden = v end
interface.getCostCharge = function(itemOrId, actor)
    return common.getCostCharge(itemOrIdAsId(itemOrId), actor or self)
end
interface.getCostMagicka = common.getCostMagicka
interface.getCostFatigue = function(id, actor)
    return common.getCostFatigue(id, actor or self)
end
interface.getCostItem = common.getCostItem
interface.getCostHealth = function(_)
    return nil
end
interface.getItemCharge = common.getItemCharge
interface.getChance = function(id, actor) return common.getChance(id, actor or self) end
interface.getSchool = function(id, actor)
    local record = I.SpellCasting.utils.getMagicRecord(id)
    local _, school = I.SpellCasting.formulas.calculateSpellBaseChanceAndSchool(record, actor or self)
    return school
end
interface.startSpell = startSpell
interface.releaseSpell = releaseSpell
interface.completeSpell = completeSpell
interface.inflict = common.inflict
interface.SPELL_TYPE = common.SPELL_TYPE

interface.formulas.calculateBaseEnchantmentCastCost = common.calculateBaseEnchantmentCastCost
interface.formulas.calculateBaseCastCost = common.calculateBaseCastCost
interface.formulas.calculateEffectCost = common.calculateEffectCost
interface.formulas.calculateProjectileDiffuseColour = common.calculateProjectileDiffuseColour
interface.formulas.calculateProjectileSpeed = function(effects, actor)
    return common.calculateProjectileSpeed(effects, actor or self, false)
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
    common.playCastingEffects(id, actor or self)
end
interface.utils.getProjectileParams = common.getProjectileParams


return {
    engineHandlers = {
        onUpdate = onUpdate,
        onInit = onInit,
        onLoad = onLoad,
        onSave = onSave,
    },
    interfaceName = 'SpellCasting',
    interface = interface,

    eventHandlers = {
        ApplyMagicEffects = onApplyMagicEffects,
        SpellcastFailed = onSpellcastFailed,
        SpellcastComplete = onSpellcastComplete,
    },
}
