local storage = require('openmw.storage')
local async = require('openmw.async')
local I = require('openmw.interfaces')

local spellcastingGroup = 'SettingsOMWSpellcasting'

if I.Settings then
    if(I.Settings.registerPage) then
        I.Settings.registerPage({
          key = 'OMWSpellcasting',
          l10n = 'OMWSpellcasting',
          name = 'Spellcasting',
          description = 'spellcastingSettingsPageDescription',
        })
    else 
        local function boolSetting(prefix, key, default)
            -- it's the player script, register page
            return {
                key = key,
                renderer = 'checkbox',
                name = prefix..key,
                description = prefix..key..'Description',
                default = default,
            }
        end

        local function floatSetting(prefix, key, default)
            -- it's the global script, register the actual settings
            return {
                key = key,
                renderer = 'number',
                name = prefix..key,
                description = prefix..key..'Description',
                default = default,
            }
        end

        I.Settings.registerGroup({
            key = spellcastingGroup,
            page = 'OMWSpellcasting',
            l10n = 'OMWSpellcasting',
            name = 'spellcastingSettings',
            permanentStorage = true,
            order = 0,
            settings = {
                boolSetting('', 'useMagicItemAnimation', false),
                boolSetting('', 'areaEffectsHitCaster', false),
                boolSetting('', 'normalizeRaceSpeed', false),
            },
        })
    end
end

local settings = {
    spellcasting = storage.globalSection(spellcastingGroup),
}

return settings
