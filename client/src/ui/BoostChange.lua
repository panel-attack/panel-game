local class = require("common.lib.class")
local ChangeArrow = require("client.src.ui.ChangeArrow")
local Label = require("client.src.ui.Label")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local UiElement = require("client.src.ui.UIElement")

local GAP = 4
local RAISED_COLOR = {0.482, 0.894, 0.584}
local LOWERED_COLOR = {1, 0.647, 0.4}

---@class BoostChangeOptions : UiElementOptions
---@field fontSize integer

-- How much a match changed a multiplier, after an arrow up or down, or a dash as long as it changed nothing
---@class BoostChange : UiElement
---@field percent integer how much larger the multiplier became
---@field arrow ChangeArrow
---@field label Label
---@overload fun(options: BoostChangeOptions): BoostChange
local BoostChange = class(
---@param self BoostChange
---@param options BoostChangeOptions
function(self, options)
  self.percent = 0
  self:setLayoutRule("childGap", GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self.arrow = ChangeArrow({pointsUp = true, color = RAISED_COLOR})
  self.label = Label({text = "–", translate = false, fontSize = options.fontSize, shrinksToFit = true},
                     Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  self:addChild(self.label)
end, UiElement)

BoostChange.TYPE = "BoostChange"

---@param before number the multiplier in the match
---@param after number the multiplier in the next one
function BoostChange:setChange(before, after)
  self.percent = math.round((after / before - 1) * 100)
  self.arrow:detach()
  if self.percent == 0 then
    self.label:setText("–", nil, false)
    self.label:setTextColorName(Theme.TEXT_COLOR_NAMES.SUBTITLE)
    return
  end
  self.arrow.pointsUp = self.percent > 0
  self.arrow.color = LOWERED_COLOR
  if self.arrow.pointsUp then
    self.arrow.color = RAISED_COLOR
  end
  self:addChild(self.arrow)
  self:moveChild(self.arrow, 1)
  self.label:setText(math.abs(self.percent) .. "%", nil, false)
  self.label.textColor = self.arrow.color
end

return BoostChange
