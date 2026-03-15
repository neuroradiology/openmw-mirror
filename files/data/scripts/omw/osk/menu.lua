local ui = require('openmw.ui')
local input = require('openmw.input')
local util = require('openmw.util')
local storage = require('openmw.storage')
local core = require('openmw.core')

local settingsGroup = storage.playerSection('SettingsOMWControls')
local l10n = core.l10n('OMWKeyboard')

local specialKeys = {
    { labelKey = 'oskShift', shiftLabelKey = 'oskShiftActive', span = 2, type = 'shift' },
    { labelKey = 'oskSpace',  span = 4, type = 'space' },
    { labelKey = 'oskBackspace', span = 2, type = 'backspace' },
    { labelKey = 'oskDone',   span = 2, type = 'done' },
}

local whiteTexture = ui.texture { path = 'white' }

-- Colors
local bgColor = util.color.rgba(0.02, 0.02, 0.02, 0.92)
local borderColor = util.color.rgba(0.06, 0.06, 0.06, 1)
local keyColor = util.color.rgba(0.17, 0.17, 0.17, 1)
local keyHighlightColor = util.color.rgba(0.4, 0.3, 0.08, 1)
local highlightBorderColor = util.color.rgba(0.55, 0.42, 0.12, 1)
local textNormalColor = util.color.rgba(0.85, 0.78, 0.6, 1)
local textHighlightColor = util.color.rgba(1, 0.95, 0.8, 1)
local specialKeyColor = util.color.rgba(0.13, 0.13, 0.15, 1)

-- Layout dimensions (must fit 640x480)
local CELL_W = 60       -- width per grid column
local CELL_H = 42       -- height per grid row
local KEY_INSET = 1      -- border around each key face
local COLS = 10
local NUM_ROWS = 5       -- 4 regular + 1 special
local PAD = 8            -- outer padding
local KB_WIDTH = COLS * CELL_W + 2 * PAD    -- 616
local KB_HEIGHT = NUM_ROWS * CELL_H + 2 * PAD -- 226

