local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local BoostChange = require("client.src.ui.BoostChange")
local ImageContainer = require("client.src.ui.ImageContainer")
local Label = require("client.src.ui.Label")
local Layout = require("client.src.ui.Layout")
local LeaderboardMenuItem = require("client.src.ui.LeaderboardMenuItem")
local PlaceBadge = require("client.src.ui.PlaceBadge")
local ResultBar = require("client.src.ui.ResultBar")
local Theme = require("client.src.mods.Theme")
local UiElement = require("client.src.ui.UIElement")

local PADDING = 10
local GAP = 12
local PLACE_WIDTH = 44
local NAME_WIDTH = 150
local NUMBER_WIDTH = 48
local HEALTH_LEFT_WIDTH = 86
local CHANGE_WIDTH = 92
local LEAST_BAR_WIDTH = 40

local ICON_SHARE = 0.95
local ICON_GAP = 4
local HEALTH_LEFT_COLOR = {1, 0.294, 0.333}
local CAPTION_FONT_SIZE = 14

---@class MatchResultsRowSizes
---@field rowHeight number at most
---@field fontSize integer
---@field barHeight number
---@field badgeSize number

---@class MatchResultsRowOptions : UiElementOptions
---@field result PlayerResult
---@field results MatchResults everyone's, with the averages
---@field columns MatchResultsColumn[]
---@field isShaded boolean whether the row is shaded, as every other one of the table is
---@field sizes MatchResultsRowSizes
---@field mostFramesSurvived number the time whose bar fills its column
---@field mostLinesPerMinute number the garbage whose bar fills its column

---@class MatchResultsColumn
---@field name string localization key
---@field width number? nil for a bar, which shares the room left with the other bars and has its number under the same name
---@field textAlign "center"? of the name, left if nil
---@field addTo fun(row: MatchResultsRow, options: MatchResultsRowOptions)

---@type MatchResultsColumn
local PLACE = {name = "results_place", width = PLACE_WIDTH, textAlign = "center", addTo = function(row) row:addPlace() end}
---@type MatchResultsColumn
local PLAYER = {name = "rp_filter_player", width = NAME_WIDTH, addTo = function(row) row:addName() end}
---@type MatchResultsColumn
local TIME_SURVIVED = {name = "results_time_survived", addTo = function(row, options) row:addTimeSurvived(options) end}
---@type MatchResultsColumn
local HEALTH_LEFT = {name = "results_health_left", width = HEALTH_LEFT_WIDTH, addTo = function(row) row:addHealthLeft() end}
---@type MatchResultsColumn
local NEXT_HEALTH = {name = "results_next_health", width = CHANGE_WIDTH, addTo = function(row) row.nextHealth = row:addChange() end}
---@type MatchResultsColumn
local GARBAGE_SENT = {name = "results_garbage_per_minute", addTo = function(row, options) row:addGarbageSent(options) end}
---@type MatchResultsColumn
local NEXT_ATTACKS = {name = "results_next_attacks", width = CHANGE_WIDTH,
                      addTo = function(row) row.nextAttacks = row:addChange() end}

local COLUMNS = {PLACE, PLAYER, GARBAGE_SENT, HEALTH_LEFT}
local COLUMNS_WITH_BOOSTS = {PLACE, PLAYER, TIME_SURVIVED, HEALTH_LEFT, NEXT_HEALTH, GARBAGE_SENT, NEXT_ATTACKS}

local COLUMNS_LEFT_OUT = {TIME_SURVIVED, GARBAGE_SENT, HEALTH_LEFT, NEXT_ATTACKS, NEXT_HEALTH}

---@param columns MatchResultsColumn[]
---@return number # the least width of a row with the columns
local function getLeastWidth(columns)
  local width = 2 * PADDING - GAP
  for _, column in ipairs(columns) do
    width = width + GAP + (column.width or LEAST_BAR_WIDTH + GAP + NUMBER_WIDTH)
  end
  return width
end

-- One player's result in a match: their place, name, garbage and health left. In a room with boosts also how long they
-- survived, and what the match changed about their boost.
---@class MatchResultsRow : UiElement
---@field result PlayerResult
---@field isShaded boolean
---@field sizes MatchResultsRowSizes
---@field bars ResultBar[]
---@field nextHealth BoostChange? nil without its column
---@field nextAttacks BoostChange? nil without its column
---@overload fun(options: MatchResultsRowOptions): MatchResultsRow
local MatchResultsRow = class(
---@param self MatchResultsRow
---@param options MatchResultsRowOptions
function(self, options)
  self.result = options.result
  self.isShaded = options.isShaded
  self.sizes = options.sizes
  self.bars = {}
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.grow(0, self.sizes.rowHeight)})
  self:setLayoutRule("padding", {left = PADDING, right = PADDING})
  self:setLayoutRule("childGap", GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)

  for _, column in ipairs(options.columns) do
    column.addTo(self, options)
  end
end, UiElement)

MatchResultsRow.TYPE = "MatchResultsRow"
MatchResultsRow.uiStyle = "LeaderboardMenuItem"

-- Returns the columns that fit the width
---@param hasBoosts boolean
---@param width number
---@return MatchResultsColumn[] # from left to right
function MatchResultsRow.getColumns(hasBoosts, width)
  local columns = COLUMNS
  if hasBoosts then
    columns = COLUMNS_WITH_BOOSTS
  end
  for _, column in ipairs(COLUMNS_LEFT_OUT) do
    if getLeastWidth(columns) <= width then
      break
    end
    columns = tableUtils.filter(columns, function(shown) return shown ~= column end)
  end
  return columns
end

