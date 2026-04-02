local ambient = require('openmw.ambient')
local ui = require('openmw.ui')
local input = require('openmw.input')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local storage = require('openmw.storage')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local Templates = require('scripts.omw.mwui.templates.templates')
local utils = require('scripts.omw.mwui.util.utils')
local async = require('openmw.async')
local types = require('openmw.types')
local Actor = types.Actor
local me = require('openmw.self')

local function V2(v1, v2)
    return util.vector2(v1 or 0, v2 or 0)
end
local function getScreenCenter()
   return ui.screenSize() / 2
end

local settingsPageKey = 'DummyPage'
local settingsGroupKey = 'DummyGroup'
local l10nContext = core.l10n('OMWEngine')
local shouldRebuild = true
local shouldUpdate = false
local configMode = 'VrQuickKeysMenu'
local configLayer = configMode
ui.layers.insertAfter('MainMenu', configLayer, {interactive = true})

local QuickKeysMenu = Templates.Element:new{
    name = 'QuickKeysMenu',
    layer = configLayer,
    l10n = l10nContext,
}

local QuickKeys = {
}

QuickKeys.TYPES = {
    -- Anything selected from the inventory screen, including potions.
    -- Stores recordId + gameObject, defaulting to next item with the same recordId if gameObject is not in inventory.
    -- Enchanted items selected this way will be equipped, not cast or selected for spellcasting.
    Inventory = 'Inventory',
    -- Any item, selected from the magic menu
    -- Enchanted items will be equipped for casting if not already equipped.
    -- Stores recordId + gameObject, and defaults to next item with the same recordId if gameObject is not in inventory.
    MagicItem = 'MagicItem',
    -- Any spell, selected from the magic menu
    -- Stores spell record ID
    Spell = 'Spell',
    -- Unarmed combat
    -- Stores nothing besdies type
    Unarmed = 'Unarmed',
}

function QuickKeys:setInventoryItem(index, item)
    self[index] = {
        type = self.TYPES.Inventory,
        item = item,
        -- Save the recordId separately so we can fall back on the next stack
        -- if the current instance disappears from inventory
        recordId = item.recordId,
    }
end

function QuickKeys:setMagicItem(index, item)
    self[index] = {
        type = self.TYPES.MagicItem,
        item = item,
        -- Save the recordId separately so we can fall back on the next stack
        -- if the current instance disappears from inventory
        recordId = item.recordId,
    }
end

function QuickKeys:setSpell(index, id)
    self[index] = {
        type = self.TYPES.Spell,
        recordId = id,
    }
end

function QuickKeys:setUnarmed(index)
    self[index] = {
        type = self.TYPES.Unarmed,
    }
end

function QuickKeys:setMagic(index, spellOrItem)
    if type(spellOrItem) == 'string' then
        self:setSpell(index, spellOrItem)
    else
        self:setMagicItem(index, spellOrItem)
    end
end

function QuickKeys:clear(index)
    self[index] = nil
end

local function validate(favorite)
    if favorite.type == QuickKeys.TYPES.Inventory or favorite.type == QuickKeys.TYPES.MagicItem then
        -- First try the originally assigned instance
        local item = favorite.item
        if not utils.itemIsInInventory(me.object, item) then
            -- Original instance no longer exists, find the next item
            -- TODO: In order of condition/charge ?
            item = utils.findNextItemInInventory(me.object, favorite.recordId)
        end
        return item, item == nil
    end
    if favorite.type == QuickKeys.TYPES.Spell then
        return nil, Actor.spells(me.object)[favorite.recordId] == nil
    end
    return nil, false
end

function QuickKeys:activate(index)
    local favorite = self[index]
    if not favorite then
        return
    end

    local item, error = validate(favorite)
    if error then
        -- Print message and return
        print('Error!')
        return
    end

    if favorite.type == QuickKeys.TYPES.Inventory then
        utils.useFromInventory(me, item)
        if item.type == types.Weapon or item.type == types.Probe or item.type == types.Lockpick then
            Actor.setStance(me, Actor.STANCE.Weapon)
        end
    end

    if favorite.type == QuickKeys.TYPES.MagicItem then
        Actor.setSelectedEnchantedItem(me, item)
        Actor.setStance(me, Actor.STANCE.Spell)
    end

    if favorite.type == QuickKeys.TYPES.Unarmed then
        local equipment = Actor.getEquipment(me)
        equipment[Actor.EQUIPMENT_SLOT.CarriedRight] = nil
        Actor.setEquipment(me, equipment)
        Actor.setStance(me, Actor.STANCE.Weapon)
    end

    if favorite.type == QuickKeys.TYPES.Spell then
        Actor.setSelectedSpell(me, favorite.recordId)
        Actor.setStance(me, Actor.STANCE.Spell)
    end
