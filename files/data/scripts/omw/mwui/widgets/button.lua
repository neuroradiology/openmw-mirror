local async = require('openmw.async')
local ambient = require('openmw.ambient')
local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local utils = require('scripts.omw.mwui.util.utils')
local constants = require('scripts.omw.mwui.constants')
local I = require('openmw.interfaces')
local textTemplate = I.MWUI.templates.textNormal

local paddingTemplate = {
        type = ui.TYPE.Container,
        content = ui.content {
            {
                props = {
                    size = util.vector2(12, 1),
                },
            },
            {
                external = { slot = true },
                props = {
                    position = util.vector2(12, 1),
                    relativeSize = util.vector2(1, 1),
                },
            },
            {
                props = {
                    position = util.vector2(12, 1),
                    relativePosition = util.vector2(1, 1),
                    size = util.vector2(12, 1),
                },
            },
        }
    }

local function buttonPress(layout, press)
    layout.userData.pressed = press
    layout.userData:update()
end

local function buttonFocus(layout, focus)
    layout.userData.focused = focus
    layout.userData:update()
end

local buttonEvents = {
    mousePress = async:callback(function(_, layout)
        buttonPress(layout, true)
        ambient.playSound('menu click')
    end),
    mouseRelease = async:callback(function(_, layout)
        buttonPress(layout, false)
        layout.userData:clicked()
    end),
    focusGain = async:callback(function(_, layout)
        buttonFocus(layout, true)
        return true
    end),
    focusLoss = async:callback(function(_, layout)
        buttonFocus(layout, false)
        return true
    end),
}

local button = utils.defineWidget{
    baseType = ui.TYPE.Container,
    props = {
        'borderless',
        'textColor',
        'textColorOver',
        'textColorPressed',
        'text',
        'textSize',
        'textShadow',
        'textShadowColor',
    },
    update = function(widget)
        local props = widget.props or {}
        local textProps = widget.textContent[1].props
        textProps.text = props.text
        textProps.textColor = widget:color()
        textProps.textSize = props.textSize
        textProps.textShadow = props.textShadow
        textProps.textShadowColor = props.textShadowColor
        if props.borderless then
            widget.buttonContent[1].content = widget.textContent
        else
            widget.buttonContent[1].content = ui.content{{
                template = widget.template or I.MWUI.templates.button,
                content = ui.content{{
                    template = paddingTemplate,
                    content = widget.textContent
                }},
            }}
        end
    end,
    init = function(widget)

        function widget:color()
            local props = self.props or {}
            if self.pressed then
                return props.textColorPressed or constants.normalColorPressed
            elseif self.focused then
                return props.textColorOver or constants.normalColorOver
            end
            return props.textColor or constants.normalColor
        end

        function widget:clicked()
            if self.events and self.events.buttonCallback then
                self.events.buttonCallback(nil, self.element.layout)
            end
        end

        widget.textContent = ui.content{{
            name = 'text',
            type = ui.TYPE.Text,
            template = textTemplate,
            props = {}
        }}

        -- Add a redundant container layout so we can manipulate userData and events
        -- without colliding with input userData/events. Important for thumbnails.
        widget.buttonContent = ui.content{{
            name = 'button',
            type = ui.TYPE.Container,
            content = widget.textContent,
            userData = widget,
            events = buttonEvents
        }}
        widget.element.layout.content = widget.buttonContent
    end,
    destroy = function(widget)
        -- Break circular reference to let GC do its work
        widget.element.layout.content[1].userData = nil
        auxUi.destroyRecursively(widget.element)
    end
}

return function(widgets)
    widgets.button = button
end

