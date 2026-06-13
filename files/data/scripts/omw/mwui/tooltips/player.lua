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
local storage = require('openmw.storage')
local Tooltips = require('scripts.omw.mwui.tooltips.tooltips')
local settings = require('scripts.omw.mwui.tooltips.settings')
settings.registerPage()

---
-- Table of possible base tooltip types
-- @type TooltipType
-- @field #string ActiveSpellEffect Active spell effect tooltip. Key must be the record ID of a magic effect.
-- @field #string Attribute Attribute tooltip. Attribute must be a valid attribute record id
-- @field #string BirthSign BirthSign tooltip. Key must be a valid types.Player.birthSigns record id
-- @field #string Caption Caption tooltip. Displays the caption as plain text.
-- @field #string CaptionOneLine Caption one-line tooltip. Displays the caption as plain text, never breaking the text across lines.
-- @field #string Class Class tooltip. Key must be a valid types.NPC.classes record id
-- @field #string Faction Faction tooltip. Key must be a valid core.factions record id
-- @field #string HandToHand HandToHand tooltip. By default replaces the icon when the player is a werewolf.
-- @field #string Level Level tooltip. Shows info about the player's current level progression
-- @field #string MagicEffect MagicEffect tooltip. Key must be a valid magic effect record id
-- @field #string MapMarker Map marker tooltip. Caption is the marker text, and may optionally include a list of notes.
-- @field #string None
-- @field #string Object Object tooltip. A tooltip derived from a specific object instance. object must be set.
-- @field #string Race Race tooltip. Key must be a valid types.NPC.races record id
-- @field #string Record Record tooltip. A tooltip derived from a record. Key must be a valid record id of one of the types in @{openmw.types}
-- @field #string Skill Skill tooltip. Skill must be a valid skill record id. Omits skill progress if simplified = true
-- @field #string Specialization Specialization tooltip. This is the tooltip that appears detailing the specializations. Key must be a valid specialization.
-- @field #string Spell Spell tooltip. Key must be a valid spell record id. Omits casting cost if simplified = true
-- @field #string Stat Stat tooltip. This is the tooltip that appears when hovering over player stats in the stats menu. Key must be a valid key into types.Actor.stats.dynamic

---
-- Table of information defining a tooltip
-- @type Tooltip
-- @field #TooltipType type Tooltip type.
-- @field #string key (Optional) key defining specifics of the tooltip. See @{#TooltipType}
-- @field #string object (Optional) object to construct a tooltip from, when type = @{#TooltipType.Object}.
-- @field #string caption (Optional) caption, used by @{#TooltipType.MapMarker} and @{#TooltipType.Caption}
-- @field #list<#string> notes (Optional) notes, used by @{#TooltipType.MapMarker}.
-- @field #table layout (Optional) layout. If set, this layout is used directly.
-- @field #boolean simplified (Optional) If set, tooltip should omit object instance/player specific information such as skill progression. By default only affects skill tooltips which omit level progression, and spell tooltips which omit casting cost.

local createTooltipHandlers = {}
local destroyTooltipHandlers = {}
local actorCombatTargets = {}
local tooltipElement = nil
local tooltip = nil

local boxTemplateNormal = I.MWUI.templates.boxSolid
local boxTemplateOwned =  auxUi.deepLayoutCopy(I.MWUI.templates.boxSolid)
boxTemplateOwned.content[1].props.color = util.color.rgb(0.15, 0, 0)
boxTemplateOwned.content[1].props.alpha = 1.0


local tooltipsSection = storage.globalSection('OMWUITooltips')

local showOwnedObjects = false

local function updateSettings()
    local showOwned = tooltipsSection:get('showOwned')
    local showOwnedTooltips = (showOwned == 'Tooltip') or (showOwned == 'TooltipAndCrosshair')
    local showOwnedCrosshair = (showOwned == 'Crosshair') or (showOwned == 'TooltipAndCrosshair')
    showOwnedObjects = showOwnedTooltips

    core._setShowOwnedObjectCrosshair(showOwnedCrosshair)
end
updateSettings()
tooltipsSection:subscribe(async:callback(updateSettings))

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

        return not (isKnockedOut(obj) or self.controls.sneak)
    end

    if isOwned(obj) then
        return false
    end

    return obj.recordid ~= 'stolen_goods'
end

