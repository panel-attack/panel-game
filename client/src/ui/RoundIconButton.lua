local PATH = (...):gsub('%.[^%.]+$', '')
local ImageButton = require(PATH .. ".ImageButton")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local SIZING = Layout.fixedSize(46, 46)
local ICON_PADDING = Layout.padding(12)

-- A round button showing one of the theme's menu icons, such as the back arrow for mouse and touch.
---@class RoundIconButton : ImageButton
---@overload fun(options: ImageButtonOptions): RoundIconButton
local RoundIconButton = class(
---@param self RoundIconButton
---@param options ImageButtonOptions
function(self, options)
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("padding", ICON_PADDING)
  self.imageContainer.color = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.SUBTITLE)
end, ImageButton)

RoundIconButton.TYPE = "RoundIconButton"
RoundIconButton.uiStyle = "RoundIconButton"

return RoundIconButton
