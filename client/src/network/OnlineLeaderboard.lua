local class = require("common.lib.class")
local Time = require("common.lib.Time")
local GameModes = require("common.data.GameModes")

---@class RankedPlayer
---@field onlinePlayer OnlinePlayer
---@field versusRating ModeRating
---@field leagueName string? the name of their rating's league, nil when the server sent no league ladder
---@field isOwn boolean whether the player is the one playing
---@field rank integer their place among everyone ranked, 1 for the best
---@field daysSinceLastRankedGame integer? how many days before today their last ranked game was, nil for a player of no ranked
--- game since 2026-10-12

-- A line of the leaderboard as it is shown: a player and their place among the players shown with them, of every league
---@class LeaderboardLine
---@field player RankedPlayer
---@field rank integer

-- The server's leaderboard of versus as the lobby shows it: the ranked players best first, each with their league, whether they
-- are the one playing and how long ago they played their last ranked game
---@class OnlineLeaderboard
---@field players RankedPlayer[] best first
---@field ownPlayer RankedPlayer? the one playing, nil when they aren't ranked
---@overload fun(report: OnlinePlayer[], leagueLadder: LeagueLadder?, ownPublicPlayerID: PublicPlayerID?): OnlineLeaderboard
local OnlineLeaderboard = class(
---@param self OnlineLeaderboard
---@param report OnlinePlayer[] the server's ranked players, best first
---@param leagueLadder LeagueLadder? the leagues the server ranks by, nil for a server that sent none
---@param ownPublicPlayerID PublicPlayerID? the one playing's, nil before they logged in
function(self, report, leagueLadder, ownPublicPlayerID)
  self.players = {}
  local today = Time.getUTCToday()
  for rank, onlinePlayer in ipairs(report) do
    local versusRating = assert(onlinePlayer:getRating(GameModes.IDs.TWO_PLAYER_VS), "the server sent a ranked player without a versus rating")
    local player = {onlinePlayer = onlinePlayer, versusRating = versusRating, rank = rank,
                    isOwn = onlinePlayer.publicPlayerID ~= nil and onlinePlayer.publicPlayerID == ownPublicPlayerID,
                    daysSinceLastRankedGame = versusRating:getDaysSinceLastRankedGame(today)}
    if leagueLadder then
      player.leagueName = leagueLadder:getLeagueName(versusRating.rating)
    end
    if player.isOwn then
      self.ownPlayer = player
    end
    self.players[rank] = player
  end
end)

-- Returns whether the player is among the players of a ranked game in the last days, which the one playing always is
---@param player RankedPlayer
---@param mostDays integer? nil for every player
---@return boolean
function OnlineLeaderboard:hasPlayedWithin(player, mostDays)
  if mostDays == nil or player.isOwn then
    return true
  end
  return player.daysSinceLastRankedGame ~= nil and player.daysSinceLastRankedGame <= mostDays
end

-- Returns the lines of the players of the league, or of every league, who played a ranked game in the last days, best first,
-- each ranked among every league's players who did
---@param leagueName string? nil for every league
---@param mostDays integer? nil for every player
---@return LeaderboardLine[]
function OnlineLeaderboard:getLines(leagueName, mostDays)
  local lines = {}
  local rank = 0
  for _, player in ipairs(self.players) do
    if self:hasPlayedWithin(player, mostDays) then
      rank = rank + 1
      if leagueName == nil or player.leagueName == leagueName then
        lines[#lines + 1] = {player = player, rank = rank}
      end
    end
  end
  return lines
end

return OnlineLeaderboard
