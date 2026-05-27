local I = require('openmw.interfaces')
local auxUtil = require('openmw_aux.util')

local interface = auxUtil.shallowCopy(I.MWUI)

interface.widgets = {}
require('scripts.omw.mwui.widgets.button')(interface.widgets)
require('scripts.omw.mwui.widgets.grid')(interface.widgets)
require('scripts.omw.mwui.widgets.framedIcon')(interface.widgets)
require('scripts.omw.mwui.widgets.inventory')(interface.widgets)
require('scripts.omw.mwui.widgets.scroll')(interface.widgets)
require('scripts.omw.mwui.widgets.spellselect')(interface.widgets)

interface.modals = {
    buttonsVertical = require('scripts.omw.mwui.modals.buttonsvertical'),
    itemSelect = require('scripts.omw.mwui.modals.itemselect'),
    spellSelect = require('scripts.omw.mwui.modals.spellselect'),
}

return {
    interfaceName = "MWUI",
    interface = interface,
}
