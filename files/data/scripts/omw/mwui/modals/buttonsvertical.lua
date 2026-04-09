local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local async = require('openmw.async')

local modalId = 'ButtonsVertical'

-- A dialogue with a list of options arranged as a vertical list of buttons
--
return function(options)
    local cb = options.cb
    if not cb then
        error('cb must be set in order to communicate the result!')
    end

    -- Defaults matching engine behavior
    local position = options.position or (ui.screenSize() / 2)
    local anchor = options.anchor or util.vector2(0.5, 0.5)
    local header = options.header
    local buttons = options.options

    local element = nil
    local accept = function(index)
        cb(index)
        auxUi.deepDestroy(element)
        I.UI.removeModal(modalId)
    end

    local content = ui.content{}
    if header then
        content:add({
            template = I.MWUI.templates.textNormal,
            props = {
                text = header
            }
        })
    end

    for i, option in ipairs(buttons) do
        content:add(I.MWUI.templates.intervalWindow)
        content:add(I.MWUI.widgets.button{
            props = {
                text = option,
            },
            events = {
                buttonCallback = async:callback(function()
                    accept(i)
                end)
            },
        }.element)
    end
    content:add(I.MWUI.templates.intervalWindow)
    content:add(I.MWUI.widgets.button{
        props = {
            text = core.l10n('Interface')('Cancel'),
        },
        events = {
            buttonCallback = async:callback(function()
                accept(nil)
            end)
        },
    }.element)

    local flex = {
        type = ui.TYPE.Flex,
        content = content,
        props = {
            arrange = ui.ALIGNMENT.Center,
        }
    }

    element = ui.create{
        template = I.MWUI.templates.boxSolidThick,
        content = ui.content{{
            template = I.MWUI.templates.paddingWindow,
            content = ui.content{flex},
        }},
        props = {
            visible = true,
            anchor = anchor,
            position = position
        },
        layer = 'Modal',
    }

    I.UI.addModal(modalId, accept)
end