local ui = require('openmw.ui')
local util = require('openmw.util')

local constants = require('scripts.omw.mwui.constants')

local paddingBorderThin = util.vector2(1, 1) * constants.border
local paddingBorderThick = util.vector2(1, 1) * constants.thickBorder
local paddingTooltip = util.vector2(1, 1) * constants.tooltipPadding
local paddingWindow = util.vector2(1, 1) * constants.windowPadding
local interval = util.vector2(1, 1) * constants.border
local intervalWindow = util.vector2(1, 1) * constants.windowInterval
local function makePadding(size)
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

local function makeInterval(size)
    return {
        type = ui.TYPE.Widget,
        props = {
            size = size,
        },
    }
end

return function(templates)
    templates.padding = makePadding(paddingBorderThin)
    templates.paddingThick = makePadding(paddingBorderThick)
    templates.paddingTooltip = makePadding(paddingTooltip)
    templates.paddingWindow = makePadding(paddingWindow)
    templates.interval = makeInterval(interval)
    templates.intervalWindow = makeInterval(intervalWindow)
end