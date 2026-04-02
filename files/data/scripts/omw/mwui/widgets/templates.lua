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

local omwConstants = require('scripts.omw.mwui.constants')

local helpers = require('scripts.omw.mwui.util.utils')
local constants = require('scripts.omw.mwui.util.constants')

local intRe = false

local SCROLL_BAR_OUTER_WIDTH = 16
local SCROLL_BAR_INNER_WIDTH = 14
local BORDER_THICKNESS = omwConstants.border

local l10n = core.l10n('StatsWindow')

local Templates = {}

local function getScreenCenter()
   return ui.screenSize() / 2
end

local function requireOption(options, field)
    if not options[field] then
        error('Option "'..field..'" is required')
    end
    return options[field]
end

local function requireOptions(options, fields)
    for _, field in pairs(fields) do
        if type(field) == 'string' then
            if not options[field] then
                error('Option "'..field..'" is required')
            end
        elseif type(field) == 'table' then
            if not options[field[1]] then
                error('Option "'..field[1]..'" is required: '..field[2])
            end
        end
    end
end

local V2 = util.vector2

Templates.TEXT_SIZE_NORMAL = 16
Templates.TEXT_SIZE_MEDIUM = 24
Templates.TEXT_SIZE_BIG = 32
Templates.TEXT_SIZE_HEADER = 16
Templates.TEXT_SIZE_PARAGRAPH = 16
Templates.LINE_HEIGHT_NORMAL = Templates.TEXT_SIZE_NORMAL + 2
Templates.SCROLL_BAR_OUTER_WIDTH = SCROLL_BAR_OUTER_WIDTH
Templates.SCROLL_BAR_INNER_WIDTH = SCROLL_BAR_INNER_WIDTH

local headerTextures = {
    [1] = ui.texture { path = 'textures/menu_head_block_top_left_corner.dds', },
    [2] = ui.texture { path = 'textures/menu_head_block_top.dds', },
    [3] = ui.texture { path = 'textures/menu_head_block_top_right_corner.dds', },
    [4] = ui.texture { path = 'textures/menu_head_block_left.dds', },
    [5] = ui.texture { path = 'textures/menu_head_block_middle.dds', },
    [6] = ui.texture { path = 'textures/menu_head_block_right.dds', },
    [7] = ui.texture { path = 'textures/menu_head_block_bottom_left_corner.dds', },
    [8] = ui.texture { path = 'textures/menu_head_block_bottom.dds', },
    [9] = ui.texture { path = 'textures/menu_head_block_bottom_right_corner.dds', },
}

local function headerImage(i, tile, size)
    return {
        type = ui.TYPE.Image,
        props = {
            resource = headerTextures[i],
            size = size or util.vector2(0, 0),
            tileH = tile,
            tileV = false,
        },
        external = {
            grow = 1,
            stretch = 1,
        }
    }
end

local headerSection = {
    type = ui.TYPE.Flex,
    props = {
        horizontal = true,
    },
    external = {
        grow = 1,
        stretch = 1,
    },
    content = ui.content {
        {
            type = ui.TYPE.Flex,
            props = {
                autoSize = false,
                size = util.vector2(2, 20),
            },
            content = ui.content {
                headerImage(1, false, util.vector2(2, 2)),
                headerImage(4, false, util.vector2(2, 16)),
                headerImage(7, false, util.vector2(2, 2)),
            }
        },
        {
            type = ui.TYPE.Flex,
            props = {
                autoSize = false,
                size = util.vector2(0, 20),
            },
            content = ui.content {
                headerImage(2, true, util.vector2(0, 2)),
                headerImage(5, true, util.vector2(0, 16)),
                headerImage(8, true, util.vector2(0, 2)),
            },
            external = {
                grow = 1,
                stretch = 1,
            }
        },
        {
            type = ui.TYPE.Flex,
            props = {
                autoSize = false,
                size = util.vector2(2, 20),
            },
            content = ui.content {
                headerImage(3, false, util.vector2(2, 2)),
                headerImage(6, false, util.vector2(2, 16)),
                headerImage(9, false, util.vector2(2, 2)),
            }
        }
    }
}

local paddingImpl = function(size)
    return {
        type = ui.TYPE.Container,
        content = ui.content {
            {
                props = {
                    size = size,
                },
            },
            {
                external = { slot = true },
                props = {
                    position = size,
                    relativeSize = util.vector2(1, 1),
                },
            },
            {
                props = {
                    position = size,
                    relativePosition = util.vector2(1, 1),
                    size = size,
                },
            },
        }
    }
end

Templates.padding = function(size)
    return paddingImpl(util.vector2(1, 1) * (size or 4))
end

Templates.paddingH = function(size)
    return paddingImpl(util.vector2(1, 0) * (size or 4))
end

Templates.paddingV = function(size)
    return paddingImpl(util.vector2(0, 1) * (size or 4))
end

Templates.paddedTemplate = function(content, template, size)
    return {
        template = template,
        content = ui.content {
            {
                template = Templates.padding(size),
                content = content,
            },
        }
    }
end

Templates.paddedBox = function(content, size)
    return Templates.paddedTemplate(content, I.MWUI.templates.box, size)
end

Templates.paddedBoxSolid = function(content, size)
    return Templates.paddedTemplate(content, I.MWUI.templates.boxSolid, size)
end

Templates.paddedBoxSolidThick = function(content, size)
    return Templates.paddedTemplate(content, I.MWUI.templates.boxSolidThick, size)
end

Templates.intervalH = function(size)
    return {
        props = {
            size = util.vector2(size or 4, 0),
        },
    }
end

Templates.intervalV = function(size)
    return {
        props = {
            size = util.vector2(0, size or 4),
        },
    }
end

