local I = require('openmw.interfaces')
local auxUtil = require('openmw_aux.util')

local interface = auxUtil.shallowCopy(I.MWUI)

interface.widgets = {}
require('scripts.omw.mwui.widgets.scroll')(interface.widgets)
require('scripts.omw.mwui.widgets.inventory')(interface.widgets)

interface.modals = {
    buttonsVertical = require('scripts.omw.mwui.modals.buttonsvertical'),
    itemSelection = require('scripts.omw.mwui.modals.itemselection'),
    spellSelection = require('scripts.omw.mwui.modals.spellselection'),
}

return {
    interfaceName = "MWUI",
    interface = interface,
}
