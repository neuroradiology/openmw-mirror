local ui = require('openmw.ui')
local util = require('openmw.util')

local utils = require('scripts.omw.mwui.util.utils')

local V2 = util.vector2

local grid = utils.defineWidget{
    baseType = ui.TYPE.Widget,
    props = {
        'gridSize',
        'cellSize',
        'rowMajor',
        'spacing',
    },
    update = function(widget)
        local props = widget.props or {}
        local gridSize = props.gridSize or V2(0, 0)
        local cellSize = props.cellSize or V2(0, 0)
        local rowMajor = props.rowMajor
        local spacing = props.spacing or V2(0, 0)
        local cellInterval = cellSize + spacing
        local layout = widget.element.layout
        layout.props = layout.props or {}
        layout.props.size =  gridSize:emul(cellInterval) - spacing
        if not widget.content then
            return
        end
        local content = ui.content{}
        for x = 1, gridSize.x, 1 do
            for y = 1, gridSize.y, 1 do
                local index = 0
                if rowMajor then
                    index = (y - 1) * gridSize.x + x
                else
                    index = (x - 1) * gridSize.y + y
                end
                local w = nil
                if index <= #widget.content then
                    w = widget.content[index]
                end
                if w then
                    local position = cellInterval:emul(V2(x - 1, y - 1))
                    content:add{
                        type = ui.TYPE.Widget,
                        props = {
                            size = cellSize,
                            position = position,
                        },
                        content = ui.content{w},
                    }
                end
            end
        end
        layout.content = content
    end
}

return function(widgets)
    widgets.grid = grid
end