-- Parse a flat UTF-8 string of 40 characters into a 4x10 grid
local function parseChars(str)
    local chars = {}
    for _, cp in utf8.codes(str) do
        chars[#chars + 1] = utf8.char(cp)
    end
    local grid = {}
    for r = 0, 3 do
        grid[r + 1] = {}
        for c = 0, 9 do
            grid[r + 1][c + 1] = chars[r * 10 + c + 1] or '?'
        end
    end
    return grid
end

local unshifted = nil
local shifted = nil
local oskElement = nil
local visible = false
local userDismissed = false
local isShifted = false
local cursorRow = 1
local cursorCol = 0
local heldDRow = 0
local heldDCol = 0
local repeatTimer = 0
local repeatStarted = false

local function getRow4Info(col)
    local pos = 0
    for _, key in ipairs(specialKeys) do
        if col >= pos and col < pos + key.span then
            return key, pos
        end
        pos = pos + key.span
    end
    return specialKeys[#specialKeys], 8
end

local function makeKeyWidget(label, colSpan, highlighted, isSpecial)
    local cellW = CELL_W * colSpan
    local faceW = cellW - 2 * KEY_INSET
    local faceH = CELL_H - 2 * KEY_INSET

    local faceColor
    if highlighted then
        faceColor = keyHighlightColor
    elseif isSpecial then
        faceColor = specialKeyColor
    else
        faceColor = keyColor
    end

    local bdrColor = highlighted and highlightBorderColor or borderColor

    return {
        type = ui.TYPE.Widget,
        props = { size = util.vector2(cellW, CELL_H) },
        content = ui.content {
            -- Border (cell background)
            {
                type = ui.TYPE.Image,
                props = {
                    resource = whiteTexture,
                    color = bdrColor,
                    size = util.vector2(cellW, CELL_H),
                },
            },
            -- Key face (inset)
            {
                type = ui.TYPE.Image,
                props = {
                    resource = whiteTexture,
                    color = faceColor,
                    size = util.vector2(faceW, faceH),
                    position = util.vector2(KEY_INSET, KEY_INSET),
                },
            },
            -- Label
            {
                type = ui.TYPE.Text,
                props = {
                    text = label,
                    textSize = 18,
                    autoSize = false,
                    textColor = highlighted and textHighlightColor or textNormalColor,
                    textAlignH = ui.ALIGNMENT.Center,
                    textAlignV = ui.ALIGNMENT.Center,
                    size = util.vector2(cellW, CELL_H),
                },
            },
        },
    }
end

local function buildLayout()
    local chars = isShifted and shifted or unshifted
    local rows = {}

    for r = 0, 3 do
        local keys = {}
        for c = 0, 9 do
            keys[#keys + 1] = makeKeyWidget(chars[r + 1][c + 1], 1, cursorRow == r and cursorCol == c, false)
        end
        rows[#rows + 1] = {
            type = ui.TYPE.Flex,
            props = { horizontal = true, autoSize = true },
            content = ui.content(keys),
        }
    end

    local specialWidgets = {}
    for _, key in ipairs(specialKeys) do
        local pos = 0
        for _, k in ipairs(specialKeys) do
            if k == key then break end
            pos = pos + k.span
        end
        local highlighted = cursorRow == 4 and getRow4Info(cursorCol) == key
        local label
        if key.type == 'shift' and isShifted then
            label = l10n(key.shiftLabelKey)
        else
            label = l10n(key.labelKey)
        end
        specialWidgets[#specialWidgets + 1] = makeKeyWidget(label, key.span, highlighted, true)
    end
    rows[#rows + 1] = {
        type = ui.TYPE.Flex,
        props = { horizontal = true, autoSize = true },
        content = ui.content(specialWidgets),
    }

    return {
        layer = 'OnScreenKeyboard',
        type = ui.TYPE.Flex,
        props = {
            horizontal = false,
            autoSize = true,
            relativePosition = util.vector2(0.5, 1),
            anchor = util.vector2(0.5, 1),
            position = util.vector2(0, -10),
        },
        content = ui.content {
            {
                type = ui.TYPE.Widget,
                props = { size = util.vector2(KB_WIDTH, KB_HEIGHT) },
                content = ui.content {
                    {
                        type = ui.TYPE.Image,
                        props = {
                            resource = whiteTexture,
                            color = bgColor,
                            relativeSize = util.vector2(1, 1),
                        },
                    },
                    {
                        type = ui.TYPE.Flex,
                        props = {
                            horizontal = false,
                            autoSize = true,
                            position = util.vector2(PAD, PAD),
                        },
                        content = ui.content(rows),
                    },
                },
            },
        },
    }
end

local function refresh()
    if oskElement then
        oskElement.layout = buildLayout()
        oskElement:update()
    end
end

local function hide(done)
    if not visible then return end
    visible = false
    heldDRow = 0
    heldDCol = 0
    repeatTimer = 0
    repeatStarted = false
    input.setControllerGuiPassthrough(true)
    if oskElement then
        oskElement:destroy()
        oskElement = nil
    end
    if done then
        userDismissed = true
        ui.sendKeyPress(ui.KEY.Return)
    end
end

local function show()
    if visible then return end
    visible = true
    cursorRow = 1
    cursorCol = 0
    isShifted = false
    heldDRow = 0
    heldDCol = 0
    repeatTimer = 0
    repeatStarted = false
    unshifted = parseChars(l10n('oskChars'))
    shifted = parseChars(l10n('oskShiftedChars'))
    input.setControllerGuiPassthrough(false)
    oskElement = ui.create(buildLayout())
end

local function moveCursor(dRow, dCol)
    local oldRow = cursorRow
    local oldCol = cursorCol
    cursorRow = cursorRow + dRow
    cursorCol = cursorCol + dCol

    if cursorRow < 0 then cursorRow = 4
    elseif cursorRow > 4 then cursorRow = 0 end
    if cursorCol < 0 then cursorCol = 9
    elseif cursorCol > 9 then cursorCol = 0 end

    if cursorRow == 4 and oldRow == 4 and dCol ~= 0 then
        local oldKey = getRow4Info(oldCol)
        local newKey = getRow4Info(cursorCol)
        while newKey == oldKey do
            cursorCol = cursorCol + dCol
            if cursorCol < 0 then cursorCol = 9
            elseif cursorCol > 9 then cursorCol = 0 end
            newKey = getRow4Info(cursorCol)
        end
    end

    refresh()
end

local function activateKey()
    if cursorRow < 4 then
        local chars = isShifted and shifted or unshifted
        ui.sendTextInput(chars[cursorRow + 1][cursorCol + 1])
    else
        local key = getRow4Info(cursorCol)
        if key.type == 'shift' then
            isShifted = not isShifted
            refresh()
        elseif key.type == 'space' then
            ui.sendTextInput(' ')
        elseif key.type == 'backspace' then
            ui.sendKeyPress(ui.KEY.Backspace)
        elseif key.type == 'done' then
            hide(true)
        end
    end
end

if ui.layers.indexOf('OnScreenKeyboard') == nil then
    ui.layers.insertAfter('Popup', 'OnScreenKeyboard', { interactive = false })
end

return {
    engineHandlers = {
        onControllerButtonPress = function(id)
            if not visible then return end
            if id == input.CONTROLLER_BUTTON.DPadUp then
                heldDRow = -1; heldDCol = 0; repeatTimer = 0; repeatStarted = false
                moveCursor(-1, 0)
            elseif id == input.CONTROLLER_BUTTON.DPadDown then
                heldDRow = 1; heldDCol = 0; repeatTimer = 0; repeatStarted = false
                moveCursor(1, 0)
            elseif id == input.CONTROLLER_BUTTON.DPadLeft then
                heldDRow = 0; heldDCol = -1; repeatTimer = 0; repeatStarted = false
                moveCursor(0, -1)
            elseif id == input.CONTROLLER_BUTTON.DPadRight then
                heldDRow = 0; heldDCol = 1; repeatTimer = 0; repeatStarted = false
                moveCursor(0, 1)
            elseif id == input.CONTROLLER_BUTTON.A then
                activateKey()
            elseif id == input.CONTROLLER_BUTTON.B then
                ui.sendKeyPress(ui.KEY.Backspace)
            elseif id == input.CONTROLLER_BUTTON.X then
                ui.sendTextInput(' ')
            elseif id == input.CONTROLLER_BUTTON.Y then
                isShifted = not isShifted
                refresh()
            elseif id == input.CONTROLLER_BUTTON.Start then
                hide(true)
            elseif id == input.CONTROLLER_BUTTON.LeftShoulder then
                ui.sendKeyPress(ui.KEY.ArrowLeft)
            elseif id == input.CONTROLLER_BUTTON.RightShoulder then
                ui.sendKeyPress(ui.KEY.ArrowRight)
            end
        end,

        onControllerButtonRelease = function(id)
            if not visible then return end
            if id == input.CONTROLLER_BUTTON.DPadUp or id == input.CONTROLLER_BUTTON.DPadDown then
                heldDRow = 0; repeatTimer = 0; repeatStarted = false
            elseif id == input.CONTROLLER_BUTTON.DPadLeft or id == input.CONTROLLER_BUTTON.DPadRight then
                heldDCol = 0; repeatTimer = 0; repeatStarted = false
            end
        end,

        onFrame = function(dt)
            local textActive = ui.isTextInputActive()
            local joystick = input.isJoystickLastUsed()
            local enabled = settingsGroup:get('onScreenKeyboard')
            if enabled == nil then enabled = true end

            if not textActive then
                userDismissed = false
            end

            -- Suppress OSK for numeric-only fields and alchemy (auto-generated names)
            local suppress = false
            if textActive then
                if ui.isNumericInput() then
                    suppress = true
                else
                    local modes = ui._getUiModeStack()
                    for _, mode in ipairs(modes) do
                        if mode == 'Alchemy' then
                            suppress = true
                            break
                        end
                    end
                end
            end

            if enabled and textActive and joystick and not visible and not userDismissed and not suppress then
                show()
            elseif visible and (not textActive or not joystick or not enabled or suppress) then
                hide()
            end

            if visible and (heldDRow ~= 0 or heldDCol ~= 0) then
                repeatTimer = repeatTimer + dt
                if not repeatStarted then
                    if repeatTimer >= 0.4 then
                        repeatStarted = true
                        repeatTimer = repeatTimer - 0.4
                        moveCursor(heldDRow, heldDCol)
                    end
                else
                    while repeatTimer >= 0.08 do
                        repeatTimer = repeatTimer - 0.08
                        moveCursor(heldDRow, heldDCol)
                    end
                end
            end
        end,
    },
}
