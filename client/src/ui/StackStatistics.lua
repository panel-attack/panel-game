local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local StatisticsRow = require(PATH .. ".StatisticsRow")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local WIDTH, HEIGHT = 160, 600
local SIDE_PADDING, TOP_PADDING = 18, 12
local CHAINS_WIDTH = 70
local SMALLEST_CHAIN = 2
local SMALLEST_COMBO, LARGEST_COMBO = 4, 72

---@class StackStatisticsOptions : UiElementOptions
---@field stack ClientStack
---@field analytic AnalyticsInstance of the stack

-- What a player did on a stack so far: panels cleared, garbage sent, moves and swaps, and how many chains and combos of each size, the
-- largest cut off if a long game has more sizes than fit
---@class StackStatistics : UiElement
---@field stack ClientStack
---@field analytic AnalyticsInstance of the stack
---@field panelsRow StatisticsRow
---@field garbageRow StatisticsRow
---@field garbagePerMinuteRow StatisticsRow
---@field movesRow StatisticsRow
---@field swapsRow StatisticsRow
---@field actionsPerMinuteRow StatisticsRow
---@field chainColumn UiElement
---@field comboColumn UiElement
---@field chainRows table<integer, StatisticsRow> by the size of the chain
---@field comboRows table<integer, StatisticsRow> by the size of the combo
---@overload fun(options: StackStatisticsOptions): StackStatistics
local StackStatistics = class(
---@param self StackStatistics
---@param options StackStatisticsOptions
function(self, options)
  self.stack = options.stack
  self.analytic = options.analytic
  self.chainRows = {}
  self.comboRows = {}
  self:setFixedSize(WIDTH, HEIGHT)
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("padding", {left = SIDE_PADDING, right = SIDE_PADDING, top = TOP_PADDING})

  local images = self.stack.theme.images
  self.panelsRow = self:addRow(self, panels[self.stack.panels_dir].displayIcons[1])
  self.garbageRow = self:addRow(self, self.stack.character.images.face)
  self.garbagePerMinuteRow = self:addRow(self, images.IMG_gpm)
  self.movesRow = self:addRow(self, images.IMG_cursorCount)
  self.swapsRow = self:addRow(self, images.IMG_swap)
  self.actionsPerMinuteRow = self:addRow(self, images.IMG_apm)

  local attacks = UiElement({
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, clip = {vertical = true}}
  })
  self.chainColumn = UiElement({layoutRules = {sizing = {horizontal = Layout.fixed(CHAINS_WIDTH)}, layoutDirection = "topToBottom"}})
  self.comboColumn = UiElement({layoutRules = {sizing = {horizontal = Layout.GROW}, layoutDirection = "topToBottom"}})
  attacks:addChild(self.chainColumn)
  attacks:addChild(self.comboColumn)
  self:addChild(attacks)
end, UiElement)

StackStatistics.TYPE = "StackStatistics"

---@param parent UiElement
---@param icon love.Texture?
---@return StatisticsRow
function StackStatistics:addRow(parent, icon)
  local row = StatisticsRow({icon = icon})
  parent:addChild(row)
  return row
end

-- Shows how many attacks of the size there were, in a row between those of smaller and larger ones, or no row for none
---@param rows table<integer, StatisticsRow>
---@param column UiElement
---@param size integer
---@param count integer
---@param cardImage love.Texture? of attacks of the size, nil shows none
function StackStatistics:showAttackCount(rows, column, size, count, cardImage)
  local row = rows[size]
  if not row then
    if count == 0 or not cardImage then
      return
    end
    row = self:addRow(column, cardImage)
    rows[size] = row
    local place = 1
    for otherSize in pairs(rows) do
      if otherSize < size then
        place = place + 1
      end
    end
    column:moveChild(row, place)
  end
  if row.isVisible ~= (count > 0) then
    row:setHiddenAndFloating(count == 0)
  end
  row:setText(count)
end

-- Writes the statistics as they are now
function StackStatistics:updateSelf()
  local analytic, theme = self.analytic, self.stack.theme
  local data = analytic.data
  self.panelsRow:setText(data.destroyed_panels)
  self.garbageRow:setText(data.sent_garbage_lines)
  self.garbagePerMinuteRow:setText(analytic.lastGPM .. "/m")
  self.movesRow:setText(data.move_count)
  self.swapsRow:setText(data.swap_count)
  self.actionsPerMinuteRow:setText(analytic.lastAPM .. "/m")

  local limit = theme.chainCardLimit
  for size = SMALLEST_CHAIN, limit do
    self:showAttackCount(self.chainRows, self.chainColumn, size, data.reached_chains[size] or 0, theme:chainImage(size))
  end
  local longerCount = analytic:compute_above_chain_card_limit(limit)
  self:showAttackCount(self.chainRows, self.chainColumn, limit + 1, longerCount, theme:chainImage(0))
  for size = SMALLEST_COMBO, LARGEST_COMBO do
    self:showAttackCount(self.comboRows, self.comboColumn, size, data.used_combos[size] or 0, theme:comboImage(size))
  end
end

function StackStatistics:drawSelf()
  GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height, 0, 0, 0, 0.5)
end

return StackStatistics
