local ui = require('openmw.ui')
local auxUi = require('openmw_aux.ui')
local auxUtil = require('openmw_aux.util')
local util = require('openmw.util')
local I = require('openmw.interfaces')
local async = require('openmw.async')
local ambient = require('openmw.ambient')

local helpers = require('scripts.omw.mwui.util.utils')

local SCROLL_BAR_OUTER_WIDTH = 16
local SCROLL_BAR_INNER_WIDTH = 14

local V2 = util.vector2

local function asResource(resource)
    if type(resource) == 'string' then
        return ui.texture{path = resource}
    end
    return resource
end

local ScrollWidget = {}
ScrollWidget.__index = ScrollWidget

function ScrollWidget:new(options)
    local self = setmetatable(auxUtil.shallowCopy(options), ScrollWidget)
    self.props = self.props or {}
    self:buildLayout()
    self.element = ui.create(self.layout, {
        noWarnUnused = true,
    })
    return self.element
end

function ScrollWidget:scrollStep()
    return self.props.scrollStep or 30
end

-- Scroll bar visibility is resolved in two passes to account for the case where one scroll bar appearing
-- creates the need for the other.
function ScrollWidget:shouldShowVerticalScroll1stPass()
    return self.vertical and (self.always or self:size().y < self:innerWidget().props.size.y)
end
function ScrollWidget:shouldShowHorizontalScroll1stPass()
    return self.horizontal and (self.always or self:size().x < self:innerWidget().props.size.x)
end
function ScrollWidget:contentSize1stPass()
    local size = self:size()
    return V2(
        size.x - (self:shouldShowVerticalScroll1stPass() and SCROLL_BAR_OUTER_WIDTH or 0),
        size.y - (self:shouldShowHorizontalScroll1stPass() and SCROLL_BAR_OUTER_WIDTH or 0))
end

function ScrollWidget:shouldShowVerticalScroll()
    return self.vertical and (self.always or self:contentSize1stPass().y < self:innerWidget().props.size.y)
end

function ScrollWidget:shouldShowHorizontalScroll()
    return self.horizontal and (self.always or self:contentSize1stPass().x < self:innerWidget().props.size.x)
end


function ScrollWidget:contentSize()
    local size = self:size()
    return V2(
        size.x - (self:shouldShowVerticalScroll() and SCROLL_BAR_OUTER_WIDTH or 0),
        size.y - (self:shouldShowHorizontalScroll() and SCROLL_BAR_OUTER_WIDTH or 0))
end

function ScrollWidget:validate()
    local widget = self:innerWidget()
    if not widget.props
        or not widget.props.size
        or widget.props.size.x == 0
        or widget.props.size.y == 0 then
        error('Invalid widget for scrolling. Must be an explicitly sized widget with props.size set and not 0')
    end
    widget.props.position = V2(0,0)
end

function ScrollWidget:scrollButton(options)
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

