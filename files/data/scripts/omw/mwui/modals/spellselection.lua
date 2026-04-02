local ambient = require('openmw.ambient')
local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local storage = require('openmw.storage')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local Templates = require('scripts.omw.mwui.templates.templates')
local SpellSelection = require('scripts.omw.mwui.templates.spellselection')
local constants = require('scripts.omw.mwui.util.constants')
local utils = require('scripts.omw.mwui.util.utils')
local async = require('openmw.async')
local types = require('openmw.types')
local me = require('openmw.self')

-- A dialogue with a list of options arranged as a vertical list of buttons

local INTERVAL_SIZE = 8

--
local signature = {
    required = {
        events = {
            'selected',
            'canceled',
        },
    },
    optional = {
        props = {
            'selected',
            'actor',
            'header',
            'anchor',
            'position',
        },
    },
}
return function(options)
    I.Debug.validate(options, signature)
    local props = options.props or {}
    local events = options.events

    local position = props.position or (ui.screenSize() / 2)
    local anchor = props.anchor or util.vector2(0.5, 0.5)
    local header = props.header

    local element = nil
    local accept = function(selection)
        print('accept: '..tostring(selection))
        --I.VrCustomModes.pop()
        if selection then
            events.selected(selection)
        else
            events.canceled()
        end
        utils.destroyRecursively(element)
    end
    --I.VrCustomModes.push(accept)

    local content = ui.content{}
    if header then
        content:add(Templates.textNormal(header))
    end

    local spellSelect = SpellSelection{
        events = {
            selected = accept,
        },
        props = {
            selected = props.selected,
            actor = props.actor,
            size = util.vector2(300, 340),
        },
    }
    content:add(Templates.intervalV(8))
    content:add(spellSelect.layout)

    content:add(Templates.intervalV(8))
    content:add({
        type = ui.TYPE.Flex,
        props = {
            size=util.vector2(300,28),
            autoSize = false,
            arrange = ui.ALIGNMENT.End,
        },
        content = ui.content{Templates.buttonLayout{
            text = 'Cancel',
            l10n = 'Interface',
            cb = function()
                accept(nil)
            end
        }}
    })

    local flex = {
        type = ui.TYPE.Flex,
        content = content,
        props = {
            arrange = ui.ALIGNMENT.Center,
        }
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