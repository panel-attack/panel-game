local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local BoostRule = require("common.data.BoostRule")
local Label = require("client.src.ui.Label")
local Layout = require("client.src.ui.Layout")
local MatchResultsRow = require("client.src.ui.MatchResultsRow")
local MenuRowsArea = require("client.src.ui.MenuRowsArea")
local BarPart = require("client.src.ui.BarPart")
local Theme = require("client.src.mods.Theme")
local UiElement = require("client.src.ui.UIElement")

local PADDING = 10
local TITLE_HEIGHT = 34
local TITLE_FONT_SIZE = 20
local COLUMN_NAMES_HEIGHT = 26
local LEGEND_FONT_SIZE = 14
local LEGEND_BAR_WIDTH = 18
local LEGEND_BAR_HEIGHT = 12
local LEGEND_LINE_WIDTH = 2
local LEGEND_BAR_GAP = 7
local LEGEND_GAP = 20

local MOST_UNCROWDED_ROWS = 10
---@type MatchResultsRowSizes
local ROW_SIZES = {rowHeight = 52, fontSize = 17, barHeight = 16, badgeSize = 26}
---@type MatchResultsRowSizes
local CROWDED_ROW_SIZES = {rowHeight = 40, fontSize = 14, barHeight = 9, badgeSize = 21}
local LEAST_ROW_HEIGHT = 24
local HEIGHT_WITHOUT_ROWS = 2 * PADDING + TITLE_HEIGHT + COLUMN_NAMES_HEIGHT
local COLUMN_WIDTH_PER_LONGEST_BAR = 1.01
local GROW_SECONDS = 0.8

---@class MatchResultsTableOptions : UiElementOptions
---@field results MatchResults
---@field title string already translated
---@field width number
---@field mostHeight number

