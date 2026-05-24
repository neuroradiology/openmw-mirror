local ui = require('openmw.ui')
local util = require('openmw.util')
local self = require('openmw.self')
local core = require('openmw.core')
local ambient = require('openmw.ambient')

local MODE = ui._getAllUiModes()
local WINDOW = ui._getAllWindowIds()
local HUD_ELEMENT = ui._getAllHudElements()

local replacedWindows = {}
local hiddenWindows = {}
local modeStack = {}

local replacedHudElements = {}
local hudElementVisibility = {}
for _, element in pairs(HUD_ELEMENT) do
    hudElementVisibility[element] = true
end

local drowningListeners = {}

local modePause = {}
for _, mode in pairs(MODE) do
    modePause[mode] = true
end

local function registerWindow(window, showFn, hideFn)
    if not WINDOW[window] then
        error('At the moment it is only possible to override existing windows. Window "'..
              tostring(window)..'" not found.')
    end
    ui._setWindowDisabled(window, true)
    if replacedWindows[window] then
        replacedWindows[window].hideFn()
    end
    replacedWindows[window] = {showFn = showFn, hideFn = hideFn, visible = false}
    hiddenWindows[window] = nil
end

local function registerHudElement(element, showFn, hideFn)
    if not HUD_ELEMENT[element] then
        error('At the moment it is only possible to override existing HUD elements. Element "'..
              tostring(element)..'" not found.')
    end
    ui._setHudElementDisabled(element, true)
    if replacedHudElements[element] then
        replacedHudElements[element].hideFn()
    end
    replacedHudElements[element] = {showFn = showFn, hideFn = hideFn, visible = false}
    -- Show the replacement if HUD is visible and element is not hidden
    if ui._isHudVisible() and hudElementVisibility[element] then
        showFn()
        replacedHudElements[element].visible = true
    end
end

local function showHudElement(element, visible)
    if not HUD_ELEMENT[element] then
        error('Invalid HUD element: "'..tostring(element)..'"')
    end
    hudElementVisibility[element] = visible
    local state = replacedHudElements[element]
    if state then
        -- Element is replaced by Lua
        if visible and ui._isHudVisible() and not state.visible then
            state.showFn()
            state.visible = true
        elseif (not visible or not ui._isHudVisible()) and state.visible then
            state.hideFn()
            state.visible = false
        end
    else
        -- Element is handled by the engine
        ui._setHudElementDisabled(element, not visible)
    end
end

local function isHudElementVisible(element)
    if replacedHudElements[element] then
        return replacedHudElements[element].visible
    end
    return ui._isHudElementVisible(element)
end

local function updateReplacedHudElements(hudVisible)
    for element, state in pairs(replacedHudElements) do
        if hudVisible and hudElementVisibility[element] and not state.visible then
            state.showFn()
            state.visible = true
        elseif (not hudVisible or not hudElementVisibility[element]) and state.visible then
            state.hideFn()
            state.visible = false
        end
    end
end

local function onHudVisibilityChanged(visible)
    updateReplacedHudElements(visible)
end

local function onDrowningUpdate(timeLeft, maxTime)
    for _, listener in ipairs(drowningListeners) do
        listener(timeLeft, maxTime)
    end
end

local function registerDrowningListener(listener)
    table.insert(drowningListeners, listener)
end

local function updateHidden(mode, options)
    local toHide = {}
    if options and options.windows then
        for _, w in pairs(ui._getAllowedWindows(mode)) do
            toHide[w] = true
        end
        for _, w in pairs(options.windows) do
            toHide[w] = nil
        end
    end
    for w, _ in pairs(hiddenWindows) do
        if toHide[w] then
            toHide[w] = nil
        else
            hiddenWindows[w] = nil
            if not replacedWindows[w] then
                ui._setWindowDisabled(w, false)
            end
        end
    end
    for w, _ in pairs(toHide) do
        hiddenWindows[w] = true
        if not replacedWindows[w] then
            ui._setWindowDisabled(w, true)
        end
    end
end

local function setMode(mode, options)
    local function impl()
        updateHidden(mode, options)
        ui._setUiModeStack({mode}, options and options.target)
    end
    if mode then
        if not pcall(impl) then
            error('Invalid mode: ' .. tostring(mode))
        end
    else
        ui._setUiModeStack({})
    end
end