-- Creates the names of the columns, placed as the columns of the rows are
---@param columns MatchResultsColumn[]
---@param height number
---@return UiElement
function MatchResultsRow.createColumnNames(columns, height)
  local names = UiElement({
    layoutRules = {
      sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(height)},
      padding = {left = PADDING, right = PADDING},
      childGap = GAP,
      childAlignment = Layout.CENTER_VERTICALLY
    }
  })
  for _, column in ipairs(columns) do
    local sizing = Layout.grow(0)
    if column.width then
      sizing = Layout.fixed(column.width)
    end
    names:addChild(Label({
      text = column.name,
      fontSize = CAPTION_FONT_SIZE,
      shrinksToFit = true,
      textAlign = column.textAlign,
      layoutRules = {sizing = {horizontal = sizing}}
    }, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE))
  end
  return names
end

-- Adds an empty column
---@param width number
---@param childAlignment LayoutChildAlignment
---@return UiElement
function MatchResultsRow:addCell(width, childAlignment)
  local cell = UiElement({
    layoutRules = {sizing = {horizontal = Layout.fixed(width)}, childAlignment = childAlignment, childGap = ICON_GAP}
  })
  self:addChild(cell)
  return cell
end

---@param text string
---@param width number
---@param colorName ThemeTextColorName
---@param textAlign ("left"|"right")? left by default
function MatchResultsRow:addText(text, width, colorName, textAlign)
  self:addChild(Label({
    text = text,
    translate = false,
    fontSize = self.sizes.fontSize,
    shrinksToFit = true,
    textAlign = textAlign,
    layoutRules = {sizing = {horizontal = Layout.fixed(width)}}
  }, Theme.FONT_NAMES.STRONG, colorName))
end

-- Adds a bar and its number
---@param options ResultBarOptions
---@param number string
function MatchResultsRow:addBar(options, number)
  local bar = ResultBar(options)
  self.bars[#self.bars + 1] = bar
  self:addChild(bar)
  self:addText(number, NUMBER_WIDTH, Theme.TEXT_COLOR_NAMES.NORMAL, "right")
end

function MatchResultsRow:addPlace()
  self:addCell(PLACE_WIDTH, Layout.CENTER):addChild(PlaceBadge({place = self.result.place, size = self.sizes.badgeSize}))
end

function MatchResultsRow:addName()
  local color = Theme.TEXT_COLOR_NAMES.NORMAL
  if self.result.isOwn then
    color = Theme.TEXT_COLOR_NAMES.ACCENT
  end
  self:addText(self.result.name, NAME_WIDTH, color)
end

---@param options MatchResultsRowOptions
function MatchResultsRow:addTimeSurvived(options)
  local framesSurvived = self.result.framesSurvived
  self:addBar({kind = "timeSurvived", height = self.sizes.barHeight, amount = framesSurvived, boostAmount = 0,
               average = options.results.averageFramesSurvived, most = options.mostFramesSurvived},
              frames_to_time_string(framesSurvived, false))
end

---@param options MatchResultsRowOptions
function MatchResultsRow:addGarbageSent(options)
  local linesPerMinute = self.result.garbageLinesPerMinute
  self:addBar({kind = "garbageSent", height = self.sizes.barHeight, amount = linesPerMinute,
               boostAmount = self.result.boostLinesPerMinute, average = options.results.averageLinesPerMinute,
               most = options.mostLinesPerMinute},
              string.format("%.1f", linesPerMinute))
end

-- Adds the health of a player who was still in at the end after a heart, and nothing for the others
function MatchResultsRow:addHealthLeft()
  local cell = self:addCell(HEALTH_LEFT_WIDTH, Layout.CENTER_VERTICALLY)
  if not self.result.healthLeft then
    return
  end
  local iconSize = self.sizes.fontSize * ICON_SHARE
  cell:addChild(ImageContainer({
    image = GAME.theme:loadMenuImage("icons/heart"),
    color = HEALTH_LEFT_COLOR,
    layoutRules = {sizing = Layout.fixedSize(iconSize, iconSize)}
  }))
  local label = Label({text = tostring(self.result.healthLeft), translate = false, fontSize = self.sizes.fontSize, shrinksToFit = true},
                      Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  label.textColor = HEALTH_LEFT_COLOR
  cell:addChild(label)
end

-- Adds a change that says the match changed nothing, until the server told the new boost
---@return BoostChange
function MatchResultsRow:addChange()
  local change = BoostChange({fontSize = self.sizes.fontSize})
  self:addCell(CHANGE_WIDTH, Layout.CENTER_VERTICALLY):addChild(change)
  return change
end

-- Shows what the match changed about the boost
---@param nextBoost Boost the player's in the next match
function MatchResultsRow:setNextBoost(nextBoost)
  local boost, nextHealth, nextAttacks = self.result.boost, self.nextHealth, self.nextAttacks
  if boost and nextHealth then
    nextHealth:setChange(boost.healthMultiplier, nextBoost.healthMultiplier)
  end
  if boost and nextAttacks then
    nextAttacks:setChange(boost.attackMultiplier, nextBoost.attackMultiplier)
  end
end

-- Sets how much of their length the bars have reached
---@param share number from 0 to 1
function MatchResultsRow:setGrownShare(share)
  for _, bar in ipairs(self.bars) do
    bar:setGrownShare(share)
  end
end

MatchResultsRow.getAllDrawStates = LeaderboardMenuItem.getAllDrawStates

---@return string
function MatchResultsRow:getCurrentDrawState()
  if self.result.isOwn then
    return "own"
  elseif self.isShaded then
    return "shaded"
  end
  return "default"
end

return MatchResultsRow
