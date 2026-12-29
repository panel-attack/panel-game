local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")
local ReplayCardPlayerDetails = require("client.src.scenes.components.ReplayCardPlayerDetails")

local GROWING_WIDTH_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local LINE_FONT_SIZE = 15
local PLAYERS_GAP = 6

-- The card over a list of replays showing the selected one: a line of its mode, when it was recorded, whether it was ranked and
-- its stage, and a line for each player. The winner shows only while the results are shown.
---@class ReplayCard : MenuCard
---@field lineLabel Label the replay's mode, date and time, ranked or casual and stage, or that its file can't be read
---@field players UiElement a ReplayCardPlayerDetails for each player, kept for the next replay shown and hidden while it has
--- fewer players
---@field note Label says why the replay can't be watched, out of the flow for one that can
---@overload fun(options: UiElementOptions): ReplayCard
local ReplayCard = class(
---@param self ReplayCard
---@param options UiElementOptions
function(self, options)
  self.lineLabel = ui.Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = LINE_FONT_SIZE,
                             textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE, shrinksToFit = true})
  self:addChild(self.lineLabel)

  self.players = ui.UiElement({layoutRules = {sizing = GROWING_WIDTH_SIZING, layoutDirection = "topToBottom",
                                              childGap = PLAYERS_GAP}})
  self:addChild(self.players)

  self.note = ui.MenuCard.createDescription({text = "rp_browser_wrong_version"})
  self:addChild(self.note)
end, ui.MenuCard)

ReplayCard.TYPE = "ReplayCard"

-- Shows the replay: its line, a line for each player with their character, and a note when it can't be watched. Its length and
-- score are left to its row.
---@param entry ReplayEntry
---@param showsResults boolean whether the winner is shown
function ReplayCard:updateForReplay(entry, showsResults)
  self.lineLabel:setText(ReplayTextFormatter.getCardLine(entry))
  local playerCount = entry:getPlayerCount()
  local showsWinner = false
  for i = 1, playerCount do
    showsWinner = showsWinner or ReplayTextFormatter.isWinner(entry, i, showsResults)
  end
  local lines = self.players.children
  for i = #lines + 1, playerCount do
    self.players:addChild(ReplayCardPlayerDetails({}))
  end
  for i, line in ipairs(lines) do
    ---@cast line ReplayCardPlayerDetails
    local isShown = i <= playerCount
    line:setHiddenAndFloating(not isShown)
    if isShown then
      line:updateForPlayer({name = ReplayTextFormatter.getPlayerName(entry, i), detail = ReplayTextFormatter.getPlayerDetail(entry, i),
                       isWinner = ReplayTextFormatter.isWinner(entry, i, showsResults), leavesChipRoom = showsWinner,
                       characterIcon = ReplayTextFormatter.getCharacterIcon(entry, i)})
    end
  end
  self.players:setHiddenAndFloating(playerCount == 0)
  self.note:setHiddenAndFloating(entry:canBeViewed())
end

-- Shows a replay file that can't be read, by its file name, saying so
---@param fileName string
function ReplayCard:updateForUnreadableFile(fileName)
  self.lineLabel:setText(fileName .. " · " .. loc("rp_unreadable"))
  self.players:setHiddenAndFloating(true)
  self.note:setHiddenAndFloating(true)
end

return ReplayCard
