local types = require('openmw.types')
local animation = require('openmw.animation')
local Lockable = types.Lockable
local I = require('openmw.interfaces')
local util = require('openmw.util')
local core = require('openmw.core')
local self = require('openmw.self')
local common = require('scripts.omw.spellcasting.common')

local function onApplyMagicEffects(options)
    -- Non-actors do not have an active spell store so we have to manually
    -- apply the effects of open/lock spells here.
    local effects = common.getMagicRecord(options.id).effects

    -- Lockables are only affected by Lock/Unlock spells
    -- Lock state from global scripts, so we need to use events to affect lock state.
    -- This gives a 1 frame delay, so to keep track of the current lock state we have to track it locally
    local lockLevel = Lockable.getLockLevel(self)
    local isLocked = Lockable.isLocked(self)
    local playEffects = {}
    for _, effect in ipairs(effects) do
        if effect.id == core.magic.EFFECT_TYPE.Lock then
            playEffects[#playEffects + 1] = effect
            local magnitude = math.random(effect.magnitudeMin, effect.magnitudeMax)
            if magnitude >= lockLevel or not isLocked then
                lockLevel = magnitude
                isLocked = true
                core.sendGlobalEvent('Lock', {target = self, magnitude = magnitude})
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock', position = self.position})
                if options.caster then
                    options.caster:sendEvent('ShowMessage', { message = '#{sMagicLockSuccess}' })
                end
            end
        end
        if effect.id == core.magic.EFFECT_TYPE.Open then
            playEffects[#playEffects + 1] = effect
            local magnitude = math.random(effect.magnitudeMin, effect.magnitudeMax)
            if magnitude >= lockLevel then
                lockLevel = 0
                isLocked = false
                core.sendGlobalEvent('Unlock', {target = self})
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock', position = self.position})
                if options.caster then
                    options.caster:sendEvent('ShowMessage', { message = '#{sMagicOpenSuccess}' })
                end
            else
                core.sendGlobalEvent('PlaySound3d', {sound = 'Open Lock Fail', position = self.position})
            end
            -- TODO: Crimes
        end
    end

    for _, effect in pairs(playEffects) do
        local mgef = core.magic.effects.records[effect.id]
        animation.addGlow(self, {color = mgef.color, duration = 1.5})
    end

    if #playEffects > 0 then
        common.playMagicEffects(self, 'hit', playEffects)
    end
end

return {
    eventHandlers = {
        ApplyMagicEffects =  onApplyMagicEffects,
        AddGlow = function(options) animation.addGlow(self, options) end,
    },
}
