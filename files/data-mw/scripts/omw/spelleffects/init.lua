local I = require('openmw.interfaces')
local auxUtil = require('openmw_aux.util')
local defaults = require('scripts.omw.spelleffects.defaults')

require('scripts.omw.spelleffects.handlers.dynamic_stats')

local interface = auxUtil.shallowCopy(I.SpellEffects)
for k, v in pairs(defaults) do
    interface[k] = v
end

return {
    interfaceName = 'SpellEffects',
    interface = interface,
}