local v2 = util.vector2
local buttonBorderSize = 4
local borderSideParts = {
    left = v2(0, 0),
    right = v2(1, 0),
    top = v2(0, 0),
    bottom = v2(0, 1),
}
local borderCornerParts = {
    top_left_corner = v2(0, 0),
    top_right_corner = v2(1, 0),
    bottom_left_corner = v2(0, 1),
    bottom_right_corner = v2(1, 1),
}
local buttonBorderPattern = 'textures/menu_button_frame_%s.dds'

local buttonBorderResources = {}
local buttonBorderPieces = {}

for k in pairs(borderSideParts) do
    buttonBorderResources[k] = ui.texture { path = buttonBorderPattern:format(k) }
    local horizontal = (k == 'top' or k == 'bottom')
    buttonBorderPieces[k] = {
        type = ui.TYPE.Image,
        props = {
            resource = buttonBorderResources[k],
            tileH = horizontal,
            tileV = not horizontal,
        }
    }
end

for k in pairs(borderCornerParts) do
    buttonBorderResources[k] = ui.texture { path = buttonBorderPattern:format(k) }
    buttonBorderPieces[k] = {
        type = ui.TYPE.Image,
        props = {
            resource = buttonBorderResources[k],
        }
    }
end

Templates.pinButton = function(pinned, onPinChanged)
    local textures = {
        pinned = function(part, pos, size)
            return {
                type = ui.TYPE.Image,
                props = {
                    position = pos,
                    size = size,
                    resource = ui.texture { path = 'textures/menu_rightbuttondown_' .. part .. '.dds' } 
                }
            }
        end,
        unpinned = function(part, pos, size)
            return {
                type = ui.TYPE.Image,
                props = {
                    position = pos,
                    size = size,
                    resource = ui.texture { path = 'textures/menu_rightbuttonup_' .. part .. '.dds' } 
                }
            }
        end,
    }

    local function updateTextures(element)
        local state = element.layout.userData.pinned and 'pinned' or 'unpinned'
        local content = ui.content {}
        content:add(textures[state]('top_left', v2(0, 0), v2(2, 2)))
        content:add(textures[state]('top', v2(2, 0), v2(15, 2)))
        content:add(textures[state]('top_right', v2(17, 0), v2(2, 2)))
        content:add(textures[state]('left', v2(0, 2), v2(2, 15)))
        content:add(textures[state]('center', v2(2, 2), v2(15, 15)))
        content:add(textures[state]('right', v2(17, 2), v2(2, 15)))
        content:add(textures[state]('bottom_left', v2(0, 17), v2(2, 2)))
        content:add(textures[state]('bottom', v2(2, 17), v2(15, 2)))
        content:add(textures[state]('bottom_right', v2(17, 17), v2(2, 2)))
        element.layout.content = content
        element:update()
    end

    local element = ui.create {
        name = 'pinButton',
        props = {
            size = v2(20, 20),
            propagateEvents = false,
        },
        content = ui.content {},
        userData = {
            pinned = pinned,
        },
        events = {
        },
    }

    element.layout.events.mousePress = async:callback(function(e, layout)
        if e.button ~= 1 then return end
        ambient.playSound('menu click')
        layout.userData.pinned = not layout.userData.pinned
        if onPinChanged then
            onPinChanged(layout.userData.pinned)
        end
        updateTextures(element)
    end)

    updateTextures(element)

    return element
end

Templates.buttonBorders = function(borderSize)
    local buttonBorderSize = borderSize or buttonBorderSize
    local template = {
        content = ui.content {},
    }
    for k, v in pairs(borderSideParts) do
        local horizontal = (k == 'top' or k == 'bottom')
        local direction = horizontal and v2(1, 0) or v2(0, 1)
        template.content:add {
            template = buttonBorderPieces[k],
            props = {
                position = (direction - v) * buttonBorderSize,
                relativePosition = v,
                size = (v2(1, 1) - direction * 3) * buttonBorderSize,
                relativeSize = direction,
            }
        }
    end
    for k, v in pairs(borderCornerParts) do
        template.content:add {
            template = buttonBorderPieces[k],
            props = {
                position = -v * buttonBorderSize,
                relativePosition = v,
                size = v2(buttonBorderSize, buttonBorderSize),
            }
        }
    end
    template.content:add {
        external = { slot = true },
        props = {
            position = v2(buttonBorderSize, buttonBorderSize),
            size = v2(buttonBorderSize * -2, buttonBorderSize * -2),
            relativeSize = v2(1, 1),
        }
    }
    return template
end

Templates.buttonBox = function()
    local template = {
        type = ui.TYPE.Container,
        content = ui.content {},
    }
    for k, v in pairs(borderSideParts) do
        local horizontal = (k == 'top' or k == 'bottom')
        local direction = horizontal and v2(1, 0) or v2(0, 1)
        template.content:add {
            template = buttonBorderPieces[k],
            props = {
                position = (direction + v) * buttonBorderSize,
                relativePosition = v,
                size = (v2(1, 1) - direction) * buttonBorderSize,
                relativeSize = direction,
            }
        }
    end
    for k, v in pairs(borderCornerParts) do
        template.content:add {
            template = buttonBorderPieces[k],
            props = {
                position = v * buttonBorderSize,
                relativePosition = v,
                size = v2(buttonBorderSize, buttonBorderSize),
            }
        }
    end
    template.content:add {
        external = { slot = true },
        props = {
            position = v2(buttonBorderSize, buttonBorderSize),
            relativeSize = v2(1, 1),
        }
    }
    return template
end

Templates.buttonBoxBgr = function(bgrAlpha)
    local template = auxUi.deepLayoutCopy(Templates.buttonBox())
    template.content:insert(1, {
        type = ui.TYPE.Image,
        props = {
            resource = ui.texture { path = 'white' },
            color = constants.Colors.BLACK,
            alpha = bgrAlpha or 0,
            relativeSize = v2(1, 1),
            size = v2(buttonBorderSize * 2, buttonBorderSize * 2),
        }
    })
    return template
