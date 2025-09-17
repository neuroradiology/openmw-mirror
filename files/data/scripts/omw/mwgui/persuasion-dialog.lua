local ui = require('openmw.ui')
local util = require('openmw.util')
local I = require('openmw.interfaces')

local function Text(str)
    return {
        type = ui.TYPE.Text,
        template = I.MWUI.templates.textNormal,
        props = {
            text = str,
            propagateEvents = true,
            textWrap = false
        }
    }
end


local function Padding(child)
  return {
  type = ui.TYPE.Container,
  template = I.MWUI.templates.padding,
  content = ui.content({child}),
  props = {
      propagateEvents = true,
  }
}
end

local function MessageBox(child)
    local mb = {
        layer = 'Modal',
        type = ui.TYPE.Container,
        props = {
            relativePosition = util.vector2(0.5, 0.5),
            anchor = util.vector2(0.5, 0.5)
        },
        template = I.MWUI.templates.boxTransparent,
        content = ui.content({Padding(child)})
    }

    local window = {
        layer = 'Windows',
        type = ui.TYPE.Window,
        props = {
            size = ui.layers[1].size
        },
        content = ui.content({mb})
    }

    return window
end


local PersuasionDialog = {
    open = function()
      ui.create(
          MessageBox(
              Text("Hello there!")
          )
      )
    end

}

return PersuasionDialog