local function createTooltipLayout(tooltip)
    local layout = nil
    local func = Tooltips.dispatch[tooltip.type]
    if func then
        layout = func(tooltip)
    end
    if layout then
        local template = boxTemplateNormal
        if showOwnedObjects and not isAllowedToUse(tooltip.object) then
            template = boxTemplateOwned
        end

        tooltip.layout = {
            template = template,
            content = ui.content{{
                template = I.MWUI.templates.paddingTooltip,
                content = ui.content{layout}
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

local function destroyTooltip(tooltip)
    if tooltip then
        auxUtil.callEventHandlers(destroyTooltipHandlers, tooltip)
    end
end

local function clear()
    if tooltip then
        I.Tooltips.destroyTooltip(tooltip)
        if tooltipElement then
            tooltipElement:destroy()
            tooltipElement = nil
        end
    end
    tooltip = nil
    tooltipElement = nil
end

local function onUpdate()
    updatePosition()
end

local function setTooltip(newTooltip)
    clear()
    if newTooltip and newTooltip.type ~= I.Tooltips.TYPE.None then
        tooltip = newTooltip
        if not tooltip.layout then
            I.Tooltips.createTooltipLayout(tooltip)
        end
        if newTooltip.layout then
            tooltipElement = ui.create(tooltip.layout)
            updatePosition()
        end
    end
end

---
-- Allows to extend or override built-in tooltips
-- @module Tooltips
-- @context player
-- @usage require('openmw.interfaces').Crimes
--
-- @usage
-- -- An example handler that adds faction info to NPCs
-- I.Tooltips.addCreateTooltipHandler(function(tooltip)
-- if tooltip.type == I.Tooltips.TYPE.Object and types.NPC.objectIsInstance(tooltip.object) then
--     local flex = tooltip.layout.content[1].content[1]
--     local factions = types.NPC.getFactions(tooltip.object)
--     for _, factionId in pairs(factions) do
--         local faction = core.factions.record(factionId)
--         local rank = faction.ranks[types.NPC.getFactionRank(tooltip.object, factionId)]
--         flex.content:add{
--             template = I.MWUI.templates.textNormal,
--             props = {
--                 text = rank.name..', '..faction.name
--             },
--         }
--     end
-- end
-- end)
--
-- @usage
-- -- An example of creating a layout that displays a tooltip when moused over
-- local tooltipEvents = {
--     focusGain = async:callback(function(_, layout)
--         I.Tooltips.setTooltip{
--             type = I.Tooltips.TYPE.Spell,
--             key = layout.userData.spellId,
--         }
--     end),
--     focusLoss = async:callback(function(layout)
--         I.Tooltips.setTooltip(nil)
--     end),
-- }
--
-- local function spellNameWithTooltip(spellId)
--     local spell = core.magic.spells.record(spellId)
--     return {
--         template = I.MWUI.templates.textNormal,
--         props = {text = spell.name},
--         events = tooltipEvents,
--         userData = {spellId = spellId},
--     }
-- end
--
-- local element = ui.create{
--     template = I.MWUI.templates.boxSolid,
--     props = {visible = true},
--     layer = 'MainMenu',
--     content = ui.content{{
--         type = ui.TYPE.Flex,
--         content = ui.content{
--             spellNameWithTooltip('fireball'),
--             spellNameWithTooltip('feather'),
--             spellNameWithTooltip('levitate'),
--         },
--     }}
-- }

return {
    engineHandlers = {
        onUpdate = onUpdate,
        _tooltipInfoChanged = function(data)
            I.Tooltips.setTooltip(data)
        end
    },
    interfaceName = 'Tooltips',
    interface = {
        version = 1,
        --- Instantiates the tooltip by filling in the layout member. This invokes create tooltip handlers.
        -- Note that if you use this function to create a tooltip you should also call @{#Tooltips.destroyTooltip} when done with the tooltip, to let handlers know.
        -- @function [parent=#Tooltips] createTooltipLayout
        -- @param #Tooltip tooltip The tooltip.
        createTooltipLayout = createTooltipLayout,

        --- invokes destroy tooltip handlers to let handlers know the tooltip has been destroyed.
        -- Note that this function does not free any resources, it is used only to signal to handlers that
        -- this tooltip will be destroyed
        -- @function [parent=#Tooltips] destroyTooltip
        -- @param #Tooltip tooltip The tooltip.
        destroyTooltip = destroyTooltip,

        --- Get the current tooltip. May be nil if no tooltip is currently shown.
        -- @function [parent=#Tooltips] tooltipInfo
        -- @return #Tooltip
        currentTooltip = function() return tooltip end,

        --- Sets the current tooltip. If layout is not set, invokes @{#Tooltips.createTooltipLayout} to fill in the layout.
        -- Note that the effect of this call is not permanent, the tooltip will be replaced the next time tooltip would have normally changed or the next time
        -- setTooltip() is called.
        -- @function [parent=#Tooltips] setTooltip
        -- @param #Tooltip tooltip
        setTooltip = setTooltip,

        --- Adds a handler for creating tooltips. Receives a @{#Tooltip} as its only parameter
        -- Note that this handler is called whenever createTooltipLayout() is invoked. You can check if the call corresponds
        -- to the current tooltip by checking if it is equal to @{#Tooltips.currentTooltip}
        -- @function [parent=#Tooltips] addCreateTooltipHandler
        -- @param #function handler The handler.
        addCreateTooltipHandler = function(handler)
            createTooltipHandlers[#createTooltipHandlers+1] = handler
        end,
        --- Adds a handler for when a tooltip is destroyed. Receives a @{#Tooltip} as its only parameter
        -- Note that this handler is only called when the built-in tooltip is destroyed.
        -- @function [parent=#Tooltips] addDestroyTooltipHandler
        -- @param #function handler The handler.
        addDestroyTooltipHandler = function(handler)
            destroyTooltipHandlers[#destroyTooltipHandlers+1] = handler
        end,

        --- A list of all built-in tooltip contents. use view(I.Tooltips.CONTENT) in luap in the in-game console to see the full list.
        -- These are the names of layouts within the tooltips, to be used to index into content by name
        -- @field [parent=#Tooltips] #table CONTENT
        CONTENT = Tooltips.CONTENT,

        --- A list of all built-in tooltip types.
        -- @field [parent=#Tooltips] #list<#TooltipType> TYPE
        TYPE = Tooltips.TYPE,
    },

    eventHandlers = {
        OMWMusicCombatTargetsChanged = function(data)
            actorCombatTargets[data.actor.id] = data.targets
        end
    }
}
