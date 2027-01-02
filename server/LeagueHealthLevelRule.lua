local class = require("common.lib.class")
local LevelPresets = require("common.data.LevelPresets")
local tableUtils = require("common.lib.tableUtils")

local STARTING_HEALTH_OF_LOWEST_LEAGUE = 100
local STARTING_HEALTH_OF_HIGHEST_LEAGUE = 50
local STARTING_HEALTH_WITHOUT_LEAGUE = 75

local LEVEL = 10

-- Has everyone in a room play the same level, whatever they chose, with health that lasts the whole match and is set by their
-- league and, if the room has boosts, their boost.
---@class LeagueHealthLevelRule : LevelRule
---@field package leaderboard Leaderboard?
---@field package boosts Boosts? nil if everyone plays without one
---@overload fun(leaderboard: Leaderboard?, boosts: Boosts?): LeagueHealthLevelRule
local LeagueHealthLevelRule = class(
---@param self LeagueHealthLevelRule
---@param leaderboard Leaderboard? the one with the players' leagues, nil if nobody has one
---@param boosts Boosts? nil has everyone play without one
function(self, leaderboard, boosts)
  self.leaderboard = leaderboard
  self.boosts = boosts
end)

LeagueHealthLevelRule.isLevelChosen = false

-- Returns the health the player's league gives them at the start of a match, before their boost. It falls by the same
-- amount from each league to the next higher one.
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

-- Creates the level data the player plays with, with the health and attacks any boost gives them
---@param player ServerPlayer
---@return LevelData
function LeagueHealthLevelRule:createLevelData(player)
  local levelData = LevelPresets.getModern(LEVEL)
  local health = self:getStartingHealth(player)
  local boosts = self.boosts
  if boosts then
    local boost = boosts:getBoost(player.publicPlayerID)
    health = math.round(health * boost.healthMultiplier)
    levelData:setAttackMultiplier(boost.attackMultiplier)
  end
  levelData:setMaxHealth(health)
  levelData.healthLastsWholeMatch = true
  levelData.garbageDamage = {combo = {1}, chain = {1}, metal = 1}
  return levelData
end

-- Returns the number shown as everyone's level
---@return integer
function LeagueHealthLevelRule:getShownLevel()
  return LEVEL
end

-- Returns the player's boost as it is now, to be sent to clients
---@param player ServerPlayer
---@return Boost? # nil if the room has none
function LeagueHealthLevelRule:getBoost(player)
  local boosts = self.boosts
  if boosts then
    return boosts:createBoostToSend(player.publicPlayerID)
  end
end

-- Adjusts any boosts to how everyone did in the match
---@param game ServerGame
function LeagueHealthLevelRule:onMatchEnded(game)
  local boosts = self.boosts
  if boosts then
    boosts:adjustToMatch(game:getPerformances())
  end
end

return LeagueHealthLevelRule
