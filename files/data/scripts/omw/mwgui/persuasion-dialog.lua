local ui = require('openmw.ui')
local util = require('openmw.util')
local I = require('openmw.interfaces')
local auxUi = require('openmw_aux.ui')
local types = require('openmw.types')
local core = require("openmw.core")
local async = require("openmw.async")
local input = require("openmw.input")
local sself = require("openmw.self")
local buttons = require("scripts.omw.mwgui.buttons")
local common = require("scripts.omw.mwgui.common")

local PersuasionModal = { version = 1 }
function PersuasionModal:header(text)
        return {
            name = "header",
            type = ui.TYPE.Text,
            template = I.MWUI.templates.textHeader,
            props = {
                text = text,
                autoSize = false,
                textSize = 18,
                textAlignH = ui.ALIGNMENT.Center,
                textAlignV = ui.ALIGNMENT.Center,
                size = util.vector2(220, 24)
            }
        }
end

function PersuasionModal:action(npc, persuasionType, args)
    local modal = self
    local clickHandler = function ()
        local player = sself
        return async:callback(function()
            I.DialogueController.persuade(npc, persuasionType)
            auxUi.deepDestroy(modal:element())
            player:sendEvent("PersuasionFinished")
        end)
    end

    return buttons.SandTextButton(args.text, { onClick = clickHandler(persuasionType), disabled = args.disabled })
end

function PersuasionModal:actionList(npc, playerGold)
    print(tostring(playerGold))
    local PersuasionType = I.DialogueController.PersuasionType

    local buttonsInfo = {}
    buttonsInfo[PersuasionType.PT_Admire] = { text = core.getGMST("sAdmire") }
    buttonsInfo[PersuasionType.PT_Intimidate] = { text = core.getGMST("sIntimidate") }
    buttonsInfo[PersuasionType.PT_Taunt] = { text = core.getGMST("sTaunt") }
    buttonsInfo[PersuasionType.PT_Bribe10] = { text = core.getGMST("sBribe 10 Gold"), disabled = playerGold < 10 }
    buttonsInfo[PersuasionType.PT_Bribe100] = { text = core.getGMST("sBribe 100 Gold"), disabled = playerGold < 100 }
    buttonsInfo[PersuasionType.PT_Bribe1000] = { text = core.getGMST("sBribe 1000 Gold"), disabled = playerGold < 1000 }

    local buttonsList = {}
    for key, args in pairs(buttonsInfo) do
        table.insert(buttonsList, self:action(npc, key, args))
    end

    local main = {
        type = ui.TYPE.Container,
        name = "ActionsBox",
        props = {
            size = util.vector2(196, 120)
        },
        template = I.MWUI.templates.boxTransparent,
        content = ui.content({common.Column(buttonsList, { size = util.vector2(196, 120) })})
    }

    return main
end

function PersuasionModal:cancelButton(text)
    return buttons.MWButton(text, {
        onClick = async:callback(function() auxUi.deepDestroy(self:element()) end),
        name= "CancelButton"
    })
end

function PersuasionModal:footer(playerGold)
    local goldAmount = ui.create({
        type = ui.TYPE.Text,
        template = I.MWUI.templates.textNormal,
        name = "GoldAmount",
        props = {
            text = core.getGMST("sGold") .. ": " .. playerGold,
            --autoSize = true,
            textSize = 18,
            textAlignH = ui.ALIGNMENT.Start,
            textAlignV = ui.ALIGNMENT.Center,
            size = util.vector2(102, 24)
        },
        external = {
            grow = 2 --flex grow doesn't work :(
        }
    })

    --what about value="#{Interface:Cancel}" ?
    local cancelButton = self:cancelButton(core.getGMST("sCancel"))

    local spacer = {
        type = ui.TYPE.Widget,
        props = {
            size = util.vector2(10, 0),
        },
        external = {
            grow = 1 --flex grow doesn't work :(
        }
    }
    return common.Row({ goldAmount, spacer, cancelButton }, { size = util.vector2(102, 24), arrange = ui.ALIGNMENT.Center})
end

function PersuasionModal:create(npc, playerGold)
    local header = self:header(core.getGMST("sPersuasionMenuTitle"))
    local main = self:actionList(npc, playerGold)
    local footer = self:footer(playerGold)
    local outer = {
        layer = 'Modal',
        type = ui.TYPE.Container,
        name = "_Main",
        props = {
            relativePosition = util.vector2(0.5, 0.5),
            anchor = util.vector2(0.5, 0.5),
            size = util.vector2(220, 194),
        },
        template = I.MWUI.templates.boxTransparentThick,
        content = ui.content({ common.Column({header, main, footer}, { size = util.vector2(220, 200), arrange = ui.ALIGNMENT.Center, }) })
    }

    return outer
end

local getPlayerGold = function(player)
    local inventory = types.Actor.inventory(player)
    local playerGold = inventory:countOf("gold_001")
    return playerGold
end

function PersuasionModal:open(player, npc)
    local modal = PersuasionModal:create(npc, getPlayerGold(player))

    local window = {
        layer = 'Windows',
        type = ui.TYPE.Window,
        props = {
            size = ui.layers[1].size,
            autoSize = false,
            --relativePosition = util.vector2(0.5, 0.5),
            --needFocus = true,
            --propagateEvents = false
        },
        events = {
            keyPress = async:callback(function(ev)
                if ev.code == input.KEY.Escape then
                    auxUi.deepDestroy(PersuasionModal:element())
                    return false
                end
                return true
            end)
        },
        content = ui.content {modal}
    }
    local element = ui.create(window)
    function PersuasionModal:element() return element end

    --need to focus something in the modal to at least grab keyboard focus away from underlying dialogue window
    --proper focus support for Lua widgets is tied to WindowManager::addCurrentModal and KeyboardNavigation
    element:focus()
    --local b = auxUi.getNamedChild(element, "AdmireButton")
    --b:focus()

    return element
end

local PersuasionDialog = {
    interfaceName = "PersuasionDialog",
    interface = PersuasionModal
}

return PersuasionDialog
