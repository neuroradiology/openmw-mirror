local types = require('openmw.types')
local animation = require('openmw.animation')
local Lockable = types.Lockable
local I = require('openmw.interfaces')
local util = require('openmw.util')
local core = require('openmw.core')
local self = require('openmw.self')
local common = require('scripts.omw.spellcasting.common')

local function onApplyMagicEffects(data)
    -- Non-actors do not have an active spell store so we have to manually
    -- apply the effects of open/lock spells here.
    local spell = data.spell
    local target = self

    local effects = common.getEffects(spell.id, data.effectsFilter)

    -- Lockables are only affected by Lock/Unlock spells
    local playEffects = {}
    for _, effect in pairs(effects) do
        if effect.id == core.magic.EFFECT_TYPE.Lock then
            local magnitude = util.randIntUniformClosed(effect.magnitudeMin, effect.magnitudeMax)
            local lockLevel = Lockable.getLockLevel(self)
            if magnitude >= lockLevel or not Lockable.isLocked(self) then
                playEffects[#playEffects + 1] = effect
                core.sendGlobalEvent('Lock', {target = self, magnitude = magnitude})
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock', position = self.position})
                if data.caster then
                    data.caster:sendEvent('ShowMessage', { message = '#{sMagicLockSuccess}' })
                end
            end
        end
        if effect.id == core.magic.EFFECT_TYPE.Open and Lockable.isLocked(self) then
            local magnitude = util.randIntUniformClosed(effect.magnitudeMin, effect.magnitudeMax)
            local lockLevel = Lockable.getLockLevel(self)
            if magnitude >= lockLevel then
                playEffects[#playEffects + 1] = effect
                core.sendGlobalEvent('Unlock', {target = self})
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock', position = self.position})
                if data.caster then
                    data.caster:sendEvent('ShowMessage', { message = '#{sMagicOpenSuccess}' })
                end
            else
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock Fail', position = self.position})
            end
        end
    end

    for _, effect in pairs(playEffects) do
        local mgef = core.magic.effects.records[effect.id]
        animation.addGlow(self, {color = mgef.color, duration = 1.5})
    end

    if #playEffects > 0 then
        common.playEffects(self, 'hit', playEffects, false)
    end
end

return {
    eventHandlers = {
        ApplyMagicEffects =  onApplyMagicEffects,
        AddGlow = function(options) animation.addGlow(self, options) end,
    },
}
