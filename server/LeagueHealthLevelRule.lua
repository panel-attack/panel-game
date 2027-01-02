local class = require("common.lib.class")
local LevelPresets = require("common.data.LevelPresets")
local tableUtils = require("common.lib.tableUtils")

local STARTING_HEALTH_OF_LOWEST_LEAGUE = 100
local STARTING_HEALTH_OF_HIGHEST_LEAGUE = 50
local STARTING_HEALTH_WITHOUT_LEAGUE = 75

local LEVEL = 10

-- Has everyone in a room play the same level, whatever they chose, with health that lasts the whole match and is set by their
-- league.
---@class LeagueHealthLevelRule : LevelRule
---@field package leaderboard Leaderboard?
---@overload fun(leaderboard: Leaderboard?): LeagueHealthLevelRule
local LeagueHealthLevelRule = class(
---@param self LeagueHealthLevelRule
---@param leaderboard Leaderboard? the one with the players' leagues, nil if nobody has one
function(self, leaderboard)
  self.leaderboard = leaderboard
end)

LeagueHealthLevelRule.isLevelChosen = false

-- Returns the health the player's league gives them at the start of a match. It falls by the same amount from each league to
-- the next higher one.
---@param player ServerPlayer
---@return integer
function LeagueHealthLevelRule:getStartingHealth(player)
  local leaderboard = self.leaderboard
  if not leaderboard or leaderboard:getPlacementProgress(player) then
    return STARTING_HEALTH_WITHOUT_LEAGUE
  end
  local ladder = leaderboard.leagueLadder
  local league = ladder:getLeagueForRating(leaderboard:getRating(player))
  local shareOfLadder = (tableUtils.indexOf(ladder.leagues, league) - 1) / (#ladder.leagues - 1)
  local healthLostToHighest = STARTING_HEALTH_OF_LOWEST_LEAGUE - STARTING_HEALTH_OF_HIGHEST_LEAGUE
  return math.round(STARTING_HEALTH_OF_LOWEST_LEAGUE - shareOfLadder * healthLostToHighest)
end

-- Creates the level data the player plays with
---@param player ServerPlayer
---@return LevelData
function LeagueHealthLevelRule:createLevelData(player)
  local levelData = LevelPresets.getModern(LEVEL)
  levelData:setMaxHealth(self:getStartingHealth(player))
  levelData.healthLastsWholeMatch = true
  levelData.garbageDamage = {combo = {1}, chain = {1}, metal = 1}
  return levelData
end

-- Returns the number shown as everyone's level
---@return integer
function LeagueHealthLevelRule:getShownLevel()
  return LEVEL
end

return LeagueHealthLevelRule
