local camera = require('openmw.camera')
local ui = require('openmw.ui')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local auxUtil = require('openmw_aux.util')
local I = require('openmw.interfaces')
local async = require('openmw.async')
local types = require('openmw.types')
local core = require('openmw.core')
local self = require('openmw.self')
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
local actorCombatTargets = {}
local tooltipElement = nil
local tooltipObject = nil
local tooltipRecordId = nil
local tooltip = nil

local boxTemplateNormal = I.MWUI.templates.boxSolid
local boxTemplateOwned =  auxUi.deepLayoutCopy(I.MWUI.templates.boxSolid)
boxTemplateOwned.content[1].props.color = util.color.rgb(0.15, 0, 0)
boxTemplateOwned.content[1].props.alpha = 1.0

-- TODO: These functions should probably be put somewhere more reusable.
local function isInCombat(obj)
    if not obj then
        return false
    end
    return actorCombatTargets[obj.id] and (#actorCombatTargets[obj.id] > 0)
end

local function isOwned(obj)
    if not obj then
        return false
    end

    local owner = obj.owner
    local isOwned = false
    local isFactionOwned = false
    if owner.recordId and owner.recordId ~= self.object.recordId then
        isOwned = true
    else
    end

    local faction = owner.factionId
    if faction then
        local rank = types.NPC.getFactionRank(self.object, owner.factionId)
        if rank == 0 then
            -- Not in faction.
            isFactionOwned = true
        else
            isFactionOwned = rank < (owner.factionRank or 0)
        end
    end

    return isFactionOwned or isOwned
end

local function isKnockedOut(obj)
    local isParalyzed = types.Actor.activeEffects(obj):getEffect(core.magic.EFFECT_TYPE.Paralyze) ~= 0
    local isDead = types.Actor.isDead(obj)
    local canMove = types.Actor.canMove(obj)
    -- If the actor can't move, but is neither paralyzed nor dead, then the actor must be knocked out
    return not canMove and not isDead and not isParalyzed
end

local function isAllowedToUse(obj)
    if not obj then
        return true
    end

    if types.Door.objectIsInstance(obj) and not types.Lockable.isLocked(obj) then
        return true
    end

    local record = obj.type.record(obj)

    -- This is the current engine implementation for detecting a bed, the following comment is copied from the engine:
    -- TODO: implement a better check to check if target is owned bed
    if types.Activator.objectIsInstance(obj) and string.sub(tostring(record.mwscript),1,3) ~= 'bed' then
        return true
    end

    if types.NPC.objectIsInstance(obj) then
        if types.Actor.isDead(obj) then
            return true
        end

        -- TODO: We should check whether the target is in combat here, but there's no API for it.
        -- if isInCombat(obj) then return true end

        return not (isKnockedOut(obj) or self.controls.sneak)
    end

    if isOwned(obj) then
        return false
    end

    return obj.recordid ~= 'stolen_goods'
end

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
        if Tooltips.types[objOrId.type] then
            Tooltips.types[objOrId.type](content, objOrId)
        end
    else
        for type, dispatch in pairs(Tooltips.types) do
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
        local isAllowed = isAllowedToUse(tooltipObject)

        local template = isAllowed and boxTemplateNormal or boxTemplateOwned

        tooltip.layout = {
            template = template,
            content = ui.content{{
                template = I.MWUI.templates.paddingTooltip,
                content = ui.content{flex}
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
    if (tooltipObject or tooltipRecordId) and not isInCombat(tooltipObject) then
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
    },

    eventHandlers = {
        OMWMusicCombatTargetsChanged = function(data)
            actorCombatTargets[data.actor.id] = data.targets
        end
    }
}
