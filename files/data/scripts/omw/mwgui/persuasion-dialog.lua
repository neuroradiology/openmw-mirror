local ui = require('openmw.ui')
local util = require('openmw.util')
local I = require('openmw.interfaces')
local DC = require('omw.mechanics.dialoguecontroller')
local auxUi = require('openmw_aux.ui')
local types = require('openmw.types')
local core = require("openmw.core")
local async = require("openmw.async")
local input = require("openmw.input")

local overrideLeft = function(t1, t2)
    if t2 == nil then
        return t1
    end

    for k, v in pairs(t2) do
        t1[k] = v
    end

    return t1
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

local function Column(items, props)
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
        props = overrideLeft({
            autoSize = true,
        }, props),
        external = { grow = 1 },
        content = ui.content(tab)
    }
end

local Row = function (items, props)
    if props == nil then
        props = {}
    end
    return Column(items, overrideLeft(props, { horizontal = true }))
end



local function PersuasionModal(npc, playerGold, cancelRef)
    local title = core.getGMST("sPersuasionMenuTitle")

    local sandTextButton = function(str, args)
        local template = nil
        if args.disabled then
            template = I.MWUI.templates.disabled
        end

        local text = ui.create {
            type = ui.TYPE.Text,
            template = I.MWUI.templates.textNormal,
            name = args.name,
            props = {
                text = str,
                textSize = 18
                --needFocus = needFocus Can't set needFocus and define focus handlers - it breaks DelayedActions queue
            },
            events = {
                mouseClick = args.onClick
            }
        }

        local toggleFocus = function(focus)
            return function()
                print("focus" .. tostring(focus))
                if focus then
                    text.layout.template = I.MWUI.templates.textHeader
                else
                    text.layout.template = I.MWUI.templates.textNormal
                end

                text:update()
            end
        end

        --if (not needFocus) then
        text.layout.events.focusGain = async:callback(toggleFocus(true))
        --end
        text.layout.events.focusLoss = async:callback(toggleFocus(false))
        --text.layout.props.needFocus = needFocus

        return {
            type = ui.TYPE.Container,
            template = template,
            content = ui.content({text})
        }
    end

    local clickHandler = function (persuasionType)
        return async:callback(function()
            I.DialogueController.persuade(npc, persuasionType)
        end)
    end

    local PersuasionType = I.DialogueController.PersuasionType
    local admireButton = sandTextButton(core.getGMST("sAdmire"), { onClick = clickHandler(PersuasionType.PT_Admire), name = "AdmireButton" })
    local intimidateButton = sandTextButton(core.getGMST("sIntimidate"), { onClick = clickHandler(PersuasionType.PT_Intimidate), name = "IntimidateButton" })
    local tauntButton = sandTextButton(core.getGMST("sTaunt"), { onClick = clickHandler(PersuasionType.PT_Taunt), name = "TauntButton" })
    local gold10Button = sandTextButton(core.getGMST("sBribe 10 Gold"), { onClick = clickHandler(PersuasionType.PT_Bribe10), disabled = playerGold < 10, name = "Bribe10Button" })
    local gold100Button = sandTextButton(core.getGMST("sBribe 100 Gold"), { onClick = clickHandler(PersuasionType.PT_Bribe100), disabled = playerGold < 100, name = "Bribe100Button" })
    local gold1000Button = sandTextButton(core.getGMST("sBribe 1000 Gold"), { onClick = clickHandler(PersuasionType.PT_Bribe1000), disabled = playerGold < 1000, name = "Bribe1000Button" })

    local main = {
        type = ui.TYPE.Container,
        props = {
            size = util.vector2(196, 120)
        },
        template = I.MWUI.templates.boxTransparent,
        content = ui.content({Column({admireButton, intimidateButton, tauntButton, gold10Button, gold100Button, gold1000Button}, { size = util.vector2(196, 120) })})
    }

    local header =  {
        name = "header",
        type = ui.TYPE.Text,
        template = I.MWUI.templates.textHeader,
        props = {
            text = title,
            autoSize = false,
            textSize = 18,
            textAlignH = ui.ALIGNMENT.Center,
            textAlignV = ui.ALIGNMENT.Center,
            size = util.vector2(220, 24)
        }
    }

    local goldAmount = {
        type = ui.TYPE.Text,
        template = I.MWUI.templates.textNormal,
        props = {
            text = core.getGMST("sGold") .. ": " .. playerGold,
            --autoSize = true,
            textSize = 18,
            textAlignH = ui.ALIGNMENT.Start,
            textAlignV = ui.ALIGNMENT.Center,
            size = util.vector2(102, 24)
        },
        external = {
            grow = 2 --flex grow doesn't work :(
        }
    }

    local cancelButton = {
        type = ui.TYPE.Container,
        template = I.MWUI.templates.buttonBox,
        content = ui.content { Padding({
            type = ui.TYPE.Text,
            template = I.MWUI.templates.textNormal,
            props = {
                text = core.getGMST("sCancel"), --what about value="#{Interface:Cancel}" ?
                --autoSize = true,
                textSize = 18
            },
            events = {
                mouseClick = async:callback(function() cancelRef.value()  end)
            },
            external = {
                grow = 1 --flex grow doesn't work :(
            }
        })}
    }

    local spacer = {
        type = ui.TYPE.Widget,
        props = {
            size = util.vector2(10, 0),
        },
        external = {
            grow = 1 --flex grow doesn't work :(
        }
    }
    local footer = Row({ goldAmount, spacer, cancelButton}, { size = util.vector2(102, 24), arrange = ui.ALIGNMENT.Center})

    local outer = {
        layer = 'Modal',
        type = ui.TYPE.Container,
        props = {
            relativePosition = util.vector2(0.5, 0.5),
            anchor = util.vector2(0.5, 0.5),
            size = util.vector2(220, 194)
        },
        template = I.MWUI.templates.boxTransparentThick,
        content = ui.content({ Column({header, main, footer}, { size = util.vector2(220, 200), arrange = ui.ALIGNMENT.Center, }) })
    }


    return outer
end


local PersuasionDialog = {
    open = function(player, npc)
        local inventory = types.Actor.inventory(player)
        local playerGold = inventory:countOf("gold_001")
        local cancelRef = {}
        local modal = PersuasionModal(npc, playerGold, cancelRef)

        local window = {
            layer = 'Windows',
            type = ui.TYPE.Window,
            props = {
                size = ui.layers[1].size,
                needFocus = true
            },
            events = {
                keyPress = async:callback(function(ev)
                    if ev.code == input.KEY.Escape then cancelRef.value() end
                end)
            },
            content = ui.content({modal})
        }
        local element = ui.create(window)
        element.layout.events.keyPress = async:callback(function(ev)
            print(ev.code)
            if ev.code == input.KEY.Escape then auxUi.deepDestroy(element) end
        end)

        cancelRef.value = function() auxUi.deepDestroy(element) end

        return element
    end

}

return PersuasionDialog