function ScrollWidget:createScrollBar(scrollAxis)
    if not scrollAxis or (scrollAxis ~= 'x' and scrollAxis ~= 'y') then
        error('Invalid scrollAxis value: '..tostring(scrollAxis))
    end
    local crossAxis = scrollAxis == 'x' and 'y' or 'x'

    -- utility function to swap x/y based on scroll axis
    local ScrollV2 = V2
    if scrollAxis == 'y' then
        ScrollV2 = function(x, y) return V2(y, x) end
    end

    local props = {
        autoSize = false,
        horizontal = scrollAxis == 'x',
    }
    local barProps = {
    }
    local handleProps = {
        resource = ui.texture {
            path = 'textures/omw_menu_scroll_center_v.dds',
        },
        position = V2(0,0),
        propagateEvents = true,
    }
    local widget = {
        name = 'verticalScrollBar',
        type = ui.TYPE.Flex,
        props = props,
        content = ui.content{},
    }

    local handleSize = function()
        return math.max((self:contentSize()[scrollAxis] / self:innerWidget().props.size[scrollAxis]) * barProps.size[scrollAxis], SCROLL_BAR_INNER_WIDTH)
    end

    local handleRange = function()
        -- This only represents a range and should not use ScrollV2
        return V2(0, barProps.size[scrollAxis] - handleSize())
    end

    local drag = false
    local dragStart = nil
    local original = 0
    local setScrollBarPos = function(newPos)
        local range = handleRange()
        newPos = math.min(range.y, math.max(range.x, newPos))
        if newPos ~= handleProps.position[scrollAxis] then
            handleProps.position = ScrollV2(newPos, 0)
            self:setScrollFraction(newPos / range.y, scrollAxis)
        end
    end

    local update = function()
        widget.props.size = ScrollV2(self:contentSize()[scrollAxis], SCROLL_BAR_OUTER_WIDTH)
        widget.props.position = ScrollV2(0, self:contentSize()[crossAxis])
        widget.props.visible = scrollAxis == 'x' and self:shouldShowHorizontalScroll() or self:shouldShowVerticalScroll()
        barProps.size = ScrollV2(self:contentSize()[scrollAxis] - 2 * SCROLL_BAR_OUTER_WIDTH, SCROLL_BAR_INNER_WIDTH)
        handleProps.size = ScrollV2(handleSize(), SCROLL_BAR_INNER_WIDTH - 4)

        -- If the inner widget changed, we valid position range may have shrunk, in which case we have to move
        -- the handle up to the new lower limit.
        local range = handleRange()
        local scrollPos = math.min(range.y, math.max(range.x, handleProps.position[scrollAxis]))
        handleProps.position = ScrollV2(scrollPos, 0)
    end
    update()

    widget.content:add(self:scrollButton{
        resource = scrollAxis == 'x' and 'textures/omw_menu_scroll_left.dds' or 'textures/omw_menu_scroll_up.dds',
        cb = function()
            self:setScrollRelative(-self:scrollStep(), scrollAxis)
        end
    })

    widget.content:add{
        template = I.MWUI.templates.borders,
        props = barProps,
        content = ui.content{
            {
                type = ui.TYPE.Image,
                name = 'handle',
                props = handleProps,
                events = {
                    mousePress = async:callback(function(e)
                        ambient.playSound('menu click')
                        drag = true
                        original = handleProps.position[scrollAxis]
                        dragStart = e.offset[scrollAxis] + original
                        return false
                    end),
                    mouseRelease = async:callback(function()
                        drag = false
                        return false
                    end),
                },
            },
        },
        events = {
            mousePress = async:callback(function()
                ambient.playSound('menu click')
                return false
            end),
            mouseRelease = async:callback(function(e)
                setScrollBarPos(e.offset[scrollAxis])
                return false
            end),
            -- Perform mouseMove here to receive a consistent offset
            -- (Offset is relative to the widget receiving the event, and will there move along with the handle,
            -- complicating the math)
            mouseMove = async:callback(function(e)
                if drag then
                    setScrollBarPos(original + e.offset[scrollAxis] - dragStart)
                end
            end),
        },
    }

    widget.content:add(self:scrollButton{
        resource = scrollAxis == 'x' and 'textures/omw_menu_scroll_right.dds' or 'textures/omw_menu_scroll_down.dds',
        cb = function()
            self:setScrollRelative(self:scrollStep(), scrollAxis)
        end
    })

    widget.userData = {
        update = update,
    }

    return widget
end

function ScrollWidget:setScrollFraction(newCoord, scrollAxis)
    local widget = self:innerWidget()
    local maxScroll = widget.props.size[scrollAxis] - self:contentSize()[scrollAxis]
    local pos = 0 - maxScroll * newCoord
    if scrollAxis == 'y' then
        widget.props.position = V2(widget.props.position.x, pos)
    else
        widget.props.position = V2(pos, widget.props.position.y)
    end
    self.layout.userData.update()
    self.element:update()
end

function ScrollWidget:setScrollRelative(pixels, scrollAxis)
    local widget = self:innerWidget()
    local maxScroll = widget.props.size[scrollAxis] - self:contentSize()[scrollAxis]
    print('setScrollRelative: '..tostring(pixels)..', '..scrollAxis..', '..tostring(widget.props.position))
    local pos = widget.props.position[scrollAxis] - pixels
    pos = math.min(0, math.max(-maxScroll, pos))
    if scrollAxis == 'y' then
        widget.props.position = V2(widget.props.position.x, pos)
    else
        widget.props.position = V2(pos, widget.props.position.y)
    end
    self.layout.userData.update()
    self.element:update()
end

function ScrollWidget:buildLayout()
    -- Validate inputs
    self:validate()

    local baseName = self.name or ''
    self.layout = {
        name = self.name,
        type = ui.TYPE.Widget,
        props = self.props or {},
        content = ui.content{
            {
                name = baseName..'ContentWrapper',
                type = ui.TYPE.Widget,
                props = {
                    size = self:contentSize(),
                    position = V2(0,0)
                },
                content = self.content,
            },
            self:createScrollBar('y'),
            self:createScrollBar('x'),
        },
        userData = {
            update = function()
                -- Update all size/position values, and children
                self.layout.content[1].content = self.content
                self.layout.content[1].props.size = self:contentSize()
                self.layout.content[2].userData.update()
                self.layout.content[3].userData.update()
                self.element:update()
            end
        }
    }
end

function ScrollWidget:size()
    return self.props.size
end

function ScrollWidget:innerWidget()
    return self.content[1]
end

local function scroll(options)
    return ScrollWidget:new(
        helpers.copyInto({horizontal = true, vertical = true},
        options)
    )
end

local function scrollH(options)
    return ScrollWidget:new(
        helpers.copyInto({horizontal = true, vertical = false},
        options)
    )
end

local function scrollV(options)
    return ScrollWidget:new(
        helpers.copyInto({horizontal = false, vertical = true},
        options)
    )
end

return function(widgets)
    widgets.scroll = scroll
    widgets.scrollH = scrollH
    widgets.scrollV = scrollV
end
