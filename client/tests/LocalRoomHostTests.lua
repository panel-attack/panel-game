---@diagnostic disable: inject-field
local GameModes = require("common.data.GameModes")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local assertEqual = require("common.tests.TestUtils").assertEqual
local BattleRoom = require("client.src.BattleRoom")
local MatchResults = require("client.src.MatchResults")
local Player = require("client.src.Player")

-- Returns a local room of ready players that only notes the matches its host starts
---@param playerCount integer
---@return BattleRoom
---@return table<Player, StackSettingOverrides>[] startedWith the changed settings of each match that started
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
  local startedWith = {}
  room.startMatch = function(_, _, options)
    table.insert(startedWith, options.stackSettingOverrides)
  end
  return room, startedWith
end

-- Ends a match in which player 1 survived six times as long and sent ten times as much as the others
---@param room BattleRoom
local function endUnevenMatch(room)
  local performances = {}
  for i in ipairs(room.players) do
    performances[i] = {framesSurvived = 1000, shareOfHealthLeft = 0, garbageLinesSent = 5}
  end
  performances[1] = {framesSurvived = 6000, shareOfHealthLeft = 0, garbageLinesSent = 300}
  local getPerformances = MatchResults.getPerformances
  MatchResults.getPerformances = function() return performances end
  ---@diagnostic disable-next-line: missing-fields, param-type-mismatch
  room.host:onMatchEnded({engine = {aborted = false}, getWinningTeam = function() return {room.players[1]} end})
  MatchResults.getPerformances = getPerformances
end

local function testPlayersPickTeams()
  local room, startedWith = createRoom(4)
  for i, team in ipairs({1, 2, 1, 2}) do
    room.players[i]:setTeam(team)
  end
  room.host:update()
  assertEqual(#startedWith, 1, "Matches started")
  assert(tableUtils.deep_content_equal(room.mode.matchRules.teams, {{1, 3}, {2, 4}}), "the match has other teams than picked")
  room:shutdown()
  logger.trace("passed test testPlayersPickTeams")
end

local function testNoMatchStartsWithEveryoneOnOneTeam()
  local room, startedWith = createRoom(3)
  for _, player in ipairs(room.players) do
    player:setTeam(2)
  end
  room.host:update()
  assertEqual(#startedWith, 0, "Matches started with everyone on a team")
  room.players[3]:setTeam(3)
  room.host:update()
  assertEqual(#startedWith, 1, "Matches started with two teams")
  room:shutdown()
  logger.trace("passed test testNoMatchStartsWithEveryoneOnOneTeam")
end

local function testTheBoostsAreOffAtFirst()
  local room, startedWith = createRoom(2)
  endUnevenMatch(room)
  room.host:update()
  assertEqual(next(startedWith[1]), nil, "Players with changed settings")
  assertEqual(room.players[1]:getWinCountForDisplay(), 1, "Wins of the winner")
  room:shutdown()
  logger.trace("passed test testTheBoostsAreOffAtFirst")
end

-- Player 2 goes out early and wants more health, and player 1, who has the switch on too, never gets less than usual
local function testAutoHealthAddsHealthToWhoeverGoesOutEarly()
  local room, startedWith = createRoom(2)
  local first, second = room.players[1], room.players[2]
  first:setHasHealthBoost(true)
  second:setHasHealthBoost(true)
  room.host:update()
  endUnevenMatch(room)
  room.host:update()
  local usualHealth = room:getStackSettings(second).levelData.maxHealth
  local extraHealth = assert(second.boost).extraHealth
  assert(extraHealth > 0 and extraHealth <= 40, "player 2 gets " .. extraHealth .. " health after one match")
  local overrides = startedWith[2][second]
  assertEqual(assert(overrides.levelData).maxHealth, usualHealth + extraHealth, "Health of player 2")
  assertEqual(assert(overrides.unadjustedLevelData).maxHealth, usualHealth, "Usual health of player 2")
  assertEqual(assert(first.boost).extraHealth, 0, "Health added for player 1")
  assertEqual(assert(second.boost).attackMultiplier, 1, "Attacks of player 2, who wants them unchanged")

  second:setHasHealthBoost(false)
  room.host:update()
  assertEqual(startedWith[3][second], nil, "Changed settings of player 2 with the switch off")
  room:shutdown()
  logger.trace("passed test testAutoHealthAddsHealthToWhoeverGoesOutEarly")
end

local function testAutoAttacksMultiplyTheAttacksOfWhoeverSendsLittle()
  local room, startedWith = createRoom(2)
  local second = room.players[2]
  second:setHasAttackBoost(true)
  room.host:update()
  endUnevenMatch(room)
  room.host:update()
  local boost = assert(second.boost)
  assert(boost.attackMultiplier > 1, "the attacks of player 2 stayed the same")
  assertEqual(boost.extraHealth, 0, "Health added for player 2, who wants none")
  assertEqual(startedWith[2][room.players[1]], nil, "Changed settings of player 1")
  room:shutdown()
  logger.trace("passed test testAutoAttacksMultiplyTheAttacksOfWhoeverSendsLittle")
end

testPlayersPickTeams()
testNoMatchStartsWithEveryoneOnOneTeam()
testTheBoostsAreOffAtFirst()
testAutoHealthAddsHealthToWhoeverGoesOutEarly()
testAutoAttacksMultiplyTheAttacksOfWhoeverSendsLittle()
