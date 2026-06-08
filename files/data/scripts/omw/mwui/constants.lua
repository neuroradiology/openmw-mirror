local core = require('openmw.core')
local ui = require('openmw.ui')
local util = require('openmw.util')

return {
    textNormalSize = ui._getDefaultFontSize(),
    textHeaderSize = ui._getDefaultFontSize(),
    headerColor = util.color.commaString(core.getGMST("FontColor_color_header")),
    normalColor = util.color.commaString(core.getGMST("FontColor_color_normal")),
    normalColorOver = util.color.commaString(core.getGMST('fontcolor_color_normal_over')),
    normalColorPressed = util.color.commaString(core.getGMST('fontcolor_color_normal_pressed')),
    activeColor = util.color.commaString(core.getGMST("FontColor_color_active")),
    activeColorOver = util.color.commaString(core.getGMST('fontcolor_color_active_over')),
    activeColorPressed = util.color.commaString(core.getGMST('fontcolor_color_active_pressed')),
    healthColor = util.color.commaString(core.getGMST("FontColor_color_health")),
    magicColor = util.color.commaString(core.getGMST("FontColor_color_magic")),
    fatigueColor = util.color.commaString(core.getGMST("FontColor_color_fatigue")),
    positiveColor = util.color.commaString(core.getGMST("FontColor_color_positive")),
    negativeColor = util.color.commaString(core.getGMST("FontColor_color_negative")),
    backgroundColor = util.color.commaString(core.getGMST("FontColor_color_background")),
    border = 2,
    thickBorder = 4,
    tooltipPadding = 8,
    tooltipHorizontalGap = 4,
    windowInterval = 8,
    windowPadding = 10,
    padding = 2,
    whiteTexture = ui.texture { path = 'white' },
    menuBarGray = ui.texture { path = 'textures/menu_bar_gray.dds' },
}