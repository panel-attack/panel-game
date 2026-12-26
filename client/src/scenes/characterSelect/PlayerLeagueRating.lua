local class = require("common.lib.class")
local ui = require("client.src.ui")
local PlayerTexts = require("client.src.scenes.characterSelect.PlayerTexts")

local SIZE = 48
local FONT_SIZE = 13

---@class PlayerLeagueRatingOptions : LeagueRatingPictureOptions
---@field player Player

-- A player's league and rating as they change, or how many placement matches they have played while they are in placement.
---@class PlayerLeagueRating : LeagueRatingPicture
---@field player Player
---@overload fun(options: PlayerLeagueRatingOptions): PlayerLeagueRating
local PlayerLeagueRating = class(
---@param self PlayerLeagueRating
---@param options PlayerLeagueRatingOptions
function(self, options)
  self.player = options.player
  self:refresh()
  self.player:connectSignal("ratingChanged", self, self.refresh)
  self.player:connectSignal("leagueChanged", self, self.refresh)
end, ui.LeagueRatingPicture)
PlayerLeagueRating.TYPE = "PlayerLeagueRating"

---@param player Player
---@return PlayerLeagueRating
function PlayerLeagueRating.create(player)
  return PlayerLeagueRating({player = player, size = SIZE, fontSize = FONT_SIZE})
end

-- Shows the player's rating, or nothing before the server has sent one
function PlayerLeagueRating:refresh()
  local player = self.player
  self:setHiddenAndFloating(player.rating == nil)
  if player.rating then
    local league = player.league
    self:showRating(PlayerTexts.getPlacementProgress(player) or player.rating, league and league.name)
  end
end

return PlayerLeagueRating