end

local function containsKey(key, t)
   -- Some of our tables are will not let you check if it contains a key by simply checking
   -- t[key] ~= nil because they throw an error if t[key] == nil.
   -- So instead we have to iterate over the table and check each key manually
   for k,v in pairs(t) do
      if key == k then
         return true
      end
   end
   return false
end

Templates.button = function(text, onClick, name, bgrAlpha, layer, textTemplate)
    --local element = ui.create(Templates.buttonLayout(text, name, bgrAlpha, textTemplate or I.MWUI.templates.textNormal))
    --Templates.buttonSetOnClick(element, element.layout, onClick)
    --element.layout.props = { visible = false }
    --element.layout.layer = layer
    --return element
end

Templates.imageButton = function(path, size, onClick, name, bgrAlpha)
    local element = ui.create {
        name = name,
        template = Templates.buttonBoxBgr(bgrAlpha),
        content = ui.content {
            {
                template = I.MWUI.templates.padding,
                content = ui.content {
                    {
                        type = ui.TYPE.Image,
                        props = {
                            resource = ui.texture { path = path },
                            size = size,
                            color = constants.Colors.DEFAULT,
                        }
                    },
                }
            },
        },
        events = {},
    }
    element.layout.events.focusGain = async:callback(function()
        element.layout.content[1].content[1].props.color = constants.Colors.DEFAULT_LIGHT
        element:update()
    end)
    element.layout.events.focusLoss = async:callback(function()
        element.layout.content[1].content[1].props.color = constants.Colors.DEFAULT
        element:update()
    end)
    element.layout.events.mousePress = async:callback(function()
        ambient.playSound('menu click')
    end)
    element.layout.events.mouseRelease = async:callback(function()
        if onClick then
            onClick()
        end
    end)
    element.layout.props = { visible = false }
    return element
end

--- @deprecated
Templates.box = function(content)
    return {
        template = I.MWUI.templates.boxTransparentThick,
        props = {
            anchor = util.vector2(0.5, 0.5),
            relativePosition = util.vector2(0.5, 0.5),
        },
        content = ui.content {
            {
                template = Templates.padding(16),
                content = ui.content { content },
            }
        },
    }
end

--- @deprecated
Templates.boxWithHeader = function(title, content)
    return {
        template = I.MWUI.templates.boxTransparentThick,
        content = ui.content {
            {
                type = ui.TYPE.Flex,
                content = ui.content {
                    {
                        type = ui.TYPE.Flex,
                        props = {
                            horizontal = true,
                        },
                        external = {
                            grow = 1,
                            stretch = 1,
                        },
                        content = ui.content { 
                            headerSection, 
                            Templates.intervalH(8),
                            {
                                name = 'title',
                                template = Templates.textNormal,
                                props = {
                                    text = title,
                                }
                            },
                            Templates.intervalH(8),
                            headerSection,
                        },
                    },
                    {
                        template = I.MWUI.templates.boxThick,
                        content = ui.content {
                            {
                                template = Templates.padding(16),
                                content = ui.content { content },
                            }
                        },
                    },
                }
            }
        },
        props = {
            anchor = util.vector2(0.5, 0.5),
            relativePosition = util.vector2(0.5, 0.5),
        }
    } 
end

Templates.boxSolid = auxUi.deepLayoutCopy(I.MWUI.templates.boxSolid)
Templates.boxSolid.content[1].props.color = constants.Colors.BACKGROUND

local emptyHeaderSection = {
    props = {
        size = util.vector2(0, 20),
    },
    external = {
        grow = 1,
        stretch = 1,
    }
}

Templates.bordersInvisible = auxUi.deepLayoutCopy(I.MWUI.templates.borders)
for _, part in pairs(Templates.bordersInvisible.content) do
    if not part.external then
        part.template = nil
    end
end

Templates.containerWithHeader = function(title, content)
    return {
        template = I.MWUI.templates.bordersThick,
        name = title,
        props = {},
        content = ui.content {
            {
                name = 'background',
                type = ui.TYPE.Image,
                props = {
                    resource = ui.texture { path = 'transparent' },
                    color = constants.Colors.BACKGROUND,
                    relativeSize = util.vector2(1, 1),
                }
            },
            {
                name = 'foreground',
                type = ui.TYPE.Flex,
                props = {
                    relativeSize = util.vector2(1, 1),
                },
                content = ui.content {
                    {
                        name = 'header',
                        type = ui.TYPE.Flex,
                        props = {
                            horizontal = true,
                        },
                        external = {
                            stretch = 1,
                        },
                        content = ui.content { 
                            intRe and emptyHeaderSection or headerSection, 
                            Templates.intervalH(8),
                            {
                                name = 'title',
                                template = intRe and I.MWUI.templates.textHeader or I.MWUI.templates.textNormal,
                                props = {
                                    text = title,
                                }
                            },
                            Templates.intervalH(8),
                            intRe and emptyHeaderSection or headerSection,
                        },
                    },
                    {
                        name = 'body',
                        template = not intRe and I.MWUI.templates.bordersThick,
                        external = {
                            grow = 1,
                            stretch = 1,
                        },
                        content = ui.content(content),
                    },
                }
            }
        }
    }
end

