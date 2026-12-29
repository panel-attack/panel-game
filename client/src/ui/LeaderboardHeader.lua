local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local LeaderboardMenuItem = require(PATH .. ".LeaderboardMenuItem")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(34)}
local FONT_SIZE = 14

-- Creates a column name of the header
---@param text string localization key
---@return Label
local function createColumnName(text)
  return Label({text = text, fontName = Theme.FONT_NAMES.STRONG, fontSize = FONT_SIZE, shrinksToFit = true,
                textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
end

-- The bar naming a leaderboard's columns, rank, player and rating, lined up with its lines and drawn from its theme's UI style
-- file.
---@class LeaderboardHeader : UiElement
---@overload fun(options: UiElementOptions): LeaderboardHeader
local LeaderboardHeader = class(
---@param self LeaderboardHeader
function(self, options)
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("padding", LeaderboardMenuItem.PADDING)
  self:setLayoutRule("childGap", LeaderboardMenuItem.GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  local rankColumn = UIElement({layoutRules = {sizing = LeaderboardMenuItem.RANK_COLUMN_SIZING}})
  rankColumn:addChild(createColumnName("lb_rank"))
  local playerColumn = UIElement({layoutRules = {sizing = LeaderboardMenuItem.NAME_COLUMN_SIZING}})
  playerColumn:addChild(createColumnName("lb_player"))
  local ratingColumn = UIElement({layoutRules = {sizing = LeaderboardMenuItem.RATING_COLUMN_SIZING,
                                                 childAlignment = Layout.CENTER}})
  ratingColumn:addChild(createColumnName("lb_rating"))
  self:addChild(rankColumn)
  self:addChild(playerColumn)
  self:addChild(ratingColumn)
end, UIElement)

LeaderboardHeader.TYPE = "LeaderboardHeader"
LeaderboardHeader.uiStyle = "LeaderboardHeader"

return LeaderboardHeader