end

function QuickKeys:load(data)
    for k, v in pairs(data.quickKeys or {}) do
        print('loading index '..tostring(k))
        self[k] = v
    end
    QuickKeysMenu:rebuild()
end

function QuickKeys:save(data)
    local out = {}
    for i = 1, 10 do
        print('saved index '..tostring(i))
        out[i] = self[i]
    end
    data.quickKeys = out
end

local function favicon(favorite, cb)
    local content = ui.content{}
    if type(favorite) == 'table' then
        local iconTex = utils.getUnarmedIcon()
        local frameType = Templates.FRAME_TYPE.None
        local enchanted = false
        if favorite.type == QuickKeys.TYPES.Spell then
            iconTex = utils.getSpellIcon(favorite.recordId)
            local i = iconTex:match(".*()/")
            iconTex = iconTex:sub(1, i) .. "b_" .. iconTex:sub(i + 1)
            frameType = Templates.FRAME_TYPE.QuickItemMagic
        elseif favorite.type == QuickKeys.TYPES.MagicItem then
            iconTex = utils.getItemIcon(favorite.recordId)
            frameType = Templates.FRAME_TYPE.QuickItemMagic
            enchanted = true
        elseif favorite.type == QuickKeys.TYPES.Inventory then
            iconTex = utils.getItemIcon(favorite.recordId)
            frameType = Templates.FRAME_TYPE.QuickItemInventory
            enchanted = utils.describe(favorite.recordId).enchantment ~= nil
        end
        content:add(Templates.framedIcon{
            icon = iconTex,
            frameType = frameType,
            enchanted = enchanted,
            shadowed = true,
        })
    else
        local text = Templates.textNormal(tostring(favorite))
        -- Should have been possible to use relativePosition = V2(0.5, 0.5) with anchor = V2(0.5, 0.5)
        -- to create centered text. But for some reason there's empty space above the font creating
        -- the impression that it's off center.
        text.props.position = V2(30, 27)
        text.props.anchor = V2(0.5, 0.5)
        content:add(text)
    end
    local layout = {
        template = I.MWUI.templates.box,
        --props = {
        --    position = position,
        --},
        content = ui.content{
            {
                type = ui.TYPE.Widget,
                props = {
                    size = V2(56, 56),
                },
                content = content
            },
        },
        events = Templates.clickEvents(cb),
    }

    local tooltipTarget = favorite.item or favorite.recordId
    if tooltipTarget then
        I.Tooltips.addTooltip(layout, tooltipTarget)
    end
    return layout
end

-- Default to the same number of rows and columns as the regular quick keys
QuickKeysMenu.rows = 2;
QuickKeysMenu.columns = 5;

function QuickKeysMenu:clickedInventory()
    I.MWUI.modals.itemSelection{
        props = {
            header = self.l10n('QuickMenuItemSelectTitle'),
        },
        events = {
            selected = function(item)
                if not self.currentIndex then warn('QuickItem BUG: No index set') return end
                if item then
                    QuickKeys:setInventoryItem(self.currentIndex, item)
                    self:rebuild()
                end
            end,
            canceled = function()
            end,
        }
    }
end

function QuickKeysMenu:clickedMagic()
    I.MWUI.modals.spellSelection{
        props = {
            header = self.l10n('QuickMenuMagicSelectTitle'),
        },
        events = {
            selected = function(spellOrItem)
                if not self.currentIndex then warn('QuickItem BUG: No index set') return end
                if spellOrItem then
                    QuickKeys:setMagic(self.currentIndex, spellOrItem)
                    self:rebuild()
                end
            end,
            canceled = function()
            end
        },
    }
end

function QuickKeysMenu:clickedCancel()
    if not self.currentIndex then warn('QuickItem BUG: No index set') return end
    -- Nothing to do
end

function QuickKeysMenu:clickedDelete()
    if not self.currentIndex then warn('QuickItem BUG: No index set') return end
    QuickKeys:clear(self.currentIndex)
    if self.currentIndex == 10 then
        QuickKeys:setUnarmed(10)
    end
    self:rebuild()