Templates.scrollBar = function(scrollable)
    local upButton = {
        template = not intRe and I.MWUI.templates.borders or I.MWUI.templates.bordersInvisible,
        props = {
            size = util.vector2(SCROLL_BAR_INNER_WIDTH, SCROLL_BAR_INNER_WIDTH),
        },
        content = ui.content {
            {
                type = ui.TYPE.Image,
                props = {
                    resource = ui.texture {
                        path = 'textures/omw_menu_scroll_up.dds',
                    },
                    size = util.vector2(SCROLL_BAR_INNER_WIDTH-4, SCROLL_BAR_INNER_WIDTH-4),
                }
            }
        },
        events = {
            mousePress = async:callback(function(e)
                if e.button ~= 1 then return end
                ambient.playSound('menu click')
                scrollable.layout.content[1].props.position = scrollable.layout.content[1].props.position + util.vector2(0, scrollable.layout.userData.scrollStep)
                scrollable.layout.content[1].props.position = util.vector2(0, util.clamp(scrollable.layout.content[1].props.position.y, -scrollable.layout.userData.scrollLimit, 0))
                scrollable.layout.userData.onScroll()
            end),
        }
    }

    local downButton = {
        template = not intRe and I.MWUI.templates.borders or I.MWUI.templates.bordersInvisible,
        props = {
            size = util.vector2(SCROLL_BAR_INNER_WIDTH, SCROLL_BAR_INNER_WIDTH),
        },
        content = ui.content {
            {
                type = ui.TYPE.Image,
                props = {
                    resource = ui.texture {
                        path = 'textures/omw_menu_scroll_down.dds',
                    },
                    size = util.vector2(SCROLL_BAR_INNER_WIDTH-4, SCROLL_BAR_INNER_WIDTH-4),
                }
            }
        },
        events = {
            mousePress = async:callback(function(e)
                if e.button ~= 1 then return end
                ambient.playSound('menu click')
                scrollable.layout.content[1].props.position = scrollable.layout.content[1].props.position - util.vector2(0, scrollable.layout.userData.scrollStep)
                scrollable.layout.content[1].props.position = util.vector2(0, util.clamp(scrollable.layout.content[1].props.position.y, -scrollable.layout.userData.scrollLimit, 0))
                scrollable.layout.userData.onScroll()
            end),
        }
    }

    local function calcScrollBarSize()
        return util.vector2(SCROLL_BAR_INNER_WIDTH, scrollable.layout.props.size.y - (SCROLL_BAR_INNER_WIDTH * 2))
    end
    local function calcHandleSize()
        return math.max((scrollable.layout.props.size.y / (scrollable.layout.userData.scrollLimit + scrollable.layout.props.size.y)) * (scrollable.layout.props.size.y - (SCROLL_BAR_INNER_WIDTH * 2)), SCROLL_BAR_INNER_WIDTH)
    end
    
    local function handlePosToScrollPos(y)
        local scrollBarSize = calcScrollBarSize()
        local handleSize = calcHandleSize()

        y = util.clamp(y - (handleSize / 2), 0, scrollBarSize.y - handleSize)
        local progress = y / (scrollBarSize.y - handleSize)
        return -progress * scrollable.layout.userData.scrollLimit
    end

    local scrollBar = {
        template = not intRe and I.MWUI.templates.borders or I.MWUI.templates.bordersInvisible,
        name = 'scrollBar',
        props = {
            size = calcScrollBarSize(),
        },
        content = ui.content {
            {
                type = ui.TYPE.Image,
                name = 'handle',
                props = {
                    resource = ui.texture {
                        path = 'textures/omw_menu_scroll_center_v.dds',
                    },
                    size = util.vector2(SCROLL_BAR_INNER_WIDTH - 4, calcHandleSize()),
                    --relativeSize = util.vector2(1, 0),
                    tileV = true,
                    propagateEvents = true,
                },
                events = {
                    mousePress = async:callback(function(e, layout)
                        ambient.playSound('menu click')
                        layout.userData.dragOffset = e.offset.y
                        return false
                    end),
                    mouseRelease = async:callback(function(e, layout)
                        layout.userData.dragOffset = nil
                        return false
                    end),
                },
                userData = {
                    dragOffset = nil,
                }
            }
        },
        events = {
            mouseMove = async:callback(function(e, layout)
                if e.button == 1 then
                    local adjustedY = e.offset.y - (layout.content[1].userData.dragOffset or (calcHandleSize() / 2)) + (calcHandleSize() / 2)
                    scrollable.layout.content[1].props.position = util.vector2(0, handlePosToScrollPos(adjustedY))
                    scrollable.layout.content[1].props.position = util.vector2(0, util.clamp(scrollable.layout.content[1].props.position.y, -scrollable.layout.userData.scrollLimit, 0))
                    scrollable.layout.userData.onScroll()
                end
            end),
            mousePress = async:callback(function(e)
                if e.button == 1 then
                    ambient.playSound('menu click')
                    scrollable.layout.content[1].props.position = util.vector2(0, handlePosToScrollPos(e.offset.y))
                    scrollable.layout.content[1].props.position = util.vector2(0, util.clamp(scrollable.layout.content[1].props.position.y, -scrollable.layout.userData.scrollLimit, 0))
                    scrollable.layout.userData.onScroll()
                end
            end),
        }
    }

    local barWrapper = {
        type = ui.TYPE.Flex,
        name = 'scrollBarWrapper',
        props = {
            position = util.vector2(-SCROLL_BAR_OUTER_WIDTH + (SCROLL_BAR_OUTER_WIDTH - SCROLL_BAR_INNER_WIDTH) / 2 - 2, 0),
            relativePosition = util.vector2(1, 0),
        },
        content = ui.content {
            upButton,
            scrollBar,
            downButton,
        }
    }

    return barWrapper
end

