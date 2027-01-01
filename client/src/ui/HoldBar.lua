local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local BarPart = require(PATH .. ".BarPart")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local HEIGHT = 10

-- A bar on the track of a menu's slider that fills while a player holds a button.
---@class HoldBar : UiElement
---@field fill BarPart
---@overload fun(options: UiElementOptions): HoldBar
local HoldBar = class(
---@param self HoldBar
---@param options UiElementOptions
function(self, options)
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(HEIGHT)})
  self.fill = BarPart({kind = "held"})
  self:addChild(self.fill)
end, UiElement)

HoldBar.TYPE = "HoldBar"
HoldBar.uiStyle = "MenuSliderBar"

---@param progress number how far the hold is, 1 or more once it is done
function HoldBar:setProgress(progress)
  self.fill:setRange(0, math.min(1, progress))
end

return HoldBar
