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
local me = require('openmw.self')

local INTERVAL_SIZE = 8


function interactiveList(options)
    local List = {
        layout = {
            type = ui.TYPE.Flex,
        },
        userData = {
        }
    }
    function List.userData.update(options)
        local content = ui.content{}
        local interval = Templates.intervalV(1)
        utils.copyInto(List.userData, options)
        local tooltipFunc = function(layout)
            local v = layout.userData.v
            local desc = utils.describe(v)
            return I.Tooltips.autoTooltip(desc.item or desc.id)
        end
        for i, v in pairs(options.list or {}) do
            local desc = utils.describe(v)
            if not desc then
                error('Invalid entry '..tostring(v)..' at index '..tostring(i))
            end

            local entry = ui.create(Templates.textNormal(desc.record.name))
            if desc.item and desc.item.count > 1 then
                entry.layout.props.text = entry.layout.props.text..' ('..tostring(desc.item.count)..')'
            end
            entry.layout.userData = {
                cb = function()
                    List.userData.cb(v)
                end,
                v = v,
            }
            if v == options.selection then
                entry.layout.props.textColor = constants.Colors.ACTIVE
                Templates.setButtonEvents(entry, entry.layout, 'ACTIVE')
            else
                Templates.setButtonEvents(entry, entry.layout)
            end
            I.Tooltips.addTooltip(entry.layout, v)
            if #content > 0 then
                content:add(interval)
            end
            content:add(entry)
        end
        List.layout.content = content
    end
    List.userData.update(options)
    return List
end

local SpellSelection = {}
SpellSelection.__index = SpellSelection
Templates.Element = SpellSelection

-- Spell selection widget, used in the spell selection window of the right click interface
-- and when selecting magic as quick item
-- Takes the following options
-- Required:
--    selectionCallback - Callback, called with the selected entry as its only argument, when selection changes.
--
-- Optional:
--    actor - Any actor, if not self
--    selection - Pre-selection. Useful for loading saved state. Must be an enchanted openmw.types.Item, enchanted Item record ID, or Spell record. Quietly ignored if selection is a valid record/item but does not exist in the list/actor.
--
-- The widget content can be updated to reflect the current state of the actor with :update()
--
-- Future thoughts: Add option to pass a list of spells instead of actor, and a price function, to allow this same widget type
-- to be used for purchasing spells?
-- Might be better as a separate widget.
--
local signature = {
    required = {
        props = {
            'size'
        },
        events = {
            'selected'
        },
    },
    optional = {
        props = {
            'selected',
            'actor',
        },
    },
}
function SpellSelection:new(options)
    I.Debug.validate(options, signature)
    local self = setmetatable(utils.shallowCopy(options), SpellSelection)
    self:initLayout()
    self:update()
    return self
end

function SpellSelection:actor()
    return self.props.actor or me.object
end

function SpellSelection:initLayout()
    local hbar = {
        template = I.MWUI.templates.horizontalLine,
        props = {
            relativeSize = util.vector2(0, 0),
            size = util.vector2(self.props.size.x - Templates.SCROLL_BAR_OUTER_WIDTH - 4, 2)
        },
    }
    local interval = Templates.intervalV(INTERVAL_SIZE)
    local cb = self.events.selected
    self.powersWidget = interactiveList{
        cb = cb
    }
    self.spellsWidget = interactiveList{
        cb = cb
    }
    self.magicItemsWidget = interactiveList{
        cb = cb
    }
    self.flex = {
        type = ui.TYPE.Flex,
        content = ui.content{
            Templates.textHeader('Powers'),
            interval,
            self.powersWidget.layout,
            interval,
            hbar,
            interval,
            Templates.textHeader('Spells'),
            interval,
            self.spellsWidget.layout,
            interval,
            hbar,
            interval,
            Templates.textHeader('Magic Items'),
            interval,
            self.magicItemsWidget.layout,
        },
        props = {
            size = util.vector2(self.props.size.x, 1000),
            autoSize = false,
        },
    }
    self.scrollElement = I.MWUI.widgets.scrollV{
        name = 'MagicSelectScroll',
        content = ui.content{self.flex},
        props = {
            size = self.props.size,
            scrollStep = 17*2 -- Text size + interval
        },
        always = true,
    }
    self.layout = Templates.paddedBox(ui.content{
        self.scrollElement,
    })
end

function SpellSelection:update()
    local magicItems = utils.getAllMagicItemsInInventory(self:actor())
    local powers = utils.getAllPowers(self:actor())
    table.sort(powers)
    local spells = utils.getAllNormalSpells(self:actor())
    table.sort(spells)

    self.magicItemsWidget.userData.update{
        list = magicItems,
        selection = self.props.selected
    }
    self.powersWidget.userData.update{
        list = powers,
        selection = self.props.selected,
    }
    self.spellsWidget.userData.update{
        list = spells,
        selection = self.props.selected,
    }

    -- We still cannot read back the final size of a flex, so we have to manually compute the
    -- height of the scroll widget :/
    local height =
          7 * INTERVAL_SIZE     -- Intervals
        + 16 * 3    -- Headers
        + 2 * 2     -- hbars
        + (16 + 1) * (#magicItems + #powers + #spells) -- +1 for the text interval
    self.flex.props.size = util.vector2(self.props.size.x, height)

    self.scrollElement.layout.props.size = self.props.size
    self.scrollElement.layout.userData.update()
end

-- A dialogue with a list of options arranged as a vertical list of buttons
--
return function(options)
    return SpellSelection:new(options)
end