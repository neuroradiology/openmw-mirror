local core = require 'openmw.core'
local I = require 'openmw.interfaces'
local L = core.l10n('OMWGameSettings')

local fEndFatigueMult = core.getGMST('fEndFatigueMult')
local fFatigueReturnBase = core.getGMST('fFatigueReturnBase')
local fFatigueReturnMult = core.getGMST('fFatigueReturnMult')
local fRestMagicMult = core.getGMST('fRestMagicMult')

I.Settings.registerGroup {
    key = 'SettingsGlobalOMWDynamicStats',
    page = 'SettingsOMWGameSettings',
    l10n = 'OMWGameSettings',
    name = 'OMWDynamicStatGroupName',
    description = 'OMWDynamicStatGroupDesc',
    permanentStorage = true,
    settings = {
        {
            key = 'fEndFatigueMult',
            renderer = 'number',
            name = 'EnduranceFatigueMultName',
            argument = { integer = false, max = 1000.0, min = 0.0 },
            description = L('EnduranceFatigueMultDesc', { value = fEndFatigueMult }),
            default = fEndFatigueMult,
        },
        {
            key = 'fFatigueReturnBase',
            renderer = 'number',
            name = 'FatigueReturnBaseName',
            argument = { integer = false, max = 1000.0, min = 0.0 },
            description = L('FatigueReturnBaseDesc', { value = fFatigueReturnBase }),
            default = fFatigueReturnBase,
        },
        {
            key = 'fFatigueReturnMult',
            renderer = 'number',
            name = 'FatigueReturnMultName',
            argument = { integer = false, max = 1000.0, min = 0.0 },
            description = L('FatigueReturnMultDesc', { value = fFatigueReturnMult }),
            default = fFatigueReturnMult,
        },
        {
            key = 'fRestMagicMult',
            renderer = 'number',
            name = 'RestMagicMultName',
            argument = { integer = false, max = 1000.0, min = 0.0 },
            description = L('RestMagicMultDesc', { value = fRestMagicMult }),
            default = fRestMagicMult,
        },
    },
}
