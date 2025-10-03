local ui = require("openmw.ui")
local aux_ui = require("openmw_aux.ui")
local I = require("openmw.interfaces")

local baseInterface = nil  -- will be assigned by `onInterfaceOverride`
local done = false

return {
    interfaceName = "DialogueController",
    interface = {
        version = 1,
        persuade = function(npc, type)
            ui.showMessage("You're trying to persuade " .. tostring(npc), {showInDialogue = false})
            baseInterface.persuade(npc, type)
        end
    },
    engineHandlers = {
        onInterfaceOverride = function(base) baseInterface = base end,
        onUpdate = function(dt)
            if done then return end
            local e = I.UI.getLuaWindow("PersuasionDialog")
            if e then
                local header = aux_ui.getNamedChild(e, "header")
                if header then
                    header.props.text = "Hello there"
                    aux_ui.deepUpdate(e)
                end
                done = true
            end
        end
    },
}