-- Everyone's results in a match, one row each by place, only as high as the rows need. Where not every row fits it shows the best
-- places and this client's player, and where not every column fits, the most important ones. In a room with boosts its columns show
-- why each player's boost changes: how they compare with the average, which changes nothing near it.
---@class MatchResultsTable : MenuRowsArea
---@field results MatchResults
---@field titleLabel Label
---@field columns MatchResultsColumn[]
---@field rows MatchResultsRow[]
---@field secondsShown number
---@overload fun(options: MatchResultsTableOptions): MatchResultsTable
local MatchResultsTable = class(
---@param self MatchResultsTable
---@param options MatchResultsTableOptions
function(self, options)
  self.isTable = true
  self.results = options.results
  self.columns = MatchResultsRow.getColumns(self.results.hasBoosts, options.width - 2 * PADDING)
  self.secondsShown = 0
  local rowSizes = ROW_SIZES
  if #self.results.players > MOST_UNCROWDED_ROWS then
    rowSizes = CROWDED_ROW_SIZES
  end
  local shownResults = self:listResultsThatFit(options.mostHeight - HEIGHT_WITHOUT_ROWS, math.max(LEAST_ROW_HEIGHT, rowSizes.badgeSize))
  local height = math.min(options.mostHeight, HEIGHT_WITHOUT_ROWS + #shownResults * rowSizes.rowHeight)
  self:setLayoutRule("sizing", Layout.fixedSize(options.width, height))
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("padding", Layout.padding(PADDING))

  self:addTitleAndLegend(options.title)
  self:addChild(MatchResultsRow.createColumnNames(self.columns, COLUMN_NAMES_HEIGHT))
  self:addRows(shownResults, rowSizes)
end, MenuRowsArea)

MatchResultsTable.TYPE = "MatchResultsTable"
MatchResultsTable.LEAST_HEIGHT = HEIGHT_WITHOUT_ROWS + ROW_SIZES.badgeSize

-- Returns the results there is room for: the best places, the last of them giving way to this client's player if they are below
---@param height number
---@param leastRowHeight number
---@return PlayerResult[]
function MatchResultsTable:listResultsThatFit(height, leastRowHeight)
  local results = self.results.players
  local count = math.min(#results, math.max(1, math.floor(height / leastRowHeight)))
  local shown = {}
  for i = 1, count do
    shown[i] = results[i]
  end
  for i = count + 1, #results do
    if results[i].isOwn then
      shown[count] = results[i]
    end
  end
  return shown
end

-- Adds the title, and in a room with boosts what their marks in the columns of bars mean
---@param title string already translated
function MatchResultsTable:addTitleAndLegend(title)
  self.titleLabel = Label({
    text = title,
    translate = false,
    fontSize = TITLE_FONT_SIZE,
    shrinksToFit = true,
    layoutRules = {sizing = {horizontal = Layout.GROW}}
  }, Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL)
  local titleRow = UiElement({
    layoutRules = {
      sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(TITLE_HEIGHT)},
      padding = {left = PADDING, right = PADDING},
      childGap = LEGEND_GAP,
      childAlignment = Layout.CENTER_VERTICALLY
    }
  })
  titleRow:addChild(self.titleLabel)
  local hasBars = tableUtils.trueForAny(self.columns, function(column) return column.width == nil end)
  if self.results.hasBoosts and hasBars then
    titleRow:addChild(self.createLegendEntry("results_added_by_boost", "boost", LEGEND_BAR_WIDTH))
    titleRow:addChild(self.createLegendEntry("results_average", "average", LEGEND_LINE_WIDTH))
    titleRow:addChild(self.createLegendEntry("results_no_change", "unchanged", LEGEND_BAR_WIDTH))
  end
  self:addChild(titleRow)
end

-- Creates an entry of the legend: a small bar before what it means
---@param text string localization key
---@param kind BarPartKind
---@param barWidth number
---@return UiElement
function MatchResultsTable.createLegendEntry(text, kind, barWidth)
  local part = BarPart({kind = kind})
  part:setRange(0, 1)
  local bar = UiElement({layoutRules = {sizing = Layout.fixedSize(barWidth, LEGEND_BAR_HEIGHT)}})
  bar:addChild(part)
  local entry = UiElement({layoutRules = {childGap = LEGEND_BAR_GAP, childAlignment = Layout.CENTER_VERTICALLY}})
  entry:addChild(bar)
  entry:addChild(Label({text = text, fontSize = LEGEND_FONT_SIZE, shrinksToFit = true},
                       Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE))
  return entry
end

-- Adds a row for each result shown, the longest bar or the area around the average filling each column of bars
---@param shownResults PlayerResult[]
---@param sizes MatchResultsRowSizes
function MatchResultsTable:addRows(shownResults, sizes)
  local results = self.results
  local mostFramesSurvived = math.max(1, BoostRule.MOST_TIMES_AVERAGE_UNCHANGED * (results.averageFramesSurvived or 0))
  local mostLinesPerMinute = math.max(1, BoostRule.MOST_TIMES_AVERAGE_UNCHANGED * (results.averageLinesPerMinute or 0))
  for _, result in ipairs(results.players) do
    mostFramesSurvived = math.max(mostFramesSurvived, result.framesSurvived)
    mostLinesPerMinute = math.max(mostLinesPerMinute, result.garbageLinesPerMinute + result.boostLinesPerMinute)
  end
  self.rows = {}
  for i, result in ipairs(shownResults) do
    self.rows[i] = MatchResultsRow({
      result = result,
      results = results,
      columns = self.columns,
      isShaded = i % 2 == 1,
      sizes = sizes,
      mostFramesSurvived = mostFramesSurvived * COLUMN_WIDTH_PER_LONGEST_BAR,
      mostLinesPerMinute = mostLinesPerMinute * COLUMN_WIDTH_PER_LONGEST_BAR,
    })
    self:addChild(self.rows[i])
  end
end

-- Shows what the match changed about the boosts of the players it knows the new ones of
---@param nextBoosts table<PublicPlayerID, Boost>
function MatchResultsTable:setNextBoosts(nextBoosts)
  for _, row in ipairs(self.rows) do
    local nextBoost = nextBoosts[row.result.publicId]
    if nextBoost then
      row:setNextBoost(nextBoost)
    end
  end
end

---@param title string already translated
function MatchResultsTable:setTitle(title)
  self.titleLabel:setText(title, nil, false)
end

-- Lets the bars grow once the table is on screen
---@param dt number
function MatchResultsTable:updateSelf(dt)
  self.secondsShown = self.secondsShown + dt
  local shareLeftToGrow = 1 - math.min(1, self.secondsShown / GROW_SECONDS)
  for _, row in ipairs(self.rows) do
    row:setGrownShare(1 - shareLeftToGrow ^ 3)
  end
end

return MatchResultsTable
