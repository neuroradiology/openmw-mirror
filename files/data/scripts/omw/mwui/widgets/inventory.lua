local ui = require('openmw.ui')
local util = require('openmw.util')
local I = require('openmw.interfaces')
local async = require('openmw.async')
local ambient = require('openmw.ambient')
local me = require('openmw.self')
local auxUi = require('openmw_aux.ui')
local utils = require('scripts.omw.mwui.util.utils')

local V2 = util.vector2

local function reset(widget)
    if widget.grid then
        for _, c in ipairs(widget.grid.content or {}) do
            I.Tooltips.removeTooltip(c)
        end
        widget.grid:destroy()
        widget.grid = nil
    end
end

local inventory = utils.defineWidget{
    baseType = ui.TYPE.Widget,
    props = {
        'horizontal',
        'size',
        'actor'
    },
    update = function(widget)
        reset(widget)
        local props = widget.props or {}
        local horizontal = props.horizontal
        local iconSize = 42
        local size = props.size or V2(200, 200)
        local fixedAxisSize = horizontal and size.y or size.x
        if not fixedAxisSize or fixedAxisSize == 0 or fixedAxisSize < iconSize then
            error('fixedAxisSize must be set, non-0, and greater than or equal to iconSize')
        end
        local actor = props.actor or me.object
        local events = widget.events or {}

        local items = utils.sortedInventory(actor)
        local equipment = utils.equipmentIds(actor)

        local majorAxis = math.floor(1 + (fixedAxisSize - iconSize) / (iconSize))
        local minorAxis = math.ceil(#items / majorAxis)

        local gridSize = nil
        if horizontal then
            -- Fixed axis is vertical, growth is horizontal
            gridSize = V2(minorAxis, majorAxis)
        else
            gridSize = V2(majorAxis, minorAxis)
        end

        local iconEvents = {
            mousePress = async:callback(function()
                ambient.playSound('menu click')
            end),
            mouseRelease = async:callback(function(_, layout)
                if events.selected then
                    events.selected(layout.userData.item)
                end
            end),
        }
        local icons = {}
        for _, item in ipairs(items) do
            local frameType = equipment[item.id] and I.MWUI.widgets.ICON_FRAME_TYPE.Equipped or I.MWUI.widgets.ICON_FRAME_TYPE.None
            icons[#icons+1] = I.MWUI.widgets.framedIcon{
                props = {
                    resource = ui.texture{path = item.type.record(item).icon},
                    enchanted = (item.type.record(item).enchant ~= nil),
                    frameType = frameType,
                    count = item.count,
                    shadowed = true
                },
                userData = {
                    item = item
                },
                events = iconEvents
            }.element

            I.Tooltips.addTooltip(icons[#icons].layout, item)
        end

        widget.grid = I.MWUI.widgets.grid{
            content = ui.content(icons),
            props = {
                gridSize = gridSize,
                cellSize = V2(iconSize, iconSize),
                rowMajor = not horizontal,
            }
        }
        widget.grid:update()
        widget.element.layout.content = ui.content{widget.grid.element}
        widget.element.layout.props = {
            size = widget.grid.element.layout.props.size
        }
    end,
    destroy = function(widget)
        reset(widget)
        if widget.element then
            auxUi.deepDestroy(widget.element)
        end
    end
}


return function(widgets)
    widgets.inventory = inventory
end

