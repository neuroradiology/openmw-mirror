local I = require('openmw.interfaces')
local ui = require('openmw.ui')
local aux_util = require("openmw_aux.util")

local common = {}

function common.Padding(child)
    return {
        type = ui.TYPE.Container,
        template = I.MWUI.templates.padding,
        content = ui.content({child}),
        props = {
            propagateEvents = true,
        }
    }
end

function common.Column(items, props)
    local tab = {}

    for i, item in ipairs(items) do
        if i ~= 1 then
            local interval = {
                type = ui.TYPE.Widget,
                template = I.MWUI.templates.interval
            }
            table.insert(tab, interval)
        end
        table.insert(tab, item)
    end

    return {
        type = ui.TYPE.Flex,
        props = aux_util.overrideLeft({
            autoSize = true,
        }, props),
        external = { grow = 1 },
        content = ui.content(tab)
    }
end

function common.Row(items, props)
    if props == nil then
        props = {}
    end
    return common.Column(items, aux_util.overrideLeft(props, { horizontal = true }))
end

return common