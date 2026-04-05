local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local storage = require('openmw.storage')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local async = require('openmw.async')
local types = require('openmw.types')
local tooltips = require('scripts.omw.mwui.tooltips.tooltips')
local utils = require('scripts.omw.mwui.util.utils')

local function computeWidgetPositioning(tooltip, mousePos)
    -- Offset the tooltip widget to make sure we don't overrun edges.
    local ss = ui.screenSize()
    local anchorX = mousePos.x / ss.x

    local offsetY = 30
    local anchorY = 0

    if (tooltip.layout.props or {}).size then
        -- For now we can only do the flip accurately if we have the exact size of the widget in props
        -- Since we cannot read back the actual size of the widget from the lua api
        if (mousePos.y + offsetY + tooltip.layout.props.size.y) > ss.y
            and not (mousePos.y - offsetY - tooltip.layout.props.size.y) < 0 then
            offsetY = -30
            anchorY = 1
        end
    elseif (mousePos.y / ss.y) > 0.75 then
        -- We don't have the exact size, so just flip it when we're about 3/4 of the way down the screen.
        offsetY = -30
        anchorY = 1
    end

    return util.vector2(mousePos.x, mousePos.y + offsetY), util.vector2(anchorX, anchorY)
end

local function updateTooltip(layout, position)
    local data = layout.userData.tooltipData
    if data then
        data.position = position or data.position
        if not data.tooltip then
            return
        end
        local props = data.tooltip.layout.props
        props.position, props.anchor = computeWidgetPositioning(data.tooltip, data.position)
        data.tooltip:update()
    end
end

local function setTooltipVisible(layout, visible)
    local data = layout.userData.tooltipData
    if visible and not data.tooltip then
        data.tooltip = I.Tooltips.autoTooltip(data.objOrId)
        updateTooltip(layout)
    end
    if data.tooltip and not visible then
        data.tooltip:destroy()
        data.tooltip = nil
    end
end

local function asLayout(layoutOrElement)
    if auxUi.isUiElement(layoutOrElement) then
        return layoutOrElement.layout
    end
    return layoutOrElement
end

local function addTooltip(layoutOrElement, objOrId)
    local layout = asLayout(layoutOrElement)
    if not layout then
        error('AddTooltip: No layout')
    end
    if not objOrId then
        error('AddTooltip: No item')
    end
    layout.userData = layout.userData or {}
    layout.userData.tooltipData = {
        objOrId = objOrId
    }

    local events = {}
    events.focusGain = async:callback(function(_, l)
        setTooltipVisible(l, true)
        return true
    end)
    events.focusLoss = async:callback(function(_, l)
        setTooltipVisible(l, false)
        return false
    end)
    events.mouseMove = async:callback(function(e, l)
        updateTooltip(l, e.position)
    end)

    utils.overrideEvents(layout, events)
end

local function removeTooltip(layoutOrElement)
    local layout = asLayout(layoutOrElement)
    local userData = layout.userData or {}
    local data = userData.tooltipData
    if data then
        if data.tooltip then
            data.tooltip:destroy()
        end
        userData.tooltipData = nil
    end
end

return {
    interfaceName = 'Tooltips',
    interface = {
        version = 1,
        -- Attaches a tooltip to the given widget, making it appear whenever the widget is moused over.
        -- This is done using event overrides of the focusGain, focusLoss, and mouseMove events.
        -- Although this replaces those events in the layout's events table, any existing focusGain, focusLoss,
        -- and mouseMove events are preserved in lua closures and triggered as normal.

        -- Create the appropriate tooltip for the given item or record id
        autoTooltip = tooltips.autoTooltip,
        -- Adds event listeners that will create the appropriate tooltip for the item on demand
        addTooltip = addTooltip,
        -- Removes the tooltip data from the layout, and destroys the tooltip element if it is active.
        -- Note: destroyTooltip is designed to be part of the teardown of the UI layout, it only frees tooltip
        -- resources and does not restore the original state of the layout.
        removeTooltip = removeTooltip,
    }
}
