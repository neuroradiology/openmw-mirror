local ui = require('openmw.ui')
local util = require('openmw.util')
local utils = require('scripts.omw.mwui.util.utils')
local I = require('openmw.interfaces')

local V2 = util.vector2

ICON_FRAME_TYPE = {
    QuickItemInventory = 'QuickItemInventory',
    QuickItemMagic = 'QuickItemMagic',
    Barter = 'Barter',
    Equipped = 'Equipped',
    None = 'None'
}

local framedIcon = utils.defineWidget{
    baseType = ui.TYPE.Widget,
    props = {
        'frameType',
        'enchanted',
        'shadowed',
        'resource',
        'count',
    },
    update = function(widget)
        local props = widget.props or {}
        local resource = props.resource
        local frameType = props.frameType or ICON_FRAME_TYPE.None
        local enchanted = props.enchanted
        local shadowed = props.shadowed
        local count = props.count or 0

        local content = ui.content{}

        if enchanted or frameType ~= ICON_FRAME_TYPE.None then
            local frameTex = nil

            local diameter = 44
            local offset = 0
            if frameType == ICON_FRAME_TYPE.QuickItemMagic then
                frameTex = 'textures/menu_icon_select_magic.dds'
            -- Quick Item inventory selections get the same frame as bartered items
            elseif frameType == ICON_FRAME_TYPE.QuickItemInventory
                    or frameType == ICON_FRAME_TYPE.Barter then
                if enchanted then
                    frameTex = 'textures/menu_icon_magic_barter.dds'
                else
                    frameTex = 'textures/menu_icon_barter.dds'
                    offset = 2
                end
            elseif frameType == ICON_FRAME_TYPE.Equipped then
                if enchanted then
                    frameTex = 'textures/menu_icon_magic_equip.dds'
                else
                    frameTex = 'textures/menu_icon_equip.dds'
                end
            else
                frameTex = 'textures/menu_icon_magic.dds'
            end
            content:add{
                type = ui.TYPE.Image,
                props = {
                    size = V2(42, 42),
                    position = V2(0, 0),
                    resource = ui.texture{
                        -- this textures uses a subset of the image
                        path = frameTex,
                        offset = V2(offset,offset),
                        size = V2(diameter, diameter)
                    },
                },
            }
        end

        if resource then
            if shadowed then
                content:add{
                    type = ui.TYPE.Image,
                    props = {
                        size = V2(32, 32),
                        position = V2(9, 9),
                        alpha = 0.5,
                        color = util.color.rgb(0, 0, 0),
                        resource = resource,
                    },
                }
            end
            content:add{
                type = ui.TYPE.Image,
                props = {
                    size = V2(32, 32),
                    position = V2(5, 5),
                    resource = resource,
                },
            }
        end

        if count and count > 1 then
            local text = {
                type = ui.TYPE.Text,
                template = I.MWUI.templates.textHeader,
                props = {
                    text = tostring(count)
                },
            }
            text.props.anchor = V2(1,1)
            text.props.relativePosition = V2(0.9,0.9)
            content:add(text)
        end

        widget.element.layout.props = {
            size = V2(42, 42),
            relativePosition = V2(0.5, 0.5),
            anchor = V2(0.5, 0.5)
        }
        widget.element.layout.content = content
    end,
}

return function(widgets)
    widgets.framedIcon = framedIcon
    widgets.ICON_FRAME_TYPE = ICON_FRAME_TYPE
end

