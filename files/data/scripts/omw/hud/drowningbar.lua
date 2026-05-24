local ui = require('openmw.ui')
local util = require('openmw.util')
local core = require('openmw.core')
local I = require('openmw.interfaces')

local v2 = util.vector2

---
-- Lua implementation of the drowning bar HUD element.
-- Replaces the C++ MyGUI-based DrowningFrame from openmw_hud.layout.
-- Uses MWUI templates for consistent Morrowind-style appearance.
---

-- Layout constants
local PROGRESS_WIDTH = 196   -- Inner progress bar width
local PROGRESS_HEIGHT = 6    -- Inner progress bar height
local FLASH_HEIGHT = 2       -- Flash overlay height

-- Spacing (matching original layout proportions)
local TOP_PADDING = 4
local TITLE_BAR_GAP = 4
local BOTTOM_PADDING = 8

-- Colors from original MW skins (openmw_progress.skin.xml)
local SAND_COLOR = util.color.rgb(202/255, 165/255, 96/255)       -- SandText
local BAR_FILL_COLOR = util.color.rgb(0.235, 0.745, 0.745)        -- MW_Progress_Drowning_Full_Small
local FLASH_COLOR = util.color.rgb(1, 0, 0)                     -- MW_Progress_Drowning_Small

-- Textures
local barTexture = ui.texture{ path = 'textures/menu_bar_gray.dds' }

-- State
local element = nil
local currentTimeLeft = -1
local currentMaxTime = 20
local isDrowning = false
local flashTheta = 0
local hudVisible = false
local shouldBeVisible = false

-- Helper: recursively find element by name in layout tree
local function findElement(layout, name)
    if not layout then return nil end
    if layout.name == name then return layout end
    if layout.content then
        for i = 1, #layout.content do
            local found = findElement(layout.content[i], name)
            if found then return found end
        end
        local byName = layout.content[name]
        if byName then return byName end
    end
    return nil
end

-- Helper: create a vertical spacer
local function vspace(height)
    return { props = { size = v2(0, height) } }
end

-- Build the drowning bar layout
local function createLayout()
    local progress = currentMaxTime > 0 and (currentTimeLeft / currentMaxTime) or 0
    progress = math.max(0, math.min(1, progress))
    local progressWidth = math.floor(PROGRESS_WIDTH * progress)

    return {
        layer = 'HUD',
        type = ui.TYPE.Flex,
        props = {
            relativePosition = v2(0.5, 0),  -- Center horizontally at top
            anchor = v2(0.5, 0),
            position = v2(0, 36),           -- Y offset from top (matches original)
            arrange = ui.ALIGNMENT.Center,
        },
        content = ui.content {
            -- Outer frame: thick border with solid background (MW_Dialog style)
            {
                template = I.MWUI.templates.boxSolidThick,
                content = ui.content {
                    {
                        template = I.MWUI.templates.padding,
                        content = ui.content {
                            -- Vertical content layout
                            {
                                type = ui.TYPE.Flex,
                                props = { arrange = ui.ALIGNMENT.Center },
                                content = ui.content {
                                    vspace(TOP_PADDING),
                                    -- Title text
                                    {
                                        type = ui.TYPE.Text,
                                        props = {
                                            text = core.getGMST('sBreath'),
                                            textColor = SAND_COLOR,
                                            textSize = 16,
                                            textShadow = true,
                                            textShadowColor = util.color.rgb(0, 0, 0),
                                        },
                                    },
                                    vspace(TITLE_BAR_GAP),
                                    -- Progress bar: thin border (MW_Box style)
                                    {
                                        template = I.MWUI.templates.box,
                                        content = ui.content {
                                            {
                                                type = ui.TYPE.Widget,
                                                props = { size = v2(PROGRESS_WIDTH, PROGRESS_HEIGHT) },
                                                content = ui.content {
                                                    -- Fill bar
                                                    {
                                                        name = 'progressFill',
                                                        type = ui.TYPE.Image,
                                                        props = {
                                                            size = v2(progressWidth, PROGRESS_HEIGHT),
                                                            resource = barTexture,
                                                            color = BAR_FILL_COLOR,
                                                        },
                                                    },
                                                    -- Flash overlay (pulses red when drowning)
                                                    {
                                                        name = 'flash',
                                                        type = ui.TYPE.Image,
                                                        props = {
                                                            position = v2(0, (PROGRESS_HEIGHT - FLASH_HEIGHT) / 2),
                                                            size = v2(PROGRESS_WIDTH, FLASH_HEIGHT),
                                                            resource = barTexture,
                                                            color = FLASH_COLOR,
                                                            alpha = 0,
                                                        },
                                                    },
                                                },
                                            },
                                        },
                                    },
                                    vspace(BOTTOM_PADDING),
                                },
                            },
                        },
                    },
                },
            },
        },
    }
end

local function createBar()
    if element then return end
    element = ui.create(createLayout())
end

local function destroyBar()
    if element then
        element:destroy()
        element = nil
    end
end

local function updateVisibility()
    local shouldShow = hudVisible and shouldBeVisible
    if shouldShow and not element then
        createBar()
    elseif not shouldShow and element then
        destroyBar()
    end
end

local function updateBar()
    if not element or not element.layout then return end

    local progress = currentMaxTime > 0 and (currentTimeLeft / currentMaxTime) or 0
    progress = math.max(0, math.min(1, progress))
    isDrowning = (currentTimeLeft <= 0 and currentTimeLeft ~= -1)

    local progressWidth = math.floor(PROGRESS_WIDTH * progress)
    local progressFill = findElement(element.layout, 'progressFill')
    if progressFill then
        progressFill.props.size = v2(progressWidth, PROGRESS_HEIGHT)
    end

    element:update()
end

local function updateFlash(dt)
    if not element or not element.layout then return end

    local flash = findElement(element.layout, 'flash')
    if not flash then return end

    if isDrowning then
        -- Pulsing red flash effect
        flashTheta = flashTheta + dt * math.pi * 2
        flash.props.alpha = (math.cos(flashTheta) + 2) / 3
    else
        flashTheta = 0
        flash.props.alpha = 0
    end

    element:update()
end

local function show()
    hudVisible = true
    updateVisibility()
end

local function hide()
    hudVisible = false
    updateVisibility()
end

local function onDrowningUpdate(timeLeft, maxTime)
    currentTimeLeft = timeLeft
    currentMaxTime = maxTime
    shouldBeVisible = (timeLeft >= 0 and timeLeft < maxTime)
    updateVisibility()
    if element then
        updateBar()
    end
end

local function onFrame(dt)
    if element then
        updateFlash(dt)
    end
end

-- Register as HUD element replacement
I.UI.registerHudElement('Drowning', show, hide)
I.UI.registerDrowningListener(onDrowningUpdate)

return {
    engineHandlers = {
        onFrame = onFrame,
    },
}
