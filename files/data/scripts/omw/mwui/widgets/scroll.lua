local ui = require('openmw.ui')
local auxUi = require('openmw_aux.ui')
local util = require('openmw.util')
local I = require('openmw.interfaces')
local async = require('openmw.async')
local ambient = require('openmw.ambient')

local utils = require('scripts.omw.mwui.util.utils')

local SCROLL_BAR_OUTER_WIDTH = 16
local SCROLL_BAR_INNER_WIDTH = 14

local V2 = util.vector2

local function asResource(resource)
    if type(resource) == 'string' then
        return ui.texture{path = resource}
    end
    return resource
end

local function getProps(widget)
    return widget.props or {}
end

local function scrollStep(widget)
    return getProps(widget).scrollStep or 30
end

local function horizontal(widget)
    return getProps(widget).horizontal or not getProps(widget).vertical
end

local function vertical(widget)
    return getProps(widget).vertical or not getProps(widget).horizontal
end

local function always(widget)
    return getProps(widget).always
end

local function outerSize(widget)
    return getProps(widget).size or V2(0,0)
end

local function innerWidget(widget)
    if widget.content then
        local c = widget.content[1]
        if not c then
            return nil
        end
        return auxUi.isUiElement(c) and c.layout or c
    end
    return nil
end


local function innerSize(widget)
    local w = innerWidget(widget)
    if w and w.props then
        return w.props.size or V2(0,0)
    end
    return V2(0,0)
end

-- Scroll bar visibility is resolved in two passes to account for the case where one scroll bar appearing
-- creates the need for the other.
local function shouldShowVerticalScroll1stPass(widget)
    return vertical(widget) and (always(widget) or outerSize(widget).y < innerSize(widget).y)
end
local function shouldShowHorizontalScroll1stPass(widget)
    return horizontal(widget) and (always(widget) or outerSize(widget).x < innerSize(widget).x)
end
local function contentSize1stPass(widget)
    local size = outerSize(widget)
    return V2(
        size.x - (shouldShowVerticalScroll1stPass(widget) and SCROLL_BAR_OUTER_WIDTH or 0),
        size.y - (shouldShowHorizontalScroll1stPass(widget) and SCROLL_BAR_OUTER_WIDTH or 0))
end

local function shouldShowVerticalScroll(widget)
    return vertical(widget) and (always(widget) or contentSize1stPass(widget).y < innerSize(widget).y)
end

local function shouldShowHorizontalScroll(widget)
    return horizontal(widget) and (always(widget) or contentSize1stPass(widget).x < innerSize(widget).x)
end


local function contentSize(widget)
    local size = outerSize(widget)
    return V2(
        size.x - (shouldShowVerticalScroll(widget) and SCROLL_BAR_OUTER_WIDTH or 0),
        size.y - (shouldShowHorizontalScroll(widget) and SCROLL_BAR_OUTER_WIDTH or 0))
end

local function scrollButton(options)
    return {
        template = I.MWUI.templates.borders,
        props = {
            size = V2(SCROLL_BAR_INNER_WIDTH, SCROLL_BAR_INNER_WIDTH),
        },
        content = ui.content {
            {
                type = ui.TYPE.Image,
                props = {
                    resource = asResource(options.resource),
                    size = V2(SCROLL_BAR_INNER_WIDTH-4, SCROLL_BAR_INNER_WIDTH-4),
                }
            }
        },
        events = {
            mousePress = async:callback(options.cb),
        }
    }
end

