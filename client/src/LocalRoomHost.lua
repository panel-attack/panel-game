local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local BoostRule = require("common.data.BoostRule")
local tableUtils = require("common.lib.tableUtils")
local MatchResults = require("client.src.MatchResults")

local EXTRA_HEALTH_PER_MULTIPLIER = 100

-- Runs a room of players on this computer: its matches start once everyone is ready and count here, and the players who want it
-- get their boosts adjusted after each.
---@class LocalRoomHost : RoomHost
---@field package room BattleRoom
---@field package boosts table<Player, Boost> what the room's matches came to for each player, whether they use it or not
---@overload fun(room: BattleRoom): LocalRoomHost
local LocalRoomHost = class(
---@param self LocalRoomHost
---@param room BattleRoom
function(self, room)
  self.room = room
  self.boosts = {}
end)

---@param player Player
---@return boolean
local function hasInput(player)
  if not player.human or player.settings.inputMethod == "touch" then
    return true
  end
  return player.inputConfiguration ~= nil
end

-- Starts a match as soon as everyone is ready for it
function LocalRoomHost:update()
  local room = self.room
  local isEveryoneReady = tableUtils.trueForAll(room.players, function(player)
    return player.settings.wantsReady and hasInput(player)
  end)
  if isEveryoneReady and room.allAssetsLoaded and self:areTeamsReady() then
    self:startMatch()
  end
end

-- Returns the settings only the players of a local room have
---@return PlayerSettingName[]
function LocalRoomHost:listHostSettings()
  local names = {}
  if self:canPickTeams() then
    names[1] = "team"
  end
  local mode = self.room.mode
  local isEveryoneHuman = tableUtils.trueForAll(self.room.players, function(player) return player:isHuman() end)
  if #self.room.players > 1 and isEveryoneHuman and mode.stackInteraction == GameModes.StackInteractions.VERSUS then
    names[#names + 1] = "healthBoost"
    names[#names + 1] = "attackBoost"
  end
  return names
end

-- Returns if the players can play each other, which they can't while they are all on one team
---@return boolean
function LocalRoomHost:areTeamsReady()
  return not self:canPickTeams() or #self:listTeams() > 1
end

-- Returns if the players pick teams, as there are enough of them to share one and still have an opponent
---@return boolean
function LocalRoomHost:canPickTeams()
  return self.room.mode.matchRules.teams ~= nil and #self.room.players > 2
end

-- Returns the stack indexes of each team that has players, which are the players' places in the room
---@return integer[][]
function LocalRoomHost:listTeams()
  local teams, teamsByNumber = {}, {}
  for i, player in ipairs(self.room.players) do
    local number = player.settings.team
    if not teamsByNumber[number] then
      teamsByNumber[number] = {}
      teams[#teams + 1] = teamsByNumber[number]
    end
    table.insert(teamsByNumber[number], i)
  end
  return teams
end

function LocalRoomHost:startMatch()
  local room = self.room
  if self:canPickTeams() then
    room.mode.matchRules = shallowcpy(room.mode.matchRules)
    room.mode.matchRules.teams = self:listTeams()
  end
  local overrides = {}
  for _, player in ipairs(room.players) do
    player.boost = self:getNextBoost(player)
    if player.boost then
      local levelData = room:getStackSettings(player).levelData
      overrides[player] = {levelData = self.createLevelData(levelData, player.boost), unadjustedLevelData = levelData}
    end
  end
  room:startMatch(nil, {stackSettingOverrides = overrides})
end

-- Returns the boost the player plays the next match with, without the parts they don't want
---@param player Player
---@return Boost? # nil if they want none
function LocalRoomHost:getNextBoost(player)
  local settings = player.settings
  if not settings.hasHealthBoost and not settings.hasAttackBoost then
    return nil
  end
  local adjusted = self:getAdjustedBoost(player)
  ---@type Boost
  local boost = {healthMultiplier = 1, attackMultiplier = 1, extraHealth = 0}
  if settings.hasHealthBoost then
    boost.healthMultiplier = adjusted.healthMultiplier
    boost.extraHealth = math.round((adjusted.healthMultiplier - 1) * EXTRA_HEALTH_PER_MULTIPLIER)
  end
  if settings.hasAttackBoost then
    boost.attackMultiplier = adjusted.attackMultiplier
  end
  return boost
end

---@param player Player
---@return Boost
function LocalRoomHost:getAdjustedBoost(player)
  return self.boosts[player] or {healthMultiplier = 1, attackMultiplier = 1}
end

-- Returns the level data with the boost in it
---@param unadjustedLevelData LevelData
---@param boost Boost
---@return LevelData
function LocalRoomHost.createLevelData(unadjustedLevelData, boost)
  local levelData = deepcpy(unadjustedLevelData)
  levelData:setMaxHealth(levelData.maxHealth + boost.extraHealth)
  levelData:setAttackMultiplier(boost.attackMultiplier)
  return levelData
end

-- Counts a match that has a result and adjusts the boosts to it
---@param match ClientMatch
function LocalRoomHost:onMatchEnded(match)
  if match.engine.aborted then
    return
  end
  for _, winner in ipairs(match:getWinningTeam() or {}) do
    winner:incrementWinCount()
  end
  self.room:countPlayedMatch()
  self:adjustBoosts(match)
end

-- Adjusts the parts of the boosts the players want.
---@param match ClientMatch
function LocalRoomHost:adjustBoosts(match)
  local wantsBoost = tableUtils.trueForAny(self.room.players, function(player) return player.boost ~= nil end)
  if not wantsBoost then
    return
  end
  local performances = MatchResults.getPerformances(match)
  local averageFrames, averageAttackRate = BoostRule.getAverages(performances)
  for i, performance in pairs(performances) do
    local player = self.room.players[i]
    local boost = self:getAdjustedBoost(player)
    local adjusted = BoostRule.adjustBoost(boost, performance, averageFrames, averageAttackRate)
    if player.settings.hasHealthBoost then
      boost.healthMultiplier = adjusted.healthMultiplier
    end
    if player.settings.hasAttackBoost then
      boost.attackMultiplier = adjusted.attackMultiplier
    end
    self.boosts[player] = boost
  end
  self.room:emitSignal("boostsChanged")
end

return LocalRoomHost
