local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local async = require('openmw.async')

local modalId = 'SpellSelect'

-- A dialogue with a list of options arranged as a vertical list of buttons
return function(options)
    local props = options.props or {}
    local events = options.events

    local position = props.position or (ui.screenSize() / 2)
    local anchor = props.anchor or util.vector2(0.5, 0.5)
    local header = props.header

    local element = nil
    local spellSelect = nil
    local accept = function(selection)
        if selection then
            events.selected(selection)
        else
            events.canceled()
        end
        spellSelect:destroy()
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

    spellSelect = I.MWUI.widgets.spellSelect{
        events = {
            selected = accept,
        },
        props = {
            selected = props.selected,
            actor = props.actor,
            size = util.vector2(300, 340),
        },
    }
    content:add(I.MWUI.templates.intervalWindow)
    content:add({
        template = I.MWUI.templates.box,
        content = ui.content{{
            template = I.MWUI.templates.paddingThick,
            content = ui.content{spellSelect.element}
        }}
    })
    content:add(I.MWUI.templates.intervalWindow)
    content:add({
        type = ui.TYPE.Flex,
        props = {
            size=util.vector2(300,28),
            autoSize = false,
            arrange = ui.ALIGNMENT.End,
        },
        content = ui.content{
        I.MWUI.widgets.button{
            name = 'cancel',
            props = {
                text = core.l10n('Interface')('Cancel')
            },
            events = {
                buttonCallback = async:callback(accept)
            }
        }.element}
    })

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