local ScrollBar = {}
ScrollBar.__index = ScrollBar
function ScrollBar:new(widget, axis)
    local self = setmetatable({}, ScrollBar)
    self.V2 = util.vector2
    if axis == 'y' then
        self.V2 = function(x, y) return V2(y, x) end
    end
    self.axis = axis
    self.crossAxis = axis == 'x' and 'y' or 'x'
    self.widget = widget
    self.handle = {
        type = ui.TYPE.Image,
        name = 'handle',
        props = {
            resource = ui.texture {
                path = 'textures/omw_menu_scroll_center_v.dds',
            },
            position = V2(0,0),
            propagateEvents = true,
        },
        events = {
            mousePress = async:callback(function(e)
                ambient.playSound('menu click')
                self.drag = true
                -- We need to save the original position of the handle at the start of drag
                -- so we know where to move it relative to
                self.originalHandlePos = self.handle.props.position[axis]
                self.dragStart = e.offset[axis] + self.originalHandlePos
                return false
            end),
            mouseRelease = async:callback(function()
                self.drag = false
                return false
            end),
        },
    }

    self.button1 = scrollButton{
        resource = axis == 'x' and 'textures/omw_menu_scroll_left.dds' or 'textures/omw_menu_scroll_up.dds',
        cb = function()
            self:setScrollRelative(-1)
        end
    }

    self.button2 = scrollButton{
        resource = axis == 'x' and 'textures/omw_menu_scroll_right.dds' or 'textures/omw_menu_scroll_down.dds',
        cb = function()
            self:setScrollRelative(1)
        end
    }

    self.bar = {
        template = I.MWUI.templates.borders,
        props = {},
        content = ui.content{
            self.handle
        },
        events = {
            mousePress = async:callback(function()
                ambient.playSound('menu click')
                return false
            end),
            mouseRelease = async:callback(function(e)
                self:setScrollBarPos(e.offset[axis])
                return false
            end),
            -- Perform mouseMove here to receive a consistent offset
            -- (Offset is relative to the widget receiving the event, and will there move along with the handle,
            -- complicating the math)
            mouseMove = async:callback(function(e)
                if self.drag then
                    self:setScrollBarPos(self.originalHandlePos + e.offset[axis] - self.dragStart)
                end
            end),
        },
    }

    self.layout = {
        name = axis == 'x' and 'horizontalScrollBar' or 'verticalScrollBar',
        type = ui.TYPE.Flex,
        props = {
            autoSize = false,
            horizontal = axis == 'x',
        },
        content = ui.content{
            self.button1,
            self.bar,
            self.button2,
        },
    }

    return self
end

function ScrollBar:destroy()
    -- Remove circular dependency
    self.widget = nil
end

function ScrollBar:scrollStep()
    return getProps(self.widget).scrollStep or 30
end

function ScrollBar:handlePos()
    return self.handle.props.position[self.axis]
end

function ScrollBar:contentWrapper()
    return self.widget.contentWrapper
end

function ScrollBar:setScrollBarPos(newPos)
    local range = self:handleRange()
    newPos = math.min(range.y, math.max(range.x, newPos))
    if newPos ~= self:handlePos() then
        self.handle.props.position = self.V2(newPos, 0)
        self:setScrollFraction(newPos / range.y)
    end
end

function ScrollBar:setScrollFraction(newCoord)
    local outerWidget = self:contentWrapper()
    local pos = 0 - self:maxScroll() * newCoord
    outerWidget.props.position = self.V2(pos, outerWidget.props.position[self.crossAxis])
    self.widget:update()
end

function ScrollBar:setScrollRelative(scale)
    local outerWidget = self.widget.contentWrapper
    local pos = outerWidget.props.position[self.axis] - self:scrollStep() * (scale or 1)
    pos = math.min(0, math.max(-self:maxScroll(), pos))
    outerWidget.props.position = self.V2(pos, outerWidget.props.position[self.crossAxis])
    self:updateHandlePosition()
    self.widget:update()
end

function ScrollBar:shouldShow()
    return self.axis == 'x' and shouldShowHorizontalScroll(self.widget) or shouldShowVerticalScroll(self.widget)
end

