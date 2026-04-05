local util = require('openmw.util')

local mouseWheelListener = nil

return {
    engineHandlers = {
        onMouseWheel = function(v, h)
            if mouseWheelListener and mouseWheelListener.events.mouseWheel then
                mouseWheelListener.events.mouseWheel(util.vector2(h, v), mouseWheelListener)
            end
        end
    },
    interfaceName = 'MouseWheel',
    interface = {
        version = 1,

        setMouseWheelListener = function(layout)
            mouseWheelListener = layout
        end
    },
}
