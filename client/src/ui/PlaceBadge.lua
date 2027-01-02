local class = require("common.lib.class")
local Label = require("client.src.ui.Label")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local UiElement = require("client.src.ui.UIElement")

local FONT_SIZE_SHARE = 0.55
local MEDAL_STATES = {"first", "second", "third"}
local MEDAL_TEXT_COLOR = {0.11, 0.09, 0.13}
local DRAW_STATES = {"default", "first", "second", "third"}

---@class PlaceBadgeOptions : UiElementOptions
---@field place integer
---@field size number width and height

-- The place a player finished in, on a gold, silver or bronze medal for the first three
---@class PlaceBadge : UiElement
---@field place integer
---@overload fun(options: PlaceBadgeOptions): PlaceBadge
local PlaceBadge = class(
---@param self PlaceBadge
---@param options PlaceBadgeOptions
function(self, options)
  self.place = options.place
  self:setLayoutRule("sizing", Layout.fixedSize(options.size, options.size))
  self:setLayoutRule("childAlignment", Layout.CENTER)
  local label = Label({
    text = tostring(self.place),
    translate = false,
    fontSize = math.round(options.size * FONT_SIZE_SHARE),
    shrinksToFit = true
  }, Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  if MEDAL_STATES[self.place] then
    label.textColor = MEDAL_TEXT_COLOR
  end
  self:addChild(label)
end, UiElement)

PlaceBadge.TYPE = "PlaceBadge"
PlaceBadge.uiStyle = "PlaceBadge"

---@return string[]
function PlaceBadge:getAllDrawStates()
  return DRAW_STATES
end

---@return string
function PlaceBadge:getCurrentDrawState()
  return MEDAL_STATES[self.place] or "default"
end

return PlaceBadge
