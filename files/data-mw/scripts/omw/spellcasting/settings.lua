local I = require('openmw.interfaces')
local spellcastingGroup = 'OMWSpellcastingGroup'

-- Our settings affect mechanics, and should therefore be global.
-- But global scripts cannot register pages. So we have to split this script
-- between a GLOBAL and a MENU script.
local function registerPage()
    I.Settings.registerPage({
      key = 'OMWSpellcasting',
      l10n = 'OMWSpellcasting',
      name = 'Spellcasting',
      description = 'spellcastingSettingsPageDescription',
    })
end

local function boolSetting(prefix, key, default)
    return {
        key = key,
        renderer = 'checkbox',
        name = prefix..key,
        description = prefix..key..'Description',
        default = default,
    }
end

local function registerGroup()
    I.Settings.registerGroup({
        key = spellcastingGroup,
        page = 'OMWSpellcasting',
        l10n = 'OMWSpellcasting',
        name = 'spellcastingSettings',
        permanentStorage = false,
        settings = {
            boolSetting('', 'useMagicItemAnimation', false),
            boolSetting('', 'areaEffectsHitCaster', false),
            boolSetting('', 'normalizeRaceSpeed', false),
        },
    })
end

return {
    registerPage = registerPage,
    registerGroup = registerGroup,
}