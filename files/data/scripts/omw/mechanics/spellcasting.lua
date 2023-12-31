local self = require('openmw.self')
local async = require('openmw.async')
local types = require('openmw.types')
local util = require('openmw.util')
local core = require('openmw.core')
local animation = require('openmw.animation')
local common = require('scripts.omw.mechanics.common')
local I = require('openmw.interfaces')
local Actor = types.Actor
local Potion = types.Potion
local Ingredient = types.Ingredient
local Item = types.Item
local isPlayer = types.Player.objectIsInstance(self)

local ui = nil
if isPlayer then
    ui = require('openmw.ui')
end

local settings = require('scripts.omw.mechanics.settings')
local useMagicItemAnimation = false
local function updateSettings()
    useMagicItemAnimation = settings.spellcasting:get('useMagicItemAnimation')
end
settings.spellcasting:subscribe(async:callback(updateSettings))

local onSpellCastHandlers = {}
local saveData = {}

local function onApplyMagicEffects(data)
    if Actor.isDead(self) then return end

    local spell = I.Classes.load(data.spell)
    spell:applyEffects(self, data)
    spell:playMagicEffects(self, 'hit', data.effects)
end

local function onSpellcastComplete(data)
    if I.SkillProgression and not data.failed then
        local spell = I.Classes.load(data.spell)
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

local function castSpell(spell)
    if not I.ActorController.isReady() then
        return nil
    end

    local cast = I.Classes.get('Spellcast'):create(self, spell)
    local spell = cast.spell
    if spell.spellType == 'ESM3_Spell' or (spell.spellType == 'ESM3_Enchant' and useMagicItemAnimation) then
        cast:enableAnimation()
    end

    cast.godMode = I.ActorController.isGodMode()
    self.mechanics.castingScriptedSpell = false

    -- TODO: Maybe replace this handler with ActorController onPlayActionHandlers ?
    if common.callHandlers(onSpellCastHandlers, cast) then
        I.ActorController.playAction(cast)
    end

    return cast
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
        -- @return openmw.Classes#Spellcast The #Spellcast object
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

        --- Explode a spell at the given position. If called from a local script, this sends a 'ExplodeSpell' event to global.
        -- @function [parent=#SpellCasting] explode
        -- @param openmw.Classes#Spell The spell to explode
        -- @param #table options parameters. Must containe the following values:
        --
        --  * 'position' - Where to explode the spell
        --
        -- And any of the following optional parameters
        --
        --  * 'range' - Only explode effects matching this range
        --  * 'effects' - Only explode this subset of effects
        --  * 'caster' - @{openmw.types#Actor}, identifies the caster.
        --  * 'ignore' - #list<@{openmw.types#Actor}>, list of actors that will not be affected by the spell.
        explode = explode,

        --- When set to true, spell casting controls will not be processed and are free to be handled by another script.
        -- If you want to override the controls themselves, consider using the [Controls](interface_controls.html) interface instead.
        -- @function [parent=#SpellCasting] spellcastingOverridden
        -- @param #boolean value
        overrideSpellcasting = function(v) spellcastingOverridden = v end,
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
