---@diagnostic disable: inject-field
local GameModes = require("common.data.GameModes")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local assertEqual = require("common.tests.TestUtils").assertEqual
local BattleRoom = require("client.src.BattleRoom")
local Player = require("client.src.Player")

-- Returns a local room of ready players that only notes the matches its host starts
---@param playerCount integer
---@return BattleRoom
---@return fun(): integer countStartedMatches
local function createRoom(playerCount)
  local mode = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)
  if playerCount > 2 then
    mode = GameModes.createFreeForAll(playerCount)
  end
  local room = BattleRoom(mode)
  for i = 1, playerCount do
    local player = Player("Player" .. i, i, true)
    player:setTeam(i)
    player:setInputMethod("touch")
    player.settings.wantsReady = true
    room:addPlayer(player)
  end
  room.allAssetsLoaded = true
  local startedCount = 0
  room.startMatch = function()
    startedCount = startedCount + 1
  end
  return room, function() return startedCount end
end

local function testPlayersPickTeams()
  local room, countStartedMatches = createRoom(4)
  for i, team in ipairs({1, 2, 1, 2}) do
    room.players[i]:setTeam(team)
  end
  room.host:update()
  assertEqual(countStartedMatches(), 1, "Matches started")
  assert(tableUtils.deep_content_equal(room.mode.matchRules.teams, {{1, 3}, {2, 4}}), "the match has other teams than picked")
  room:shutdown()
  logger.trace("passed test testPlayersPickTeams")
end

local function testNoMatchStartsWithEveryoneOnOneTeam()
  local room, countStartedMatches = createRoom(3)
  for _, player in ipairs(room.players) do
    player:setTeam(2)
  end
  room.host:update()
  assertEqual(countStartedMatches(), 0, "Matches started with everyone on a team")
  room.players[3]:setTeam(3)
  room.host:update()
  assertEqual(countStartedMatches(), 1, "Matches started with two teams")
  room:shutdown()
  logger.trace("passed test testNoMatchStartsWithEveryoneOnOneTeam")
end

local function testAWonMatchCounts()
  local room = createRoom(2)
  ---@diagnostic disable-next-line: missing-fields, param-type-mismatch
  room.host:onMatchEnded({engine = {aborted = false}, getWinningTeam = function() return {room.players[1]} end})
  assertEqual(room.players[1]:getWinCountForDisplay(), 1, "Wins of the winner")
  assertEqual(room.players[2]:getWinCountForDisplay(), 0, "Wins of the other player")
  room:shutdown()
  logger.trace("passed test testAWonMatchCounts")
end

testPlayersPickTeams()
testNoMatchStartsWithEveryoneOnOneTeam()
testAWonMatchCounts()
