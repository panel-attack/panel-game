local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")

-- Runs a room of players on this computer: its matches start once everyone is ready and count here.
---@class LocalRoomHost : RoomHost
---@field package room BattleRoom
---@overload fun(room: BattleRoom): LocalRoomHost
local LocalRoomHost = class(
---@param self LocalRoomHost
---@param room BattleRoom
function(self, room)
  self.room = room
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
  if self:canPickTeams() then
    return {"team"}
  end
  return {}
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
  room:startMatch()
end

-- Counts a match that has a result
---@param match ClientMatch
function LocalRoomHost:onMatchEnded(match)
  if match.engine.aborted then
    return
  end
  for _, winner in ipairs(match:getWinningTeam() or {}) do
    winner:incrementWinCount()
  end
  self.room:countPlayedMatch()
end

return LocalRoomHost
