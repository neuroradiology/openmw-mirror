local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local constants = require('scripts.omw.mwui.constants')
local async = require('openmw.async')
local self = require('openmw.self')

local modalId = 'SpellSelect'

-- Creates an item selection dialogue based on the inventory of the given
-- actor, that calls the given callback when an item is selected.
-- Can optionally take a header text, and position overrides.
--
-- The widget opens immediately, and calls the callback with nil
-- if closed by 'cancel' or ESC.
return function(options)
    local props = options.props
    local events = options.events

    -- Defaults matching engine behavior
    local size = props.size or util.vector2(355, 190)
    local position = props.position or (ui.screenSize() / 2)
    local anchor = props.anchor or util.vector2(0.5, 0.5)
    local actor = props.actor or self.object
    local header = props.header

    local element = nil
    local inventory = nil
    local scrollElement = nil
    local accept = function(item)
        if item then
            events.selected(item)
        else
            events.canceled()
        end
        inventory:destroy()
        scrollElement:destroy()
        auxUi.deepDestroy(element)
        I.UI.removeModal(modalId)
    end
    inventory = I.MWUI.widgets.inventory{
        props = {
            horizontal = true,
            actor = actor,
            size = util.vector2(size.x, size.y - 16),
        },
        events = {
            selected = accept,
        },
    }
    scrollElement = I.MWUI.widgets.scroll{
        name = 'InventorySelectionDialogue',
        content = ui.content{
            inventory.element,
        },
        props = {
            size = size,
            scrollStep = 19*2, -- Text size + padding
            horizontal = true,
        },
    }

    local content = ui.content{}
    if header then
        content:add{
            type = ui.TYPE.TextEdit,
            props = {
                text = header,
                textColor = constants.normalColor,
                textSize = 16,
                autoSize = true,
                size = util.vector2(size.x - 20, 0),
                multiline = true,
                wordWrap = true,
                readOnly = true,
                propagateEvents = true,
            },
        }
    end
    content:add(I.MWUI.templates.intervalWindow)
    content:add({
        template = I.MWUI.templates.box,
        content = ui.content{{
            template = I.MWUI.templates.paddingThick,
            content = ui.content{scrollElement.element},
        }}
    })
    content:add(I.MWUI.templates.intervalWindow)
    content:add{
        type = ui.TYPE.Flex,
        props = {
            size=util.vector2(size.x,28),
            autoSize = false,
            arrange = ui.ALIGNMENT.End,
        },
        content = ui.content{
            I.MWUI.widgets.button{
                props = {
                    text = core.l10n('Interface')('Cancel'),
                },
                events = {
                    buttonCallback = async:callback(function()
                        accept(nil)
                    end)
                },
            }.element
        },
    }

    local flex = {
        type = ui.TYPE.Flex,
        content = content,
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