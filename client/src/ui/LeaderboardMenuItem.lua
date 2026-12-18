local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local PADDING = {left = 24, right = 24, top = 0, bottom = 0}
local GAP = 14
local RANK_WIDTH = 52
local SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(Layout.TOUCH_TARGET_SIZE)}
local RANK_COLUMN_SIZING = {horizontal = Layout.fixed(RANK_WIDTH)}
local NAME_COLUMN_SIZING = {horizontal = Layout.grow(0)}
local RATING_WIDTH = 112
local RATING_COLUMN_SIZING = {horizontal = Layout.fixed(RATING_WIDTH), vertical = Layout.GROW}
local RATING_COLUMN_ALIGNMENT = {x = "right", y = "center"}
local LEAGUE_PICTURE_SIZE = 28
local LEAGUE_PICTURE_GAP = 10
local TEXT_FONT_SIZE = 20
local DRAW_STATES = {"default", "shaded", "own", "selected", "pressed"}

---@class LeaderboardMenuItemOptions : UiElementOptions
---@field rank integer
---@field name string the player's name
---@field rating number
---@field leaguePicture love.Texture? the picture of the player's league, nil for a league without one, whose room stays empty
---@field isShaded boolean? whether the line is shaded, as every other line of the table is
---@field isOwn boolean? whether the line is the player's own, which shows highlighted

---@param text string
---@param shrinksToFit boolean whether the text shrinks to fit its column
---@return Label # a text of a line, the rank, the name or the rating, each written alike
local function createText(text, shrinksToFit)
  return Label({text = text, translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = TEXT_FONT_SIZE,
                shrinksToFit = shrinksToFit, textColorName = Theme.TEXT_COLOR_NAMES.NORMAL})
end

-- A line of a leaderboard's table, a player's rank, their name, and their rating with the picture of their league right of it,
-- drawn from its theme's UI style file.
---@class LeaderboardMenuItem : MenuItem
---@field isShaded boolean whether the line is shaded, as every other line of the table is
---@field rankLabel Label
---@field ratingLabel Label
---@field leaguePicture ImageContainer? the picture of the player's league, nil for a league without one
---@overload fun(options: LeaderboardMenuItemOptions): LeaderboardMenuItem
local LeaderboardMenuItem = class(
---@param self LeaderboardMenuItem
---@param options LeaderboardMenuItemOptions
function(self, options)
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childGap", GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self.isShaded = options.isShaded == true
  local rankColumn = UIElement({layoutRules = {sizing = RANK_COLUMN_SIZING}})
  self.rankLabel = createText(tostring(options.rank), true)
  rankColumn:addChild(self.rankLabel)
  local nameColumn = UIElement({layoutRules = {sizing = NAME_COLUMN_SIZING, childAlignment = Layout.CENTER_VERTICALLY}})
  self.title = createText(options.name, true)
  nameColumn:addChild(self.title)
  local ratingColumn = UIElement({layoutRules = {sizing = RATING_COLUMN_SIZING, childGap = LEAGUE_PICTURE_GAP,
                                                 childAlignment = RATING_COLUMN_ALIGNMENT}})
  self.ratingLabel = createText(tostring(options.rating), false)
  ratingColumn:addChild(self.ratingLabel)
  local leaguePictureSizing = Layout.fixedSize(LEAGUE_PICTURE_SIZE, LEAGUE_PICTURE_SIZE)
  if options.leaguePicture then
    self.leaguePicture = ImageContainer({image = options.leaguePicture, layoutRules = {sizing = leaguePictureSizing}})
    ratingColumn:addChild(self.leaguePicture)
  else
    ratingColumn:addChild(UIElement({layoutRules = {sizing = leaguePictureSizing}}))
  end
  self:addChild(rankColumn)
  self:addChild(nameColumn)
  self:addChild(ratingColumn)
  self:applySelectionColors()
end, MenuItem)

LeaderboardMenuItem.TYPE = "LeaderboardMenuItem"
LeaderboardMenuItem.uiStyle = "LeaderboardMenuItem"
LeaderboardMenuItem.PADDING = PADDING
LeaderboardMenuItem.GAP = GAP
LeaderboardMenuItem.RANK_COLUMN_SIZING = RANK_COLUMN_SIZING
LeaderboardMenuItem.NAME_COLUMN_SIZING = NAME_COLUMN_SIZING
LeaderboardMenuItem.RATING_COLUMN_SIZING = RATING_COLUMN_SIZING

---@return string[]
function LeaderboardMenuItem:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the pressed, selected or own state as a row's, else the shaded state for a shaded line, else the default one
---@return string
function LeaderboardMenuItem:getCurrentDrawState()
  local state = MenuItem.getCurrentDrawState(self)
  if state == "default" and self.isShaded then
    return "shaded"
  end
  return state
end

---@return ThemeTextColorName # the color of the rank and name: the accent color on the player's own line while the selection
--- isn't on it, as a row's colors otherwise
function LeaderboardMenuItem:getTextColorName()
  if self.isOwn and not self.isSelected then
    return Theme.TEXT_COLOR_NAMES.ACCENT
  end
  return MenuItem.getTextColorName(self)
end

-- Writes the rank and the rating in the name's color, the selected color while the selection is on the line
function LeaderboardMenuItem:applySelectionColors()
  MenuItem.applySelectionColors(self)
  self.rankLabel:setTextColorName(self:getTextColorName())
  self.ratingLabel:setTextColorName(self:getTextColorName())
end

return LeaderboardMenuItem
