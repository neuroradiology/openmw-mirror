local ui = require('openmw.ui')
local auxUi = require('openmw_aux.ui')
local auxUtil = require('openmw_aux.util')
local util = require('openmw.util')
local input = require('openmw.input')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local async = require('openmw.async')
local ambient = require('openmw.ambient')
local me = require('openmw.self')

local templates = require('scripts.omw.mwui.templates.templates')
local utils = require('scripts.omw.mwui.util.utils')
local constants = require('scripts.omw.mwui.util.constants')

local V2 = util.vector2


-- Creates an explicitly sized widget, containing a cols x rows grid of explicitly sized widgets.
-- The returned widgets' props.size contains the exact pixel size of the grid
-- options:
--  widgets: (required) vector of layouts
--      NB! Will fill in exactly columns x rows, and any missing layouts will simply be left empty, and extra layouts ignored
--  columns: (required) number of columns
--  rows: (required) number of rows
--  size: (required) vector2 size of each widget (*NOT* total size)
--  padding: (optional) size in pixels of padding (default = 0)
--  rowMajor: (optional) if true, makes the grid row major. (default = column major)
--  props: (optional) convenience param, sets this table as the props table of the returned widget.
--      NB!! The .size field WILL be overwritten.
--
-- TODO: Allow recoloring of borders, inner borders, border recoloring, and inner padding to match quick keys menu behavior.
local function widgetGrid(options)
    local widgets = options.widgets
    local cols = options.columns
    local rows = options.rows
    local size = options.size
    local padding = options.padding or 0
    local rowMajor = options.rowMajor
    local props = options.props or {}

    if not widgets or not cols or not rows or not size then
        error('Missing parameters to iconGrid(). One of widgets, columns, rows, or size not provided')
        return
    end

    props.size =  V2(
            cols * size.x + (cols - 1) * padding,
            rows * size.y + (rows - 1) * padding)
    local content = ui.content{}

    local paddedSize = V2(size.x + padding, size.y + padding)
    for row = 1, rows, 1 do
        for col = 1, cols, 1 do
            local index = 0
            if rowMajor then
                index = (row - 1) * cols + col
            else
                index = (col - 1) * rows + row
            end
            local widget = widgets[index]
            if widget then
                local position = V2(paddedSize.x * (col - 1), paddedSize.y * (row - 1))
                content:add{
                    type = ui.TYPE.Widget,
                    props = {
                        size = size,
                        position = position,
                    },
                    content = ui.content{widget},
                }
            end
        end
    end

    return {
        type = ui.TYPE.Widget,
        props = props,
        content = content,
    }
end

local function iconFrameTexture(enchanted, equipped, barter)
    local backgroundTex = 'textures/menu_icon'

    if enchanted then
        backgroundTex = backgroundTex..'_magic'
    end
    if barter then
        backgroundTex = backgroundTex..'_barter'
    elseif equipped then
        backgroundTex = backgroundTex..'_equip'
    end
    backgroundTex = backgroundTex..'.dds'
    return backgroundTex
end

local function iconFrame(outerSize, texture)
    return {
        type = ui.TYPE.Image,
        props = {
            size = V2(outerSize, outerSize),
            relativePosition = V2(0.5, 0.5),
            anchor = V2(0.5, 0.5),
            resource = ui.texture{
                -- this textures uses a subset of the image
                -- TODO: based on the engine code, some images may be differently sized so i'll have to
                -- account for that too
                path = texture,
                offset = V2(0,0),
                size = V2(42, 42)
            },
        },
    }
end

local function inventoryIcon(item, isEquipped, isBarter, outerSize, innerSize)
    if not item then
        error('no item')
    end

    local record = item.type.record(item)

    local resource = ui.texture{path = record.icon}

    local content = ui.content{}

    if record.enchant or isEquipped or isBarter then
        local tex = iconFrameTexture(record.enchant ~= nil, isEquipped, isBarter)
        content:add(iconFrame(outerSize, tex))
    end
    content:add{
        type = ui.TYPE.Image,
        props = {
            size = V2(innerSize, innerSize),
            relativePosition = V2(0.5, 0.5),
            anchor = V2(0.5, 0.5),
            resource = resource,
        },
    }

    if (item.count or 0) > 1 then
        local text = {
            type = ui.TYPE.Text,
            template = I.MWUI.templates.textHeader,
            props = {
                text = tostring(item.count)
            },
        }
        text.props.anchor = V2(1,1)
        text.props.relativePosition = V2(1,1)
        content:add(text)
    end

    return {
        type = ui.TYPE.Widget,
        props = { size = V2(outerSize, outerSize) },
        content = content,
    }
end

-- Creates a variably sized widget, containing a grid of explicitly sized icons representing the actor's
-- inventory. Does not support updates and must instead be recreated.
local function inventoryWidget(options)
    local props = options.props
    local name = options.name
    local horizontal = props.horizontal
    local iconSize = props.iconSize or 42
    local size = props.size or V2(200, 200)
    local fixedAxisSize = horizontal and size.y or size.x
    if not fixedAxisSize or fixedAxisSize == 0 or fixedAxisSize < iconSize then
        error('fixedAxisSize must be set, non-0, and greater than or equal to iconSize')
    end
    local actor = props.actor or me.object
    local events = options.events or {}

    local padding = 0
    local items = utils.sortedInventory(actor)
    local equipment = utils.equipmentIds(actor)
    local props = {}

    local majorAxis = math.floor(1 + (fixedAxisSize - iconSize) / (iconSize + padding))
    local minorAxis = math.ceil(#items / majorAxis)

    local cols = 0
    local rows = 0
    if horizontal then
        -- Fixed axis is vertical, growth is horizontal
        rows = majorAxis
        cols = minorAxis
        props.size = V2(fixedAxisSize, minorAxis * iconSize)
    else
        rows = minorAxis
        cols = majorAxis
        props.size = V2(minorAxis * iconSize, fixedAxisSize)
    end

    local icons = {}
    for _, item in ipairs(items) do
        -- We set clickEvents and tooltip on the padded box rather than the icon itself
        -- as otherwise there'd be a void between each icon which makes the tooltip feel flickery.
        --icons[#icons+1] = inventoryIcon(item, equipment[item.id], false, iconSize, iconSize - 8)

        local frameType = equipment[item.id] and templates.FRAME_TYPE.Equipped or templates.FRAME_TYPE.None
        icons[#icons+1] = templates.framedIcon{
            icon = item.type.record(item).icon,
            enchanted = item.type.record(item).enchant ~= nil,
            frameType = frameType,
            count = item.count,
            shadowed = true
        }

        if events.itemSelected then
            icons[#icons].events = {
                mouseClick = async:callback(function()
                    ambient.playSound('menu click')
                end),
                mouseRelease = async:callback(function()
                    events.itemSelected.cb(item)
                end),
            }
        end

        I.Tooltips.addTooltip(icons[#icons], item)
    end

    return widgetGrid{
        widgets = icons,
        columns = cols,
        rows = rows,
        size = V2(iconSize + padding, iconSize + padding),
        padding = 0,
        -- If the inventory grid grows horizontally, rowMajor is the only sensible option
        rowMajor = not horizontal,
    }
end

return function(widgets)
    widgets.inventory = inventoryWidget
end

