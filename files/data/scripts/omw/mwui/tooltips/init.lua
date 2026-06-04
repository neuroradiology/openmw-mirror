local camera = require('openmw.camera')
local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local auxUtil = require('openmw_aux.util')
local I = require('openmw.interfaces')
local async = require('openmw.async')
local types = require('openmw.types')
local core = require('openmw.core')
local Tooltips = require('scripts.omw.mwui.tooltips.tooltips')

---
-- Table of information defining a tooltip
-- @type Tooltip
-- @field openmw.core#GameObject object (Optional) The game object.
-- @field #string recordId The recordId of the tooltip
-- @field #any type The type of this tooltip. Corresponds to one of the @{openmw.types} tables, @{openmw.core#stats.Skill}, @{openmw.core#stats.Attribute} or @{openmw.core#magic.spells}
-- @field #table layout (Optional) The layout of this tooltip. If not set, no tooltip will be rendered. This is the default for statics, and activators without names.

local createTooltipHandlers = {}
local destroyTooltipHandlers = {}
local tooltipElement = nil
local tooltipObject = nil
local tooltipRecordId = nil
local tooltip = nil
local types = {
    [types.Activator] = Tooltips.activatorDescription,
    [types.Apparatus] = Tooltips.apparatusDescription,
    [types.Armor] = Tooltips.armorDescription,
    [types.Book] = Tooltips.bookDescription,
    [types.Clothing] = Tooltips.clothingDescription,
    [types.Container] = Tooltips.containerDescription,
    [types.Creature] = Tooltips.creatureDescription,
    [types.Door] = Tooltips.doorDescription,
    [types.Ingredient] = Tooltips.ingredientDescription,
    [types.Light] = Tooltips.lightDescription,
    [types.Lockpick] = Tooltips.lockpickDescription,
    [types.Miscellaneous] = Tooltips.miscellaneousDescription,
    [types.NPC] = Tooltips.npcDescription,
    [types.Player] = Tooltips.playerDescription,
    [types.Potion] = Tooltips.potionDescription,
    [types.Probe] = Tooltips.probeDescription,
    [types.Repair] = Tooltips.repairDescription,
    [types.Static] = Tooltips.staticDescription,
    [types.Weapon] = Tooltips.weaponDescription,
    [core.magic.spells] = Tooltips.spellDescription,
    [core.stats.Attribute] = Tooltips.attributeDescription,
    [core.stats.Skill] = Tooltips.skillDescription,
}

local function resolve(objOrId)
    if not objOrId then
        return nil, nil
    end
    if type(objOrId) == 'string' then
        return nil, objOrId
    end
    return objOrId, objOrId.recordId
end

local function createTooltip(objOrId)
    local object, recordId = resolve(objOrId)
    local tooltip = {
        object = object,
        recordId = recordId,
    }
    local content = ui.content{}

    if object then
        tooltip.type = objOrId.type
        if types[objOrId.type] then
            types[objOrId.type](content, objOrId)
        end
    else
        for type, dispatch in pairs(types) do
            if type.records[objOrId] then
                dispatch(content, objOrId)
                tooltip.type = type
            end
        end
    end

    if #content > 0 then
        local flex = {
            type = ui.TYPE.Flex,
            props = {
                relativeSize = util.vector2(1, 0),
                arrange = ui.ALIGNMENT.Center,
            },
            content = content,
        }

        tooltip.layout = {
            template = I.MWUI.templates.boxSolid,
            content = ui.content{{
                template = I.MWUI.templates.paddingTooltip,
                content = ui.content{flex},
            }},
            props = {},
            layer = 'Popup',
        }
    end

    auxUtil.callEventHandlers(createTooltipHandlers, tooltip)

    return tooltip
end

