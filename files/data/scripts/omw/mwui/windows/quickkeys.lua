local ambient = require('openmw.ambient')
local ui = require('openmw.ui')
local input = require('openmw.input')
local util = require('openmw.util')
local auxUi = require('openmw_aux.ui')
local storage = require('openmw.storage')
local core = require('openmw.core')
local I = require('openmw.interfaces')
local utils = require('scripts.omw.mwui.util.utils')
local constants = require('scripts.omw.mwui.constants')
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

local l10nContext = core.l10n('OMWEngine')

local QuickKeys = {
}

QuickKeys.TYPE = {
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
    -- Stores nothing besides type
    HandToHand = 'HandToHand',
}

function QuickKeys:setItem(index, item)
    self[index] = {
        type = self.TYPE.Inventory,
        item = item,
        -- Save the recordId separately so we can fall back on the next stack
        -- if the current instance disappears from inventory
        recordId = item.recordId,
    }
end

function QuickKeys:setMagicItem(index, item)
    self[index] = {
        type = self.TYPE.MagicItem,
        item = item,
        -- Save the recordId separately so we can fall back on the next stack
        -- if the current instance disappears from inventory
        recordId = item.recordId,
    }
end

function QuickKeys:setSpell(index, id)
    self[index] = {
        type = self.TYPE.Spell,
        recordId = id,
    }
end

function QuickKeys:setHandToHand(index)
    self[index] = {
        type = self.TYPE.HandToHand,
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
    if favorite.type ~= QuickKeys.TYPE.HandToHand then
        return utils.getAnyRecord(favorite.recordId) ~= nil
    end
    return true
end
local function getItem(favorite)
    -- First try the originally assigned instance
    local item = favorite.item
    if item and item:isValid() and utils.itemIsInInventory(me.object, item) then
        return item
    end
    -- Original instance no longer exists, find the next item
    -- TODO: In order of condition/charge ?
    return utils.findNextItemInInventory(me.object, favorite.recordId)
end

function QuickKeys:activate(index)
    local favorite = self[index]
    if not favorite then
        return
    end

    if favorite.type == QuickKeys.TYPE.Inventory or favorite.type == QuickKeys.TYPE.MagicItem then
        local item = getItem(favorite)
        if not item then
            ui.showMessage(l10nContext('QuickMenuYouNoLongerHave', {name = utils.getItemName(favorite.recordId)}))
            return
        end
        if favorite.type == QuickKeys.TYPE.Inventory then
            utils.useFromInventory(me, item)
            if item.type == types.Weapon or item.type == types.Probe or item.type == types.Lockpick then
                Actor.setStance(me, Actor.STANCE.Weapon)
            end
        end

        if favorite.type == QuickKeys.TYPE.MagicItem then
            Actor.setSelectedEnchantedItem(me, item)
            Actor.setStance(me, Actor.STANCE.Spell)
        end
    end

    if favorite.type == QuickKeys.TYPE.HandToHand then
        local equipment = Actor.getEquipment(me)
        equipment[Actor.EQUIPMENT_SLOT.CarriedRight] = nil
        Actor.setEquipment(me, equipment)
        Actor.setStance(me, Actor.STANCE.Weapon)
    end

    if favorite.type == QuickKeys.TYPE.Spell then
        if Actor.spells(me.object)[favorite.recordId] == nil then
            ui.showMessage(l10nContext('QuickMenuYouNoLongerHave', {name = utils.getItemName(favorite.recordId)}))
            return
        end
        Actor.setSelectedSpell(me, favorite.recordId)
        Actor.setStance(me, Actor.STANCE.Spell)
    end
end

function QuickKeys:load(data)
    for k, v in pairs(data.quickKeys or {}) do
        if v.type == QuickKeys.TYPE.HandToHand or utils.getAnyRecord(v.recordId) ~= nil then
            self[k] = v
        else
            print('Warning: Clearing Quick Key at index '..tostring(k)..': assigned record "'..tostring(v.record)..'" no longer exists.')
        end
    end
end

function QuickKeys:save(data)
    local out = {}
    for i = 1, 10 do
        out[i] = self[i]
    end
    data.quickKeys = out
end

local favicons = {}

local function favicon(index, cb)
    local favorite = QuickKeys[index] or tostring(index)
    local content = ui.content{}
    if type(favorite) == 'table' then
        local favicon = favicons[index]
        if not favicon then
            favicon = I.MWUI.widgets.framedIcon{
                props = {
                    shadowed = true,
                }
            }
            favicons[index] = favicon
        end
        local iconTex = utils.getUnarmedIcon()
        local frameType = I.MWUI.widgets.ICON_FRAME_TYPE.None
        local enchanted = false
        if favorite.type == QuickKeys.TYPE.Spell then
            frameType = I.MWUI.widgets.ICON_FRAME_TYPE.QuickItemMagic
            iconTex = utils.getSpellIcon(favorite.recordId)
            -- we need a different variant of this texture for the favicon
            local i = iconTex:match(".*()/")
            iconTex = iconTex:sub(1, i) .. "b_" .. iconTex:sub(i + 1)
        elseif favorite.type == QuickKeys.TYPE.MagicItem then
            frameType = I.MWUI.widgets.ICON_FRAME_TYPE.QuickItemMagic
            iconTex = utils.getItemIcon(favorite.recordId)
            enchanted = true
        elseif favorite.type == QuickKeys.TYPE.Inventory then
            frameType = I.MWUI.widgets.ICON_FRAME_TYPE.QuickItemInventory
            iconTex = utils.getItemIcon(favorite.recordId)
            enchanted = utils.describe(favorite.recordId).enchantment ~= nil
        end
        local resource = ui.texture{path = iconTex}
        favicon.props.resource = resource
        favicon.props.frameType = frameType
        favicon.props.enchanted = enchanted
        favicon:update()
        content:add(favicon.element)
    elseif type(favorite) == 'string' then
        local text = {
            template = I.MWUI.templates.textNormal,
            props = {
                text = favorite,
                -- The font is not perfectly centered, so offset it a bit so the result looks centered.
                position = V2(27, 27),
                anchor = V2(0.5, 0.5),
            }
        }
        content:add(text)
    else
        print('Unexpected favorite type: '..tostring(type(favorite))..': '..tostring(favorite))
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
        events = {
            buttonCallback = async:callback(function()
                ambient.playSound('menu click')
            end),
            mouseRelease = async:callback(function()
                cb()
            end),
        },
    }

    local tooltipTarget = favorite.item or favorite.recordId
    if tooltipTarget then
        I.Tooltips.addTooltip(layout, tooltipTarget)
    end
    return layout
