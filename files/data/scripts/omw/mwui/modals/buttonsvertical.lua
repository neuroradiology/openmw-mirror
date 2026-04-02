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
        --TODO: I.VrCustomModes.pop()
        cb(index)
        utils.destroyRecursively(element)
    end
    --TODO: I.VrCustomModes.push(accept)

    local content = ui.content{}
    if header then
        content:add(Templates.textNormal(header, options.l10n))
    end

    for i, option in ipairs(buttons) do
        content:add(Templates.intervalV(8))
        content:add(Templates.buttonLayout{
            text = option,
            l10n = options.l10n,
            cb = function()
                accept(i)
            end
        })
    end
    content:add(Templates.intervalV(8))
    content:add(Templates.buttonLayout{
        text = 'Cancel',
        l10n = 'Interface',
        cb = function()
            accept(nil)
        end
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