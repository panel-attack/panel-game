local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local NumberLabel = require(PATH .. ".NumberLabel")
local class = require("common.lib.class")
local util = require("common.lib.util")
local Theme = require("client.src.mods.Theme")

local PADDING = 5
local MAX_WIDTH = 48
local FONT_HEIGHT_SHARE = 0.66

---@class WinCountPlateOptions : UiElementOptions
---@field players MatchParticipant[]
---@field teamNumber integer
---@field height number

-- How often a team won, in its color. Whoever lays it out sizes its width by showWinCount.
---@class WinCountPlate : UiElement
---@field players MatchParticipant[] of the team
---@field height number
---@field label NumberLabel
---@overload fun(options: WinCountPlateOptions): WinCountPlate
local WinCountPlate = class(
---@param self WinCountPlate
---@param options WinCountPlateOptions
function(self, options)
  self.players = options.players
  self.height = options.height
  self.label = NumberLabel({
    text = self:getText(),
    translate = false,
    fontSize = math.floor(self.height * FONT_HEIGHT_SHARE),
    shrinksToFit = true,
    textAlign = "center",
    paddingLeft = PADDING,
    paddingRight = PADDING,
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}}
  }, Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL)
  self.label.textColor = GAME.theme:getTeamColor(options.teamNumber)
  self:addChild(self.label)
end, UiElement)

WinCountPlate.TYPE = "WinCountPlate"
WinCountPlate.uiStyle = "BackingPanel"

-- Returns the highest win count of the team's players, who may have joined at different times
---@return string
function WinCountPlate:getText()
  local winCount = 0
  for _, player in ipairs(self.players) do
    winCount = math.max(winCount, player:getWinCountForDisplay())
  end
  return tostring(winCount)
end

-- Writes the win count the team has now
---@return number width for the plate to have room for it, or less for a long one, which is written smaller
function WinCountPlate:showWinCount()
  self.label:setText(self:getText())
  local fittingWidth = self.label:measureContentWidth() + 2 * PADDING
  return util.bound(self.height, fittingWidth, MAX_WIDTH)
end

return WinCountPlate