Templates.scrollable = function(size, content, flexSize, scrollStep, alwaysShowBar, onFocusGain, onFocusLoss, startScrollPos, name)
    local scrollWidget = ui.create {
        name = name or 'scrollable',
        props = { size = size },
        content = ui.content {
            {
                type = ui.TYPE.Flex,
                props = {
                    autoSize = false,
                    size = flexSize,
                    relativeSize = util.vector2(1, 0),
                    position = util.vector2(0, 0),
                },
                content = content or ui.content{},
            }
        },
        userData = {
            scrollLimit = math.max(flexSize.y - size.y, 0),
            canScroll = flexSize.y > size.y,
            scrollStep = scrollStep,
        },
    }
    scrollWidget.layout.events = {
        focusGain = async:callback(function() onFocusGain(scrollWidget) end),
        focusLoss = async:callback(function() onFocusLoss(scrollWidget) end),
    }

    local scrollBar = Templates.scrollBar(scrollWidget)
    scrollBar.content.scrollBar.props.anchor = util.vector2(1, 0)
    scrollWidget.layout.content:add(scrollBar)

    scrollWidget.layout.userData.onScroll = function()
        scrollWidget.layout.content[1].props.position = util.vector2(0, util.clamp(scrollWidget.layout.content[1].props.position.y, -scrollWidget.layout.userData.scrollLimit, 0))
        local handle = scrollBar.content.scrollBar.content.handle
        local scrollProgress = -scrollWidget.layout.content[1].props.position.y / scrollWidget.layout.userData.scrollLimit
        local handleProgress = (scrollWidget.layout.props.size.y - (SCROLL_BAR_OUTER_WIDTH * 2) - handle.props.size.y - 4) * scrollProgress
        handle.props.position = util.vector2(0, handleProgress)
        scrollWidget:update()
    end

    if startScrollPos then
        scrollWidget.layout.content[1].props.position = util.vector2(0, util.clamp(startScrollPos, -scrollWidget.layout.userData.scrollLimit, 0))
    end

    scrollWidget.layout.userData.update = function(outerSize, innerSize)
        outerSize = outerSize or scrollWidget.layout.props.size
        innerSize = innerSize or scrollWidget.layout.content[1].props.size

        local scrollLimit = math.max(innerSize.y - outerSize.y, 0)
        local canScroll = scrollLimit > 0

        scrollWidget.layout.props.size = outerSize
        scrollWidget.layout.content[1].props.size = innerSize
        scrollWidget.layout.userData.scrollLimit = scrollLimit
        scrollWidget.layout.userData.canScroll = canScroll

        scrollBar.content.scrollBar.props.size = util.vector2(
            SCROLL_BAR_INNER_WIDTH,
            scrollWidget.layout.props.size.y - (SCROLL_BAR_OUTER_WIDTH * 2)
        )
        if canScroll then
            scrollBar.content.scrollBar.content.handle.props.size = util.vector2(
                SCROLL_BAR_INNER_WIDTH - BORDER_THICKNESS * 2 - 1,
                math.max((scrollWidget.layout.props.size.y / (scrollWidget.layout.userData.scrollLimit + scrollWidget.layout.props.size.y)) * (scrollWidget.layout.props.size.y - (SCROLL_BAR_OUTER_WIDTH * 2)), SCROLL_BAR_INNER_WIDTH)
            )
        else
            scrollBar.content.scrollBar.content.handle.props.size = util.vector2(0, 0)
        end
        if canScroll or alwaysShowBar then
            scrollWidget.layout.content[1].props.size = util.vector2(-SCROLL_BAR_OUTER_WIDTH - BORDER_THICKNESS * 2, scrollWidget.layout.content[1].props.size.y)
            scrollBar.props.visible = true
        else
            scrollWidget.layout.content[1].props.size = util.vector2(0, scrollWidget.layout.content[1].props.size.y)
            scrollBar.props.visible = false
        end
        scrollWidget.layout.userData.onScroll()
    end

    scrollWidget.layout.userData.update(size, flexSize)
    
    return scrollWidget
end

Templates.wrapper = {
    layer = 'Windows',
    props = {
        relativeSize = util.vector2(1, 1),
    },
    content = ui.content {}
}

Templates.uiBookTexture = 'textures/tx_menubook.dds'

local Element = {}
Element.__index = Element
Templates.Element = Element

function Element:new(options)
    local self = setmetatable({}, Element)
    self.name = options.name
    self.layer = options.layer
    self.l10n = options.l10n
    self.props = {
        visible = false
    }
    self.element = ui.create{
        layer = self.layer,
        props = self.props,
        name = self.name,
        type = ui.TYPE.Container,
    }

    if self.l10n and type(self.l10n) == 'string' then
        self.l10n = core.l10n(self.l10n)
    end

    self.onUpdateTasks = {
        function()
            self.element:update()
        end
    }

    return self
end

