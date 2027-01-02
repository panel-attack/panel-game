local class = require("common.lib.class")
local BarPart = require("client.src.ui.BarPart")
local BoostRule = require("common.data.BoostRule")
local Layout = require("client.src.ui.Layout")
local UiElement = require("client.src.ui.UIElement")

---@class ResultBarOptions : UiElementOptions
---@field kind BarPartKind of the part without the boost
---@field height number of the bar
---@field amount number the length without the boost
---@field boostAmount number the length the boost added
---@field average number? what the boosts are measured against, nil without boosts
---@field most number the length that fills the width

-- One figure of a player's result, the part the boost added in its own color. It is as high as its row, so the line at the
-- average and the area around it in which no boost changes run through the rows of a table.
---@class ResultBar : UiElement
---@field most number the length that fills the width
---@field amount number
---@field boostAmount number
---@field amountPart BarPart
---@field boostPart BarPart
---@overload fun(options: ResultBarOptions): ResultBar
local ResultBar = class(
---@param self ResultBar
---@param options ResultBarOptions
function(self, options)
  self.most = options.most
  self.amount = options.amount
  self.boostAmount = options.boostAmount
  self:setLayoutRule("sizing", {horizontal = Layout.grow(0), vertical = Layout.GROW})
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)

  local average = options.average
  if average then
    local unchanged = BarPart({kind = "unchanged"})
    unchanged:setRange(BoostRule.LEAST_TIMES_AVERAGE_UNCHANGED * average / self.most,
                       BoostRule.MOST_TIMES_AVERAGE_UNCHANGED * average / self.most)
    self:addChild(unchanged)
  end
  local bar = UiElement({layoutRules = {sizing = {horizontal = Layout.grow(0), vertical = Layout.fixed(options.height)}}})
  self.amountPart = BarPart({kind = options.kind})
  self.boostPart = BarPart({kind = "boost"})
  bar:addChild(self.amountPart)
  bar:addChild(self.boostPart)
  self:addChild(bar)
  if average then
    local averageLine = BarPart({kind = "average"})
    averageLine:setRange(average / self.most, average / self.most)
    self:addChild(averageLine)
  end
  self:setGrownShare(1)
end, UiElement)

ResultBar.TYPE = "ResultBar"

-- Sets how much of its length the bar has reached
---@param share number from 0 to 1
function ResultBar:setGrownShare(share)
  local amountEnd = self.amount / self.most * share
  self.amountPart:setRange(0, amountEnd)
  self.boostPart:setRange(amountEnd, amountEnd + self.boostAmount / self.most * share)
end

return ResultBar