end

function QuickKeysMenu:clickedItem(index)
    self.currentIndex = index
    I.MWUI.modals.buttonsVertical{
        l10n = l10nContext,
        header = 'QuickMenuTypeDialogueHeader',
        options = {
            [1] = 'QuickMenuItemButton',
            [2] = 'QuickMenuMagicButton',
            [3] = 'QuickMenuDeleteButton',
        },
        cb = function(i)
            if i == 1 then
                self:clickedInventory()
            elseif i == 2 then
                self:clickedMagic()
            elseif i == 3 then
                self:clickedDelete()
            end
        end
    }
end

function QuickKeysMenu:clickedOK()
    print('Clicked OK')
    I.UI.removeMode(I.UI.MODE.QuickKeysMenu)
end

function QuickKeysMenu:rebuild()
    local favicons = {}
    local num = self.rows * self.columns
    for i = 1, num, 1 do
        favicons[#favicons + 1] = favicon(QuickKeys[i] or tostring(i), function()
            self:clickedItem(i)
        end)
    end
    local content = ui.content{
        self:text{
            template = I.MWUI.templates.textNormal,
            props = {
                textAlignH = ui.ALIGNMENT.Center,
                textAlignV = ui.ALIGNMENT.Center,
                text = "QuickMenuTitle",
                textSize = 16,
                autoSize = false,
                size = V2(354,18),
            },
        },
        self:textEdit{
            template = I.MWUI.templates.textParagraph,
            props = {
                text = 'QuickMenuInstruc',
                textSize = 16,
                autoSize = true,
                size = V2(334, 0),
                multiline = true,
                wordWrap = true,
                readOnly = true,
            },
        },
        self:interval(),
        Templates.widgetGrid{
            widgets = favicons,
            columns = self.columns,
            rows = self.rows,
            size = V2(60, 60),
            padding = 8,
            rowMajor = true,
        },
        self:interval(),
        {
            type = ui.TYPE.Flex,
            props = {
                size=V2(330,28),
                autoSize = false,
                arrange = ui.ALIGNMENT.End,
            },
            content = ui.content{
                self:buttonLayout{
                    name = 'okButton',
                    l10n = 'Interface',
                    text = 'OK',
                    cb = function()
                        self:clickedOK()
                    end
                }
            },
        },
    }

    self.props.position = getScreenCenter()
    self.props.anchor = V2(0.5, 0.5)

    local layout = {
        template = I.MWUI.templates.boxTransparentThick,
        content = ui.content{{
            type = ui.TYPE.Widget,
            props = {
                size = V2(372, 232),
            },
            content = ui.content{{
                type = ui.TYPE.Flex,
                content = content,
                props = {
                    --size = V2(358, 232),
                    autoSize = true,
                    arrange = ui.ALIGNMENT.Center,
                    position = V2(8, 7),
                },
            }},
        }},
    }
    self:setContent(ui.content{layout})
end

function QuickKeysMenu:init()
    self:rebuild()
end

function QuickKeysMenu:setRows(n)
    if n ~= self.rows then
        self.rows = n
        self:rebuild()
    end
end

function QuickKeysMenu:setColumns(n)
    if n ~= self.rows then
        self.rows = n
        self:rebuild()
    end
end

QuickKeysMenu:init()

local register = function() I.UI.registerWindow(I.UI.WINDOW.QuickKeys,
    function()
        QuickKeysMenu:setVisible(true)
    end,
    function()
        QuickKeysMenu:setVisible(false)
    end
) end
register()

local function onInputAction(id)
    if id < input.ACTION.QuickKey1 or id > input.ACTION.QuickKey10 then
        return
    end
    QuickKeys:activate(id - input.ACTION.QuickKey1 + 1)
end

return {
    engineHandlers = {
        onUpdate = function()
            QuickKeysMenu:onUpdate()
        end,
        onInputAction = onInputAction,
        onSave = function()
            local data = {}
            QuickKeys:save(data)
            print('save game: '..tostring(data))
            return data
        end,
        onLoad = function(data)
            print('load game: '..tostring(data))
            if data then
                QuickKeys:load(data)
            else
                -- TODO: Make a secret function to extract and then delete the engine
                -- quick keys
            end
        end
    },
    eventHandlers = {
    },
        -- TODO
    --interfaceName = 'OffHandHud',
    --interface = {
--        version = 1,
  --  }
}
