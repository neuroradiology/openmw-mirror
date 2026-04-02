local ambient = require('openmw.ambient')
local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local storage = require('openmw.storage')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local Templates = require('scripts.omw.mwui.templates.templates')
local constants = require('scripts.omw.mwui.util.constants')
local utils = require('scripts.omw.mwui.util.utils')
local async = require('openmw.async')
local types = require('openmw.types')
local self = require('openmw.self')

-- Creates an item selection dialogue based on the inventory of the given
-- actor, that calls the given callback when an item is selected.
-- Can optionally take a header text, and position overrides.
--
-- The widget opens immediately, and calls the callback with nil
-- if closed by 'cancel' or ESC.
--
-- TODO:
--  - option for item type filter
--  - support for any object with an inventory, not just actors
--
return function(options)
    local cb = options.cb
    if not cb then
        error('cb must be set in order to communicate the result!')
    end

    -- Defaults matching engine behavior
    local size = options.size or util.vector2(355, 200)
    local position = options.position or (ui.screenSize() / 2)
    local anchor = options.anchor or util.vector2(0.5, 0.5)
    local actor = options.actor or self.object
    local header = options.header

    local element = nil
    local accept = function(item)
        --I.VrCustomModes.pop()
        cb(item)
        utils.destroyRecursively(element)
    end
    --I.VrCustomModes.push(accept)

    local scrollElement = I.MWUI.widgets.scrollH{
        name = 'InventorySelectionDialogue',
        content = ui.content{
            I.MWUI.widgets.inventory{
                props = {
                    fixedAxisSize = size.y,
                    horizontal = true,
                    actor = actor,
                    cb = accept,
                    size = util.vector2(0, 200),
                },
                events = {
                    itemSelected = accept,
                },
            },
        },
        props = {
            size = size,
            scrollStep = 19*2, -- Text size + padding
        },
    }

    local content = ui.content{}
    if header then
        content:add(
            Templates.textEdit{
                template = I.MWUI.templates.textParagraph,
                props = {
                    text = header,
                    textSize = 16,
                    autoSize = true,
                    size = util.vector2(334, 0),
                    multiline = true,
                    wordWrap = true,
                    readOnly = true,
                    propagateEvents = true,
                },
            }
        )
    end
    content:add(Templates.intervalV(8))
    content:add(Templates.paddedBox(ui.content{scrollElement}, 4))
    content:add(Templates.intervalV(8))
    content:add{
        type = ui.TYPE.Flex,
        props = {
            size=util.vector2(size.x,28),
            autoSize = false,
            arrange = ui.ALIGNMENT.End,
        },
        content = ui.content{
            Templates.buttonLayout{
                name = 'cancelButton',
                l10n = 'Interface',
                text = 'Cancel',
                cb = accept
            }
        },
    }

    local flex = {
        type = ui.TYPE.Flex,
        content = content,
    }

    local layout = Templates.paddedBoxSolidThick(ui.content{flex}, 8)
    layout.props = {
            visible = true,
            anchor = anchor,
            position = position,
        }
    layout.layer = 'Modal'
    element = ui.create(layout)
    -- Doesn't work
    --Templates.CloseOnEsc(element, cb, true)
end