local function addMode(mode, options)
    local function impl()
        updateHidden(mode, options)
        ui._setUiModeStack(modeStack, options and options.target)
    end
    modeStack[#modeStack + 1] = mode
    if not pcall(impl) then
        modeStack[#modeStack] = nil
        error('Invalid mode: ' .. tostring(mode))
    end
end

local function removeMode(mode)
    local sizeBefore = #modeStack
    local j = 1
    for i = 1, sizeBefore do
        if modeStack[i] ~= mode then
            modeStack[j] = modeStack[i]
            j = j + 1
        end
    end
    for i = j, sizeBefore do modeStack[i] = nil end
    if sizeBefore > #modeStack then
        ui._setUiModeStack(modeStack)
    end
end

local oldMode = nil
local function onUiModeChanged(changedByLua, arg)
    local newStack = ui._getUiModeStack()
    for i = 1, math.max(#modeStack, #newStack) do
        modeStack[i] = newStack[i]
    end
    for w, state in pairs(replacedWindows) do
        if state.visible then
            state.hideFn()
            state.visible = false
        end
    end
    local mode = newStack[#newStack]
    if mode then
        if not changedByLua then
            updateHidden(mode)
        end
        for _, w in pairs(ui._getAllowedWindows(mode)) do
            local state = replacedWindows[w]
            if state and not hiddenWindows[w] then
                state.showFn(arg)
                state.visible = true
            end
        end
    end
    local shouldPause = false
    for _, m in pairs(modeStack) do
        shouldPause = shouldPause or modePause[m]
    end
    if shouldPause then
        core.sendGlobalEvent('Pause', 'ui')
    else
        core.sendGlobalEvent('Unpause', 'ui')
    end
    self:sendEvent('UiModeChanged', {oldMode = oldMode, newMode = mode, arg = arg})
    oldMode = mode
end

local function onUiModeChangedEvent(data)
    if data.oldMode == data.newMode then
        return
    end
    -- Sounds are processed in the event handler rather than in engine handler
    -- in order to allow them to be overridden in mods.
    if data.newMode == MODE.Journal or data.newMode == MODE.Book then
        ambient.playSound('book open', {scale = false})
    elseif data.oldMode == MODE.Journal or data.oldMode == MODE.Book then
        if not ambient.isSoundPlaying('item book up') then
            ambient.playSound('book close', {scale = false})
        end
    elseif data.newMode == MODE.Scroll or data.oldMode == MODE.Scroll then
        if not ambient.isSoundPlaying('item book up') then
            ambient.playSound('scroll', {scale = false})
        end
    end
end

local function isWindowVisible(windowName)
    if replacedWindows[windowName] then
        return replacedWindows[windowName].visible
    end
    return ui._isWindowVisible(windowName)
end

return {
    interfaceName = 'UI',
    ---
    -- @module UI
    -- @context player
    -- @usage require('openmw.interfaces').UI
    interface = {
        --- Interface version
        -- @field [parent=#UI] #number version
        version = 4,

        --- All available UI modes.
        -- Use `view(I.UI.MODE)` in `luap` console mode to see the list.
        -- @field [parent=#UI] #table MODE
        MODE = util.makeStrictReadOnly(MODE),

        --- All windows.
        -- Use `view(I.UI.WINDOW)` in `luap` console mode to see the list.
        -- @field [parent=#UI] #table WINDOW
        WINDOW = util.makeStrictReadOnly(WINDOW),

        --- All HUD elements.
        -- Use `view(I.UI.HUD_ELEMENT)` in `luap` console mode to see the list.
        -- @field [parent=#UI] #table HUD_ELEMENT
        HUD_ELEMENT = util.makeStrictReadOnly(HUD_ELEMENT),

        --- Register new implementation for the window with given name; overrides previous implementation.
        -- Adding new windows is not supported yet. At the moment it is only possible to override built-in windows.
        -- @function [parent=#UI] registerWindow
        -- @param #string windowName
        -- @param #function showFn Callback that will be called when the window should become visible
        -- @param #function hideFn Callback that will be called when the window should be hidden
        registerWindow = registerWindow,

        --- Returns windows that can be shown in given mode.
        -- @function [parent=#UI] getWindowsForMode
        -- @param #string mode
        -- @return #table
        getWindowsForMode = ui._getAllowedWindows,

        --- Stack of currently active modes
        -- @field [parent=#UI] modes
        modes = util.makeReadOnly(modeStack),

        --- Get current mode (nil if all windows are closed), equivalent to `I.UI.modes[#I.UI.modes]`
        -- @function [parent=#UI] getMode
        -- @return #string
        getMode = function() return modeStack[#modeStack] end,

        --- Drop all active modes and set mode.
        -- @function [parent=#UI] setMode
        -- @param #string mode (optional) New mode
        -- @param #table options (optional) Table with keys 'windows' and/or 'target' (see example).
        -- @usage I.UI.setMode() -- drop all modes
        -- @usage I.UI.setMode('Interface') -- drop all modes and open interface
        -- @usage -- Drop all modes, open interface, but show only the map window.
        -- I.UI.setMode('Interface', {windows = {'Map'}})
        setMode = setMode,

        --- Add mode to stack without dropping other active modes.
        -- @function [parent=#UI] addMode
        -- @param #string mode New mode
        -- @param #table options (optional) Table with keys 'windows' and/or 'target' (see example).
        -- @usage I.UI.addMode('Journal') -- open journal without dropping active modes.
        -- @usage -- Open barter with an NPC
        -- I.UI.addMode('Barter', {target = actor})
        addMode = addMode,

        --- Remove the specified mode from active modes.
        -- @function [parent=#UI] removeMode
        -- @param #string mode Mode to drop
        removeMode = removeMode,

        --- Set whether the mode should pause the game.
        -- @function [parent=#UI] setPauseOnMode
        -- @param #string mode Mode to configure
        -- @param #boolean shouldPause
        setPauseOnMode = function(mode, shouldPause) modePause[mode] = shouldPause end,

        --- Set whether the UI should be visible.
        -- @function [parent=#UI] setHudVisibility
        -- @param #boolean showHud
        setHudVisibility = function(showHud) ui._setHudVisibility(showHud) end,

        ---
        -- Returns if the player HUD is visible or not
        -- @function [parent=#UI] isHudVisible
        -- @return #boolean
        isHudVisible = function() return ui._isHudVisible() end,

        ---
        -- Returns if the given window is visible or not
        -- @function [parent=#UI] isWindowVisible
        -- @param #string windowName
        -- @return #boolean
        isWindowVisible = isWindowVisible,

        ---
        -- Shows a message as an interactive message box pausing the game, with a single button with the localized text OK.
        -- @function [parent=#UI] showInteractiveMessage
        -- @param #string message Message to display
        -- @param #table options Options (none yet)
        showInteractiveMessage = ui._showInteractiveMessage,

        --- Register new implementation for the HUD element with given name; overrides previous implementation.
        -- Adding new HUD elements is not supported yet. At the moment it is only possible to override built-in elements.
        -- @function [parent=#UI] registerHudElement
        -- @param #string elementName
        -- @param #function showFn Callback that will be called when the element should become visible
        -- @param #function hideFn Callback that will be called when the element should be hidden
        registerHudElement = registerHudElement,

        --- Set visibility of a HUD element.
        -- @function [parent=#UI] showHudElement
        -- @param #string elementName
        -- @param #boolean visible
        showHudElement = showHudElement,

        --- Returns if the given HUD element is visible or not.
        -- @function [parent=#UI] isHudElementVisible
        -- @param #string elementName
        -- @return #boolean
        isHudElementVisible = isHudElementVisible,

        --- Map of HUD element names to their visibility state.
        -- @field [parent=#UI] #table hudElements
        hudElements = util.makeReadOnly(hudElementVisibility),

        --- Register a listener for drowning state updates.
        -- The listener will be called with (timeLeft, maxTime) whenever the drowning state changes.
        -- timeLeft is the time remaining before drowning starts (0 to maxTime), or -1.0 during initialization.
        -- When timeLeft >= maxTime, the player is not underwater or has enough breath.
        -- @function [parent=#UI] registerDrowningListener
        -- @param #function listener Callback function(timeLeft, maxTime)
        registerDrowningListener = registerDrowningListener,
    },
    engineHandlers = {
        _onUiModeChanged = onUiModeChanged,
        _onHudVisibilityChanged = onHudVisibilityChanged,
        _onDrowningUpdate = onDrowningUpdate,
    },
    eventHandlers = {
        UiModeChanged = onUiModeChangedEvent,
        AddUiMode = function(options) addMode(options.mode, options) end,
        SetUiMode = function(options) setMode(options.mode, options) end,
    },
}
