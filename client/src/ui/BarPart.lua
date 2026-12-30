local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

---@alias BarPartKind "held"

local KINDS = {"held"}

---@class BarPartOptions : UiElementOptions
---@field kind BarPartKind

-- A part of a bar, which its parent draws below it: how far something is, or one of the amounts the bar shows.
---@class BarPart : UiElement
---@field kind BarPartKind what the part stands for, the state of its theme's UI style file
---@field startFraction number where it starts, 0 being the left end of the bar and 1 its right end
---@field endFraction number
---@overload fun(options: BarPartOptions): BarPart
local BarPart = class(
---@param self BarPart
---@param options BarPartOptions
function(self, options)
  self.kind = options.kind
  self.startFraction = 0
  self.endFraction = 0
  self:setLayoutRule("floating", Layout.OUT_OF_FLOW)
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.GROW})
end, UiElement)

BarPart.TYPE = "BarPart"
BarPart.uiStyle = "BarPart"

---@param startFraction number
---@param endFraction number
function BarPart:setRange(startFraction, endFraction)
  self.startFraction, self.endFraction = startFraction, endFraction
end

---@return string[]
function BarPart:getAllDrawStates()
  return KINDS
end

---@return BarPartKind
function BarPart:getCurrentDrawState()
  return self.kind
end

function BarPart:getUIStyleArea()
  local width, height = self.layoutRect.width, self.layoutRect.height
  return self.startFraction * width, 0, (self.endFraction - self.startFraction) * width, height
end

-- Draws nothing for an amount of 0
function BarPart:drawSelf()
  if self.endFraction > self.startFraction then
    self:drawUIStyle()
  end
end

return BarPart
