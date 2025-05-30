local self = require('openmw.self')
local async = require('openmw.async')
local types = require('openmw.types')
local util = require('openmw.util')
local core = require('openmw.core')
local animation = require('openmw.animation')
local I = require('openmw.interfaces')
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

local function onApplyMagicEffects(data)
    if Actor.isDead(self) then return end

    local spell = I.Classes.Spell:load(data.spell)
    local options = {
        id = spell.id,
        name = spell.name,
        item = spell.item,
        stackable = spell.stackable,
    }
    for k, v in pairs(data.options) do
        options[k] = v
    end
    Actor.activeSpells(self):add(options)

    local effects = spell:getEffects(options.effectsFilter)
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
        local spell = I.Classes.Spell:load(data.spell)
        if spell.spellType == 'ESM3_Spell' then
            I.SkillProgression.skillUsed(spell:getSchool(self), {useType = I.SkillProgression.SKILL_USE_TYPES.Spellcast_Success})
        elseif spell.spellType == 'ESM3_Enchant' then
            I.SkillProgression.skillUsed('enchant', {useType = I.SkillProgression.SKILL_USE_TYPES.Enchant_UseMagicItem})
        elseif spell.spellType == 'ESM3_Ingredient' then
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

local function castSpell(spell)
    if not I.ActorController.isReady() then
        return nil
    end

    local cast = I.Classes.Spellcast:create(spell)
    local spell = cast.spell
    if spell.spellType == 'ESM3_Spell' or (spell.spellType == 'ESM3_Enchant' and useMagicItemAnimation) then
        cast:enableAnimation()
    end

    cast.godMode = godMode()
    self.mechanics.castingScriptedSpell = false

    -- TODO: Maybe replace this handler with ActorController onPlayActionHandlers ?
    if onSpellCast(cast) then
        I.ActorController.playAction(cast)
    end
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

    --- Basic spell casting interface
    -- @module SpellCasting
    -- @usage require('openmw.interfaces').SpellCasting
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
        -- Can also be invoked using the PlayMagicEffects event
        -- @function [parent=#SpellCasting] playMagicEffects
        -- @param #string type What type of effect to play. Must be one of 'hit' or 'cast'.
        -- @param #any effects list of @{openmw.core#MagicEffectWithParams} List of spell effects to play. FIXME: #list<openmw.core#MagicEffectWithParams> is being rejected as type here by lua docs, why?
        playMagicEffects = playMagicEffects,
    },

    eventHandlers = {
        PlayMagicEffects = function(data)
            local spell = I.Classes.Spell:load(data.spell)
            local effects = spell:getEffects(data.effects)
            I.SpellCasting.playMagicEffects(data.type, effects)
        end,
        ApplyMagicEffects = onApplyMagicEffects,
        SpellcastFailed = onSpellcastFailed,
        SpellcastComplete = onSpellcastComplete,
        BreakInvisibility = function(data)
            Actor.activeEffects(self):remove(core.magic.EFFECT_TYPE.Invisibility)
        end,
    },
}
