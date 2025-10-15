local I = require('openmw.interfaces')
local ui = require('openmw.ui')
local async = require("openmw.async")
local common = require("scripts.omw.mwgui.common")


local constants = require('scripts.omw.mwui.constants')

local buttons = {}
function buttons.SandTextButton(str, args)
    local template = nil
    local hasFocus = nil

    local text = ui.create {
        type = ui.TYPE.Text,
        template = I.MWUI.templates.textNormal,
        name = args.name,
        props = {
            text = str,
            textSize = 18,
        },
        events = {
            --mouseClick = args.onClick,
        }
    }

    local onClick = args.onClick
    if args.disabled then
        text.layout.props.textColor = constants.fontColorDisabled
        onClick = nil
    end

    local toggleFocus = function(focus)
        return function()
            if focus then
                --print("focusing")
                text.layout.template = I.MWUI.templates.textHeader
                hasFocus = true
            else
                --print("unfocusing")
                text.layout.template = I.MWUI.templates.textNormal
                hasFocus = false
            end

            text:update()
        end
    end

    text.layout.events.focusGain = async:callback(toggleFocus(true))
    text.layout.events.focusLoss = async:callback(toggleFocus(false))

    return {
        type = ui.TYPE.Container,
        template = template,
        content = ui.content {text},
        events = {
            mouseClick = onClick,
            keyPress = async:callback(function(ev)
                if hasFocus and ev.code == input.KEY.Enter then args.onClick() end
                return true
            end)
        }
    }
end

function buttons.MWButton(str, args)
    return ({
        type = ui.TYPE.Container,
        template = I.MWUI.templates.buttonBox,
        content = ui.content {  common.Padding(buttons.SandTextButton(str, args)) }
    })
end

return buttons