end

-- Default to the same number of rows and columns as the regular quick keys
local QuickKeysMenu = {
    gridSize = V2(5, 2),
}

function QuickKeysMenu:clickedInventory()
    I.MWUI.modals.itemSelect{
        props = {
            header = l10nContext('QuickMenuItemSelectTitle'),
        },
        events = {
            selected = function(item)
                if not self.currentIndex then warn('QuickItem BUG: No index set') return end
                if item then
                    QuickKeys:setItem(self.currentIndex, item)
                    self:update()
                end
            end,
            canceled = function()
            end,
        }
    }
end

function QuickKeysMenu:clickedMagic()
    I.MWUI.modals.spellSelect{
        props = {
            header = l10nContext('QuickMenuMagicSelectTitle'),
            selected = Actor.getSelectedEnchantedItem(me) or Actor.getSelectedSpell(me).id
        },
        events = {
            selected = function(spellOrItem)
                if not self.currentIndex then warn('QuickItem BUG: No index set') return end
                if spellOrItem then
                    QuickKeys:setMagic(self.currentIndex, spellOrItem)
                    self:update()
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
        QuickKeys:setHandToHand(10)
    end
    self:update()
end

function QuickKeysMenu:clickedItem(index)
    self.currentIndex = index
    I.MWUI.modals.buttonsVertical{
        header = l10nContext'QuickMenuTypeDialogueHeader',
        options = {
            [1] = l10nContext'QuickMenuItemButton',
            [2] = l10nContext'QuickMenuMagicButton',
            [3] = l10nContext'QuickMenuDeleteButton',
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
    I.UI.removeMode(I.UI.MODE.QuickKeysMenu)
end

function QuickKeysMenu:update()
    local favicons = {}
    local num = self.gridSize.x * self.gridSize.y
    if self.faviconGrid.content then
        for _, layout in ipairs(self.faviconGrid.content) do
            I.Tooltips.removeTooltip(layout)
        end
    end
    for i = 1, num, 1 do
        favicons[#favicons + 1] = favicon(i, function()
            self:clickedItem(i)
        end)
    end
    self.faviconGrid.content = ui.content(favicons)
    self.faviconGrid:update()
    self.element:update()
end

function QuickKeysMenu:init()
    local interval = {
        props = {
            size = util.vector2(1, constants.border * 4)
        }
    }
    self.faviconGrid = I.MWUI.widgets.grid{
        name = 'faviconGrid',
        props = {
            gridSize = self.gridSize,
            cellSize = V2(60, 60),
            rowMajor = true,
            spacing = V2(8, 8),
        },
    }
    self.layout = {
        template = I.MWUI.templates.boxTransparentThick,
        name = 'QuickItemsMenu',
        layer = 'Windows',
        props = {
            position = getScreenCenter(),
            anchor = V2(0.5, 0.5),
            visible = false,
        },
        content = ui.content{{
            name = 'MainWidget',
            type = ui.TYPE.Widget,
            props = {
                size = V2(372, 232),
            },
            content = ui.content{{
                type = ui.TYPE.Flex,
                name = 'VerticalFlex',
                props = {
                    --size = V2(358, 232),
                    autoSize = true,
                    arrange = ui.ALIGNMENT.Center,
                    position = V2(8, 7),
                },
                content = ui.content{
                    {
                        type = ui.TYPE.Text,
                        template = I.MWUI.templates.textNormal,
                        props = {
                            textAlignH = ui.ALIGNMENT.Center,
                            textAlignV = ui.ALIGNMENT.Center,
                            text = l10nContext('QuickMenuTitle'),
                            textSize = 16,
                            autoSize = false,
                            size = V2(354,18),
                            textColor = constants.normalColor,
                        },
                    },
                    {
                        type = ui.TYPE.TextEdit,
                        props = {
                            text = l10nContext('QuickMenuInstruc'),
                            textSize = 16,
                            autoSize = true,
                            size = V2(334, 0),
                            multiline = true,
                            wordWrap = true,
                            readOnly = true,
                            textColor = constants.normalColor,
                        },
                    },
                    interval,
                    self.faviconGrid.element,
                    interval,
                    {
                        type = ui.TYPE.Flex,
                        props = {
                            size=V2(330,28),
                            autoSize = false,
                            arrange = ui.ALIGNMENT.End,
                        },
                        content = ui.content{
                            I.MWUI.widgets.button{
                                name = 'okButton',
                                props = {
                                    text = core.l10n('Interface')('OK')
                                },
                                events = {
                                    buttonCallback = async:callback(function()
                                        self:clickedOK()
                                    end)
                                }
                            }.element,
                        },
                    },
                }
            }},
        }},
    }

    self.element = ui.create(self.layout)
    self:update()
end

function QuickKeysMenu:setVisible(visible)
    self.layout.props.visible = visible
    self:update()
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
    -- TODO: Disable engine quick keys
    -- These fire after the engine qui
    if id < input.ACTION.QuickKey1 or id > input.ACTION.QuickKey10 then
        return
    end
    QuickKeys:activate(id - input.ACTION.QuickKey1 + 1)
end

return {
    engineHandlers = {
        onInputAction = onInputAction,
        onSave = function()
            local data = {}
            QuickKeys:save(data)
            return data
        end,
        onLoad = function(data)
            if data then
                QuickKeys:load(data)
                QuickKeysMenu:update()
            else
                -- TODO: Make a secret function to extract and then delete the engine
                -- quick keys
            end
        end,
        onInit = function()
            local compatData = ui._compatibilityQuickKeysData()
            if compatData then
                for _, compatQuickKey in ipairs(compatData) do
                    local type = compatQuickKey.type
                    local id = compatQuickKey.id
                    local index = compatQuickKey.index
                    if compatQuickKey.type == QuickKeys.TYPE.Inventory then
                        QuickKeys:setItem(index, utils.findNextItemInInventory(me.object, id))
                    elseif compatQuickKey.type == QuickKeys.TYPE.MagicItem then
                        QuickKeys:setMagicItem(index, utils.findNextItemInInventory(me.object, id))
                    elseif compatQuickKey.type == QuickKeys.TYPE.Spell then
                        QuickKeys:setSpell(index, id)
                    elseif compatQuickKey.type == QuickKeys.TYPE.HandToHand then
                        QuickKeys:setHandToHand(index)
                    end
                end
            end
        end
    },
    eventHandlers = {
    },
        -- TODO: docs
    interfaceName = 'QuickKeys',
    interface = {
        version = 1,
        setHandToHand = function(index) QuickKeys:setHandToHand(index) end,
        setMagicItem = function(index, itemOrId) QuickKeys:setMagicItem(index, itemOrId) end,
        setSpell = function(index, spellId) QuickKeys:setSpell(index, spellId) end,
        setItem = function(index, itemOrId) QuickKeys:setItem(index, itemOrId) end,
        -- Note: Does NOT automatically reset index 10 to handToHand
        unset = function(index) QuickKeys:clear(index) end,
        get = function(index) return QuickKeys[index] end,
        activate = function(index) return QuickKeys:activate(index) end,
        QUICK_KEY_TYPE = QuickKeys.TYPE,
    }
}