local function updatePosition()
    if tooltipElement then
        local mousePos = ui.mousePosition()

        if mousePos then
            -- UI move is active, the tooltip should follow the mouse

            -- Offset the tooltip widget to make sure we don't overrun edges.
            local ss = ui.screenSize()
            local anchorX = mousePos.x / ss.x

            local offsetY = 30
            local anchorY = 0

            -- Normaly tooltips are below the cursor, and we have to flip that and place it above
            -- the cursor if we are too far down the screen.
            -- This flip should depend on the tooltip size, but we don't have access to that information
            -- so we flip it about 3/4 of the way down the screen instead.
            if (mousePos.y / ss.y) > 0.75 then
                -- We don't have the exact size, so just flip it when we're about 3/4 of the way down the screen.
                offsetY = -30
                anchorY = 1
            end

            tooltipElement.layout.props.position = util.vector2(mousePos.x, mousePos.y + offsetY)
            tooltipElement.layout.props.anchor = util.vector2(anchorX, anchorY)
        else
            -- World Tooltips are supposed to follow items in the Y axis
            -- but the various frame delays of openmw-lua makes this wobbly as the player moves the camera.
            -- So instead we fix it to slightly above mid screen
            tooltipElement.layout.props.position = (ui.screenSize() / 2) - util.vector2(0, 50)
            tooltipElement.layout.props.anchor = util.vector2(0.5, 1)
        end
        tooltipElement:update()
    end
end

local function clear()
    auxUtil.callEventHandlers(destroyTooltipHandlers, tooltip)
    if tooltipElement then
        tooltipElement:destroy()
        tooltipElement = nil
    end
end

local function create()
    if tooltipObject or tooltipRecordId then
        local tooltip = I.Tooltips.createTooltip(tooltipObject or tooltipRecordId)
        if tooltip.layout then
            tooltipElement = ui.create(tooltip.layout)
        end
        updatePosition()
    end
end

local function onUpdate()
    updatePosition()
end

local function setTooltipObject(objOrId)
    local obj, recordId = resolve(objOrId)

    if (obj ~= tooltipObject) or (recordId ~= tooltipRecordId) then
        clear()
        tooltipObject = obj
        tooltipRecordId = recordId
        create()
    end
end

return {
    engineHandlers = {
        onUpdate = onUpdate,
        _tooltipObjectChanged = function(objOrId)
            I.Tooltips.setTooltipObject(objOrId)
        end
    },

    ---
    -- Allows to extend or override built-in tooltips
    -- @module Tooltips
    -- @context player
    interfaceName = 'Tooltips',
    interface = {
        version = 1,
        --- Create the appropriate tooltip for the given object or record id
        -- @function [parent=#Tooltips] createTooltip
        -- @param #any objOrId Either a @{openmw.core#GameObject} or a string record ID
        -- @return #Tooltip
        createTooltip = function(objOrId) return createTooltip(objOrId) end,

        --- Get the object being used for the current tooltip
        -- @function [parent=#Tooltips] tooltipObject
        -- @return #any objOrId Either a @{openmw.core#GameObject}, a string record ID, or nil if no object is currently the tooltip object
        tooltipObject = function() return tooltipObject or tooltipRecordId end,

        --- Sets the current tooltip object
        -- @function [parent=#Tooltips] setTooltipObject
        -- @param #any objOrId Either a @{openmw.core#GameObject} or a string record ID
        setTooltipObject = setTooltipObject,

        --- Adds a handler for creating tooltips. Receives a @{#Tooltip} as its only parameter
        -- Note that this handler is called whenever createTooltip() is invoked. You can check if the call corresponds
        -- to the regular mouse/world focus tooltip by checking if the tooltips object or recordId equals @{#Tooltips.tooltipObject}
        -- @function [parent=#Tooltips] addCreateTooltipHandler
        -- @param #function handler The handler.
        addCreateTooltipHandler = function(handler)
            createTooltipHandlers[#createTooltipHandlers+1] = handler
        end,
        --- Adds a handler for when a tooltip is destroyed. Does not receive any parameters
        -- Note that this handler is only called when the built-in tooltip is destroyed.
        -- @function [parent=#Tooltips] addDestroyTooltipHandler
        -- @param #function handler The handler.
        addDestroyTooltipHandler = function(handler)
            destroyTooltipHandlers[#destroyTooltipHandlers+1] = handler
        end,

        --- A list of all built-in tooltip contents. use view(I.Tooltips.CONTENT) in luap in the in-game console to see the full list.
        -- @field [parent=#Tooltips] #table CONTENT
        CONTENT = Tooltips.CONTENT,
    }
}
