local ui = require('openmw.ui')
local util = require('openmw.util')

local constants = require('scripts.omw.mwui.constants')

local scrollUpIcon = ui.texture { path = 'textures/omw_menu_scroll_up.dds' }
local scrollDownIcon = ui.texture { path = 'textures/omw_menu_scroll_down.dds' }
local scrollBarBody = ui.texture { path = 'textures/omw_menu_scroll_center_v.dds' }

local scrollPadding = {
    props = {
        size = util.vector2(1, 1) * constants.scrollPadding,
    },
}

return function(templates)
    local scrollUp = {
        template = templates.box,
        content = ui.content {
            {
                type = ui.TYPE.Image,
                props = {
                    resource = scrollUpIcon,
                    size = util.vector2(1, 1) * constants.scrollButtonSize,
                },
                external = {
                    scrollUp = true,
                },
            },
        },
    }

    local scrollDown = {
        template = templates.box,
        content = ui.content {
            {
                type = ui.TYPE.Image,
                props = {
                    resource = scrollDownIcon,
                    size = util.vector2(1, 1) * constants.scrollButtonSize,
                },
                external = {
                    scrollDown = true,
                },
            },
        },
    }

    local scrollBar = {
        type = ui.TYPE.Image,
        props = {
            resource = scrollBarBody,
            size = util.vector2(constants.scrollBarSize, 0),
            relativeSize = util.vector2(0, 0.3),
        },
        external = {
            scrollBar = true,
        },
    }

    local scrollBarContainer = {
        template = templates.borders,
        content = ui.content {
            scrollBar,
        },
        external = {
            stretch = 1,
            grow = 1,
        },
    }

    local verticalControls = {
        type = ui.TYPE.Flex,
        props = {
            horizontal = false,
            relativeSize = util.vector2(0, 1),
        },
        content = ui.content {
            scrollUp,
            scrollPadding,
            scrollBarContainer,
            scrollPadding,
            scrollDown,
        },
    }

    local scrollViewSlot = {
        content = ui.content {
            {
                type = ui.TYPE.Container,
                external = {
                    slot = true,
                },
            },
        },
        external = {
            stretch = 1,
            grow = 1,
        },
    }

    local verticalScrollView = {
        type = ui.TYPE.ScrollView,
        content = ui.content {
            {
                type = ui.TYPE.Flex,
                props = {
                    horizontal = true,
                    relativeSize = util.vector2(1, 1),
                    autoSize = false,
                },
                content = ui.content {
                    scrollViewSlot,
                    { props = { size = util.vector2(1, 1) * constants.padding } },
                    verticalControls,
                },
            },
        },
    }

    templates.verticalScrollView = verticalScrollView
end
