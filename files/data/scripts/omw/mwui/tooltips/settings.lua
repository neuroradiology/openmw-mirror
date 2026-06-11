local I = require('openmw.interfaces')

local function registerPage()
    I.Settings.registerPage({
      key = 'OMWUI',
      l10n = 'OMWUI',
      name = 'UI',
      description = 'uiSettingsPageDescription',
    })

    -- TODO: Move this when the relevant setting has a proper home
    I.Settings.registerPage({
      key = 'OMWGameplay',
      l10n = 'OMWGameplay',
      name = 'Gameplay',
      description = 'gameplaySettingsPageDescription',
    })
end

local function registerGroups()
    local function boolSetting(key, default)
        return {
            key = key,
            renderer = 'checkbox',
            name = key,
            description = key..'Description',
            default = default,
        }
    end

    local function selectSetting(key, l10n, items)
        return {
            key = key,
            renderer = 'select',
            name = key,
            description = key .. 'Description',
            default = items[1],
            argument = {
                l10n = l10n,
                items = items
            }
        }
    end

    I.Settings.registerGroup({
        key = 'OMWUITooltips',
        page = 'OMWUI',
        l10n = 'OMWUI',
        name = 'tooltipSettings',
        permanentStorage = false,
        order = 0,
        settings = {
            selectSetting('showOwned', 'OMWUI', {
                'Off',
                'Tooltip',
                'Crosshair',
                'TooltipAndCrosshair',
            }),
        },
    })

    I.Settings.registerGroup({
        key = 'OMWGameplayRebalance',
        page = 'OMWGameplay',
        l10n = 'OMWGameplay',
        name = 'gameplayRebalanceSettings',
        permanentStorage = false,
        order = 0,
        settings = {
            boolSetting('rebalanceSoulGemValue', false),
        },
    })
end

return {
    registerPage = registerPage,
    registerGroups = registerGroups,
}