function Element:addOnUpdateTask(task)
    self.onUpdateTasks[#self.onUpdateTasks+1] = task
end

function Element:update()
    -- To ensure nothing is done in a callback, delayed action, or similar, defer to onUpdate
    self.shouldUpdate = true
end

function Element:onUpdate()
    if self.shouldUpdate then
        self.shouldUpdate = false
        for _, task in ipairs(self.onUpdateTasks) do
            task()
        end
    end
end

function Element:getByName(name)
    return helpers.deepGetByKey(self.element.layout, 'name', name)
end

function Element:setVisible(visible)
    if self.props.visible ~= visible then
        self.props.visible = visible
        self.shouldUpdate = true
    end
end

function Element:isVisible()
    return self.props.visible
end


function Element:build()
    if not self.layout then
        error('Tried building an Element without any layout')
    end
    self:destroy()
    self.content = ui.content{self.layout}
    self.element = ui.create{
        name = self.name,
        type = ui.TYPE.Container,
        template = self.template,
        props = self.props,
        layer = self.layer,
        content = self.content,
    }
    self.shouldUpdate = true
end

function Element:SimpleContainer(options)
    return {
        name = options.name,
        type = ui.TYPE.container,
        props = options.props,
        layer = self.layer
    }
end

function Element:setContent(content)
    self.content = content
    self.element.layout.content = content
    self:update()
end

function Element:destroy()
    if self.element then
        self.element:destroy()
        self.element = nil
    end
end

function Element:HLine(size)
   return {
        template = I.MWUI.templates.horizontalLine,
        props = {
            size = util.vector2(size, 4),
        },
    }
end

function Element:FlexLayout(options)
    local content = options.content
    -- Ensure spacing by adding a padding element between every entry.
    -- Couldn't find a way to automate this in the flex layout :/
    if options.padding then
        content = ui.content{}
        for i, layout in ipairs(options.content) do
            content:add{
                template = Templates.padding(options.padding),
                content = ui.content{layout},
            }
        end
    end

    return {
        type = ui.TYPE.Flex,
        name = options.name,
        props = helpers.shallowCopy(options.props or {}),
        content = content,
    }
end

function Element:InteractiveList(options, cb)
    local content = ui.content{}
    local textOptions = helpers.shallowCopy(options.textOptions or {})
    for i, entry in ipairs(options.list) do
        if i > 1 and options.padding then
            content:add(options.padding)
        end
        textOptions.text = entry.text
        content:add(Templates.text(textOptions))
        content[#content].events = self:buttonEvents(
            {cb = function() cb(entry) end},
            content[#content]
        )
    end

    return {
        type = ui.TYPE.Flex,
        name = options.name,
        props = helpers.shallowCopy(options.props or {}),
        content = content,
    }
end

function Element:interval(options)
    options = options or {}
    return {
        type = ui.TYPE.Widget,
        props = {
            size = V2(1,1) * omwConstants.border * (options.size or 4),
        },
    }
end

function Element:buttonEvents(options, textContent)
    return {
        mousePress = async:callback(function()
            ambient.playSound('menu click')
        end),
        mouseRelease = async:callback(function()
            if options.cb then
                options.cb()
            end
            if options.trigger then
                input.activateTrigger(options.trigger)
            end
            if options.mode then
                if containsKey(options.mode, I.UI.MODE) then
                    I.VrCustomModes.setMode()
                    I.UI.setMode(options.mode)
                elseif containsKey(options.mode, I.VrCustomModes.MODE) then
                    I.VrCustomModes.setMode(options.mode)
                else
                    error('Invalid mode for button: '..tostring(options.mode))
                end
            end
        end),
        focusGain = async:callback(function()
            textContent.props.textColor = constants.Colors.DEFAULT_LIGHT
            self:update()
        end),
        focusLoss = async:callback(function()
            textContent.props.textColor = constants.Colors.DEFAULT
            self:update()
        end),
    }
end

function Element:buttonLayout(options)
    local content = ui.content{}
    if type(options.text) == 'string' then
        content:add(self:textNormal(options.text, options.l10n))
    else
        content:add(options.text)
    end

    local textContent = content[1]
    return {
        name = options.name,
        template = Templates.buttonBoxBgr(options.bgrAlpha or 0.7),
        content = ui.content {
            {
                template = paddingImpl(V2(12, 1)),
                content = content,
            },
        },
        events = self:buttonEvents(options, textContent),
        userData = options.userData,
    }
end

local function buttonUpdateColor(layout)
    local data = layout.userData.buttonData
    local focusedKey = data.colorKey..'_LIGHT'
    local pressedKey = data.colorKey..'_PRESSED'
    local colorNormal = constants.Colors[data.colorKey]
    local colorFocused = constants.Colors[focusedKey]
    local colorPressed = constants.Colors[pressedKey]

    local c = colorNormal
    if data.pressed then
        c = colorPressed
    elseif data.focused then
        c = colorFocused
    end
    if c ~= data.textContent.props.textColor then
        data.textContent.props.textColor = c
        data.element:update()
    end
end

local function buttonPress(layout, press)
    local data = layout.userData.buttonData
    data.pressed = press
    buttonUpdateColor(layout)
end

local function buttonFocus(layout, focus)
    local data = layout.userData.buttonData
    data.focused = focus
    buttonUpdateColor(layout)
end

local buttonEvents = {
    mousePress = async:callback(function(dummy, layout)
        buttonPress(layout, true)
        ambient.playSound('menu click')
    end),
    mouseRelease = async:callback(function(dummy, layout)
        buttonPress(layout, false)
        local options = layout.userData
        if options.cb then
            options.cb()
        end
        if options.trigger then
            input.activateTrigger(options.trigger)
        end
        if options.mode then
            if containsKey(options.mode, I.UI.MODE) then
                I.VrCustomModes.setMode()
                I.UI.setMode(options.mode)
            elseif containsKey(options.mode, I.VrCustomModes.MODE) then
                I.VrCustomModes.setMode(options.mode)
            else
                error('Invalid mode for button: '..tostring(options.mode))
            end
        end
    end),
    focusGain = async:callback(function(dummy, layout)
        buttonFocus(layout, true)
    end),
    focusLoss = async:callback(function(dummy, layout)
        buttonFocus(layout, false)
    end),
}

function Templates.setButtonEvents(element, textContent, colorKey)

    local data = {
        colorKey = colorKey or 'DEFAULT',
        focused = false,
        pressed = false,
        textContent = textContent,
        element = element,
    }
    local layout = element.layout
    layout.userData = layout.userData or {}
    layout.userData.buttonData = data
    helpers.overrideEvents(element.layout, buttonEvents)
    element:update()
end

Templates.buttonLayout = function(options)
    options = helpers.shallowCopy(options)
    local content = ui.content{}
    local textContent = nil

    if options.innerWidget then
        content:add(options.innerWidget)
    end
    if options.text then
        if options.l10n then
            options.text = Templates.resolvel10n(options.text, options.l10n)
        end
        textContent = Templates.textNormal(options.text)
        content:add(textContent)
    end

    local element = ui.create {
        name = options.name,
        template = Templates.buttonBoxBgr(options.bgrAlpha or 0.7),
        content = ui.content {
            {
                template = paddingImpl(V2(12, 1)),
                content = content,
            },
        },
        userData = options,
    }
    Templates.setButtonEvents(element, textContent)
    return element
end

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
function Templates.widgetGrid(options)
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

-- Creates a variably sized widget, containing a grid of explicitly sized icons representing the given
-- inventory.
function Templates.inventoryWidget(options)
    local horizontal = options.horizontal

    local iconSize = options.iconSize or 42

    local fixedAxisSize = options.fixedAxisSize or 200
    if not fixedAxisSize or fixedAxisSize == 0 or fixedAxisSize < iconSize then
        error('fixedAxisSize must be set, non-0, and greater than or equal to iconSize')
    end

    local actor = options.actor or me.object

    local padding = options.padding or 1
    local items = helpers.sortedInventory(actor)
    local equipment = helpers.equipmentIds(actor)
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
        icons[#icons+1] = Templates.inventoryIcon(item, equipment[item.id], false, iconSize, iconSize - 8)
        if options.cb then
            icons[#icons].events = Templates.clickEvents(function() options.cb(item) end)
        end

        I.Tooltips.addTooltip(icons[#icons], item)
    end

    return Templates.widgetGrid{
        widgets = icons,
        columns = cols,
        rows = rows,
        size = V2(iconSize + padding, iconSize + padding),
        padding = 0,
        -- If the inventory grid grows horizontally, rowMajor is the only sensible option
        rowMajor = not horizontal,
    }
end

local function defaultIcon()
    -- TODO: This is most definitely NOT the correct default icon
    return ui.texture{path = 'icons/k/stealth_handtohand.dds'}
end

function Templates.iconFrameTexture(enchanted, equipped, barter)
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

function Templates.iconFrame(outerSize, texture)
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

function Templates.inventoryIcon(item, isEquipped, isBarter, outerSize, innerSize)
    if not item then
        error('no item')
    end

    local record = item.type.record(item)

    local resource = record.icon
    if resource then
        resource = ui.texture{path = resource}
    else
        resource = defaultIcon()
    end

    local content = ui.content{}

    if record.enchant or isEquipped or isBarter then
        local tex = Templates.iconFrameTexture(record.enchant ~= nil, isEquipped, isBarter)
        content:add(Templates.iconFrame(outerSize, tex))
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
        local text = Templates.textHeader(tostring(item.count))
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

function Templates.resolvel10n(text, l10n)
    if not l10n then
        return text
    end
    if type(l10n) == 'string' then
        l10n = core.l10n(l10n)
    end
    local orig = text
    text = l10n(text)

    -- L10n will sometimes add a trailing newline, which we have to truncate
    -- to avoid a bogus empty line in TextEdit widgets.
    if text then
        text = text:gsub("^%s*(.-)%s*$", "%1")
    end

    return text
end

-- Like Templates.textNormal, but automates using the Element's l10n context to resolve the text
-- The equivalent of calling Templates.textNormal(Element:resolvel10n(text))
function Element:textNormal(text, l10nOverride)
    return Templates.textNormal(Templates.resolvel10n(text, l10nOverride or self.l10n))
end

-- Like Templates.textHeader, but automates using the Element's l10n context to resolve the text
-- The equivalent of calling Templates.textNormal(Element:resolvel10n(text))
function Element:textHeader(text, l10nOverride)
    return Templates.textHeader(Templates.resolvel10n(text, l10nOverride or self.l10n))
end

-- Creates a Text while defaulting the options to match vanilla defaults
-- and automatically doing l10n
-- can optionally take an overriding l10n context as options.l10n
function Element:text(options)
    local template = options.template or I.MWUI.templates.textNormal
    local props = options.props or {}
    props.textColor = props.textColor or constants.Colors.DEFAULT
    props.text = Templates.resolvel10n(props.text, options.l10n or self.l10n)

    return {
        template = template,
        type = ui.TYPE.Text,
        props = props,
    }
end

-- Creates a TextEdit while defaulting the options to match vanilla defaults
-- and automatically doing l10n
-- can optionally take an overriding l10n context as options.l10n
function Element:textEdit(options)
    local props = options.props or {}
    props.textColor = props.textColor or constants.Colors.DEFAULT
    props.text = Templates.resolvel10n(props.text, options.l10n or self.l10n)
    return {
        type = ui.TYPE.TextEdit,
        props = props,
    }
end

local function asResource(resource)
    if type(resource) == 'string' then
        return ui.texture{path = resource}
    end
    return resource
end

local ScrollWidget = {}
ScrollWidget.__index = ScrollWidget

function ScrollWidget:new(options)
    local self = setmetatable(helpers.shallowCopy(options), ScrollWidget)
    self:buildLayout()
    self.element = ui.create(self.layout)
    return self.element
end

function ScrollWidget:horizontal()
    return self.horizontal
end

function ScrollWidget:always()
    return self.alwaysShowScrollBar
end

-- The 1stPass functions are needed to resolve the edge case where one scroll bar appearing
-- creates the need for the other.
function ScrollWidget:shouldShowVerticalScroll1stPass()
    return self:size().y < self:innerWidget().props.size.y and not self.noVertical
end
function ScrollWidget:shouldShowHorizontalScroll1stPass()
    return self:size().x < self:innerWidget().props.size.x and not self.noHorizontal
end
function ScrollWidget:contentSize1stPass()
    local size = self:size()
    return V2(
        size.x - (self:shouldShowVerticalScroll1stPass() and SCROLL_BAR_OUTER_WIDTH or 0),
        size.y - (self:shouldShowHorizontalScroll1stPass() and SCROLL_BAR_OUTER_WIDTH or 0))
end

function ScrollWidget:shouldShowVerticalScroll()
    return not self.noVertical and (self:always() and not self:horizontal()) or (self:contentSize1stPass().y < self:innerWidget().props.size.y)
end

function ScrollWidget:shouldShowHorizontalScroll()
    return not self.noHorizontal and ((self:always() and self:horizontal()) or (self:contentSize1stPass().x < self:innerWidget().props.size.x))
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
    if self:always() and self:horizontal() == nil then
        error('"alwaysShowScrollBar" is only supported if "horizontal" is specified to either true or false.')
    end
end

function ScrollWidget:scrollButton(options)
    return {
        template = I.MWUI.templates.borders,
        props = {
            size = util.vector2(SCROLL_BAR_INNER_WIDTH, SCROLL_BAR_INNER_WIDTH),
        },
        content = ui.content {
            {
                type = ui.TYPE.Image,
                props = {
                    resource = asResource(options.resource),
                    size = util.vector2(SCROLL_BAR_INNER_WIDTH-4, SCROLL_BAR_INNER_WIDTH-4),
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
    -- without needing an if/else everywhere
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
    local setScroll = function(newPos)
        local range = handleRange()
        newPos = math.min(range.y, math.max(range.x, newPos))
        if newPos ~= handleProps.position[scrollAxis] then
            handleProps.position = ScrollV2(newPos, 0)
            self:scroll(newPos / range.y, scrollAxis)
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
        resource = 'textures/omw_menu_scroll_up.dds',
        cb = function()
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
                setScroll(e.offset[scrollAxis])
                return false
            end),
            -- Perform mouseMove here to receive a consistent offset
            -- (Offset is relative to the widget receiving the event, and will there move along with the handle,
            -- complicating the math)
            mouseMove = async:callback(function(e)
                if drag then
                    setScroll(original + e.offset[scrollAxis] - dragStart)
                end
            end),
        },
    }

    widget.content:add(self:scrollButton{
        resource = 'textures/omw_menu_scroll_down.dds',
        cb = function()
        end
    })

    widget.userData = {
        update = update,
    }

    return widget
end

function ScrollWidget:scroll(newCoord, scrollAxis)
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

function Templates.scrollWidget(options)
    return ScrollWidget:new(options)
end

Templates.textHeader = function(text, l10n)
    return {
        type = ui.TYPE.Text,
        template = I.MWUI.templates.textHeader,
        props = {
            text = Templates.resolvel10n(text, l10n)
        },
    }
end

Templates.textNormal = function(text, l10n)

    return {
        type = ui.TYPE.Text,
        template = I.MWUI.templates.textNormal,
        props = {
            text = Templates.resolvel10n(text, l10n)
        },
    }
end

Templates.textEdit = function(options)
    local props = options.props or {}
    props.textColor = props.textColor or constants.Colors.DEFAULT
    props.text = Templates.resolvel10n(props.text, options.l10n)
    return {
        type = ui.TYPE.TextEdit,
        props = props,
    }
end

-- Uses Flex with empty elements to padd a widge both horizontally and vertically.
-- The options template, layer, name, props, events, and userData are passed directly to the
-- resulting root layout.
-- The option content is used as the content of a ui.TYPE.Content layout inside the padding widget.
-- The option paddingSize is used to determine the size of the padding on each side. Defaults to 4
Templates.paddedBox2 = function(options)
    local paddingSize = options.paddingSize or 4
    return {
        name = options.name,
        --template = options.template,
        template = options.template,
        props = options.props,
        userData = options.userData,
        layer = options.layer,
        events = options.events,
        type = ui.TYPE.Container,
        content = ui.content{{
            type = ui.TYPE.Container,
            template = Templates.padding(paddingSize),
            content = options.content,
        }}
    }
end

Templates.clickEvents = function(cb)
    return {
        mouseClick = async:callback(function()
            ambient.playSound('menu click')
        end),
        mouseRelease = async:callback(function()
            cb()
        end),
    }
end

function Templates.CloseOnEsc(element, cb, destroy)
    local layout = element.layout
    layout.events = layout.events or {}
    layout.props = layout.props or {}
    layout.events.keyPress = async:callback(function(e)
        print('Key event! '..tostring(e.code)..' vs '..tostring(input.KEY.Escape))
    end)
    layout.events.keyRelease = async:callback(function(e)
        print('Key release! '..tostring(e.code)..' vs '..tostring(input.KEY.Escape))
        if e.code == input.KEY.Escape then
            if cb then
                cb()
            end
            if destroy then
                element:destroy()
            else
                layout.props.visible = false
                element:update()
            end
        end
    end)
    layout.events.mouseMove = async:callback(function(e)
        print('mouseMove: '..tostring(e.position))
    end)
    layout.events.focusGain = async:callback(function(e)
        print('focusGain')
    end)
    layout.events.focusLoss = async:callback(function(e)
        print('focusLoss')
    end)
    element:update()
end

local interactiveListSignature = {
    required = {
        'cb'
    },
    optional = {
        'list',
        'selection',
    },
}

function Templates.interactiveList(options)
    I.Sanitizers.shallowSanitize(options, interactiveListSignature)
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
        helpers.copyInto(List.userData, options)
        local tooltipFunc = function(layout)
            local v = layout.userData.v
            local desc = helpers.describe(v)
            return I.Tooltips.autoTooltip(desc.item or desc.id)
        end
        for i, v in pairs(options.list or {}) do
            local desc = helpers.describe(v)
            if not desc then
                error('Invalid entry '..tostring(v)..' at index '..tostring(i))
            end

            local entry = ui.create(Templates.textNormal(desc.record.name))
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

return Templates
