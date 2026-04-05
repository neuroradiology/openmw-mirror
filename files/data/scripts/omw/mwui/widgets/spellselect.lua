local ambient = require('openmw.ambient')
local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local storage = require('openmw.storage')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local constants = require('scripts.omw.mwui.constants')
local utils = require('scripts.omw.mwui.util.utils')
local async = require('openmw.async')
local types = require('openmw.types')
local self = require('openmw.self')

local function isSameItemOrSpell(arg1, arg2)
    if arg1 == nil or arg2 == nil then
        return false
    end
    if type(arg1) == 'string' then
        return arg1 == arg2
    end

    return arg1.id == arg2.id
end

local function interactiveList(options)
    local List = {
        layout = {
            type = ui.TYPE.Flex,
        },
        userData = {
        }
    }
    function List.userData.update(options)
        local content = ui.content{}
        local interval = {props = {size = util.vector2(1,1)}}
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

            local text = desc.record.name
            if desc.item and desc.item.count > 1 then
                text = text..' ('..tostring(desc.item.count)..')'
            end
            local entry = I.MWUI.widgets.button{
                props = {
                    text = text,
                    borderless = true,
                },
                events = {
                    buttonCallback = async:callback(function()
                        List.userData.cb(v)
                    end)
                },
            }
            if isSameItemOrSpell(options.selected, v) then
                entry.props.textColor = constants.activeColor
                entry.props.textColorOver = constants.activeColorOver
                entry.props.textColorPressed = constants.activeColorPressed
                entry:update()
            end
            -- Add a redundant container layer to use for attaching tooltips
            entry = {
                type = ui.TYPE.Container,
                content = ui.content{entry.element},
            }
            I.Tooltips.addTooltip(entry, v)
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

local function removeTooltips(content)
    for _, entry in ipairs(content) do
        I.Tooltips.removeTooltip(entry)
    end
end

local spellSelect = utils.defineWidget{
    baseType = ui.TYPE.Container,
    props = {
        'selected',
        'actor'
    },
    destroy = function(widget)
        removeTooltips(widget.magicItemsWidget.layout.content)
        removeTooltips(widget.powersWidget.layout.content)
        removeTooltips(widget.spellsWidget.layout.content)
    end,
    update = function(widget)
        local props = widget.props or {}
        local size = props.size or util.vector2(0,0)
        local magicItems = utils.getAllMagicItemsInInventory(props.actor or self)
        local powers = utils.getAllPowers(props.actor or self)
        table.sort(powers)
        local spells = utils.getAllNormalSpells(props.actor or self)
        table.sort(spells)

        widget.magicItemsWidget.userData.update{
            list = magicItems,
            selected = props.selected
        }
        widget.powersWidget.userData.update{
            list = powers,
            selected = props.selected,
        }
        widget.spellsWidget.userData.update{
            list = spells,
            selected = props.selected,
        }

        -- We cannot read back the final size of a flex, so we have to manually compute the
        -- height of the scroll widget :/
        local height =
              7 * I.MWUI.templates.intervalWindow.props.size.y
            + 16 * 3    -- Headers
            + 2 * 2     -- hbars
            + (16 + 1) * (#magicItems + #powers + #spells) -- +1 for the text interval
        widget.flex.props.size = util.vector2(size.x, height)

        widget.scrollElement.props.size = props.size
        widget.scrollElement:update()
    end,
    init = function(widget)
        local props = widget.props or {}
        local size = props.size or util.vector2(0,0)
        local events = widget.events or {}
        local hbar = {
            template = I.MWUI.templates.horizontalLine,
            props = {
                relativeSize = util.vector2(0, 0),
                size = util.vector2(size.x - 20, 2)
            },
        }
        local interval = I.MWUI.templates.intervalWindow
        local cb = events.selected
        widget.powersWidget = interactiveList{
            cb = cb
        }
        widget.spellsWidget = interactiveList{
            cb = cb
        }
        widget.magicItemsWidget = interactiveList{
            cb = cb
        }
        widget.flex = {
            type = ui.TYPE.Flex,
            content = ui.content{
                {
                    template = I.MWUI.templates.textHeader,
                    props = { text = 'Powers' }
                },
                interval,
                widget.powersWidget.layout,
                interval,
                hbar,
                interval,
                {
                    template = I.MWUI.templates.textHeader,
                    props = { text = 'Spells' }
                },
                interval,
                widget.spellsWidget.layout,
                interval,
                hbar,
                interval,
                {
                    template = I.MWUI.templates.textHeader,
                    props = { text = 'Magic Items' }
                },
                interval,
                widget.magicItemsWidget.layout,
            },
            props = {
                size = util.vector2(size.x, 1000),
                autoSize = false,
            },
        }
        widget.scrollElement = I.MWUI.widgets.scroll{
            name = 'MagicSelectScroll',
            content = ui.content{widget.flex},
            props = {
                size = size,
                scrollStep = 17*2, -- Text size + interval
                vertical = true,
                always = true,
            },
        }
        widget.element.layout.content = ui.content{
            widget.scrollElement.element
        }
    end,
}

return function(widgets)
    widgets.spellSelect = spellSelect
end