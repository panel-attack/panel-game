local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local NameBelowHealthPlate = require(PATH .. ".NameBelowHealthPlate")
local class = require("common.lib.class")
local Layout = require(PATH .. ".Layout")

local EDGE_WITHOUT_EFFECTS = 1

---@class StackCellOptions : UiElementOptions
---@field stack ClientStack
---@field match ClientMatch
---@field sizes StackGridSizes
---@field hasUsualPlate boolean whether the cell only leaves room for a NameAndHealthPlate

-- The place of a stack in a grid, right of the room for its multibar and between that for its telegraph and its health and name.
-- The stack is drawn before the cell.
---@class StackCell : UiElement
---@field stack ClientStack
---@field sideMargin number of the cell's half of the gap to the next one
---@field stackArea UiElement where the stack is
---@overload fun(options: StackCellOptions): StackCell
local StackCell = class(
---@param self StackCell
---@param options StackCellOptions
function(self, options)
  local sizes = options.sizes
  self.stack = options.stack
  self.sideMargin = sizes.stackGap / 2
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("padding", {top = sizes.telegraphHeight, bottom = sizes.rowGap})

  self.stackArea = UiElement({layoutRules = {sizing = Layout.fixedSize(sizes.stackWidth, sizes.stackHeight)}})
  local stackRoom = UiElement({layoutRules = {padding = {left = sizes.multibarWidth}}})
  stackRoom:addChild(self.stackArea)
  self:addChild(stackRoom)
  local plateWidth = sizes.multibarWidth + sizes.stackWidth
  if options.hasUsualPlate then
    self:addChild(UiElement({layoutRules = {sizing = Layout.fixedSize(plateWidth, sizes.healthHeight)}}))
  else
    self:addChild(NameBelowHealthPlate({
      stack = self.stack,
      match = options.match,
      width = plateWidth,
      healthHeight = sizes.healthHeight,
      nameHeight = sizes.nameHeight,
      boostHeight = sizes.boostHeight
    }))
  end
end, UiElement)

StackCell.TYPE = "StackCell"

-- Returns where on screen the room for the stack begins
---@return number x
---@return number y
function StackCell:getScreenPosOfStack()
  return self.stackArea:getScreenPos()
end

-- Draws the cards and pop effects of the stack, which stay in its cell
function StackCell:renderEffectsOfStack()
  local x, y = self:getScreenPos()
  local margin = self.sideMargin - EDGE_WITHOUT_EFFECTS
  love.graphics.setScissor(x - margin, y, self.layoutRect.width + 2 * margin, self.layoutRect.height)
  self.stack:renderEffects()
  love.graphics.setScissor()
end

return StackCell