function ScrollBar:update()
    self.layout.props.size = self.V2(contentSize(self.widget)[self.axis], SCROLL_BAR_OUTER_WIDTH)
    self.layout.props.position = self.V2(0, contentSize(self.widget)[self.crossAxis])
    self.layout.props.visible = self:shouldShow()
    self.bar.props.size = self:barSize()
    self.handle.props.size = self.V2(self:handleSize(), SCROLL_BAR_INNER_WIDTH - 4)


    -- Update handle position in case sizes changed
    local range = self:handleRange()
    local scrollPos = math.min(range.y, math.max(range.x, self.handle.props.position[self.axis]))
    self.handle.props.position = self.V2(scrollPos, 0)
end

function ScrollBar:updateHandlePosition()
    -- Need to update the handle position in case the range changed
    local range = self:handleRange()
    local fraction = math.abs(self:currentScroll() / self:maxScroll())
    self.handle.props.position = self.V2(range.y * fraction, 0)
end

function ScrollBar:maxScroll()
    return innerSize(self.widget)[self.axis] - contentSize(self.widget)[self.axis]
end

function ScrollBar:currentScroll()
    return self.widget.contentWrapper.props.position[self.axis]
end

function ScrollBar:barSize()
    return self.V2(contentSize(self.widget)[self.axis] - 2 * SCROLL_BAR_OUTER_WIDTH, SCROLL_BAR_INNER_WIDTH)
end

function ScrollBar:handleSize()
    return math.max((contentSize(self.widget)[self.axis] / innerSize(self.widget)[self.axis]) * self:barSize()[self.axis], SCROLL_BAR_INNER_WIDTH)
end

function ScrollBar:handleRange()
    return V2(0, self:barSize()[self.axis] - self:handleSize())
end

local scroll = utils.defineWidget{
    props = {
        'horizontal',
        'vertical',
        'always',
        'scrollStep',
    },
    update = function(widget)
        widget.contentWrapper.content = widget.content
        widget.contentClipper.props.size = contentSize(widget)
        widget.scrollBars.x:update()
        widget.scrollBars.y:update()
    end,
    destroy = function(widget)
        widget.element:destroy()
    end,
    init = function(widget)
        local baseName = widget.name or ''
        widget.contentWrapper = {
            name = baseName..'ContentWrapper',
            type = ui.TYPE.Container,
            props = {
                position = V2(0,0)
            },
            content = widget.content,
        }
        widget.contentClipper = {
            name = baseName..'ContentClipper',
            type = ui.TYPE.Widget,
            props = {
                size = contentSize(widget),
            },
            content = ui.content{widget.contentWrapper},
        }
        local scrollBars = {
            x = ScrollBar:new(widget, 'x'),
            y = ScrollBar:new(widget, 'y')
        }
        widget.scrollBars = scrollBars
        widget.element.layout.content = ui.content{
            widget.contentClipper,
            scrollBars.x.layout,
            scrollBars.y.layout,
        }
        widget.element.layout.events = {
            focusGain = async:callback(function()
                if I.MouseWheel then
                    I.MouseWheel.setMouseWheelListener(widget.element.layout)
                end
                return true
            end),
            focusLoss = async:callback(function()
                if I.MouseWheel then
                    I.MouseWheel.setMouseWheelListener(nil)
                end
                return true
            end),
            mouseWheel = async:callback(function(wheel)
                local h = scrollBars.x:shouldShow()
                local v = scrollBars.y:shouldShow()
                if wheel.y ~= 0 and (v or h) then
                    -- If both axes are shown, default to vertical for wheel.y
                    local axis = v and 'y' or 'x'
                    scrollBars[axis]:setScrollRelative(-wheel.y)
                end
                if wheel.x ~= 0 and (v or h) then
                    -- If both axes are shown, default to horizontal for wheel.x
                    local axis = h and 'x' or 'y'
                    scrollBars[axis]:setScrollRelative(-wheel.x)
                end
            end)
        }
    end
}

return function(widgets)
    widgets.scroll = scroll
end
