local GameModes = require("common.data.GameModes")
local MatchRules = require("common.data.MatchRules")
local ReplayV3 = require("common.data.ReplayV3")
local json = require("common.lib.dkjson")
local logger = require("common.lib.logger")

-- A server running another version names the game scene as its own code calls it, so the client plays a server's room
-- in its own scene for the mode while it takes the server's settings for the room
local function testAServerRoomPlaysInTheClientsOwnScene()
  local preset = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)
  local serverData = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)
  serverData.gameScene = "SceneOfAnotherVersion"
  serverData.richPresenceLabel = "a label of another version"

  local gameMode = GameModes.createFromServerData(serverData)

  assert(gameMode.gameScene == preset.gameScene,
         "the room plays in " .. tostring(gameMode.gameScene) .. ", not the client's " .. preset.gameScene)
  assert(gameMode.richPresenceLabel == serverData.richPresenceLabel, "the room keeps the rest of the server's data")
  logger.trace("passed test testAServerRoomPlaysInTheClientsOwnScene")
end

-- A client loads the scene a room names, and a client of another version names its scenes differently,
-- so the game scene stays off the network
local function testTheNetworkDataLeavesOutTheGameScene()
  local preset = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)

  local gameModeData = GameModes.getJSONData(preset)

  assert(gameModeData.gameScene == nil, "the data sent names the game scene " .. tostring(gameModeData.gameScene))
  assert(gameModeData.name == preset.name, "the data sent keeps the game mode's name")
  for key, value in pairs(gameModeData) do
    assert(type(value) ~= "function", "the data sent holds the function " .. key)
  end
  logger.trace("passed test testTheNetworkDataLeavesOutTheGameScene")
end

-- Sent as json like a room's mode, it still puts every player on a team of their own
local function testAFreeForAllGivesEveryPlayerTheirOwnTeam()
  local sent = json.decode(json.encode(GameModes.getJSONData(GameModes.createFreeForAll(20))))
  local gameMode = GameModes.createFromServerData(sent)
  assert(gameMode.playerCount == 20 and #gameMode.matchRules.teams == 20)
  for i, team in ipairs(gameMode.matchRules.teams) do
    assert(#team == 1 and team[1] == i)
  end
  assert(gameMode.matchRules.matchEndConditions[MatchRules.MatchEndConditions.TEAMS_ACTIVE] == 1)
  logger.trace("passed test testAFreeForAllGivesEveryPlayerTheirOwnTeam")
end

-- A name for each of up to 99 players would make a path no system accepts
local function testTheReplayOfAFreeForAllIsNamedByItsPlayerCount()
  local replay = ReplayV3("050", GameModes.createFreeForAll(99).matchRules, {sourceType = ReplayV3.panelSourceTypes.seedV2})
  replay.metadata.gameModeName = "freeForAll"
  local replayStack = {stackType = ReplayV3.stackTypes.Stack}
  for i = 1, 99 do
    replay.stacks[i] = replayStack
    replay.metadata.stacks[i] = {stackIndex = i, name = "player with a long name " .. i, level = 10}
  end
  assert(replay:generateFileName():match("%-99%-players%-freeForAll$"), replay:generateFileName())
  assert(replay:generatePath("/"):match("/Free For All$"), replay:generatePath("/"))
  logger.trace("passed test testTheReplayOfAFreeForAllIsNamedByItsPlayerCount")
end

local function testTheReplayOfAMatchOfTeamsGoesInTheTeamsFolder()
  for _, mode in ipairs({GameModes.IDs.TWO_PLAYER_VS, GameModes.IDs.FREE_FOR_ALL}) do
    local gameMode = GameModes.getPreset(mode)
    local rules = deepcpy(gameMode.matchRules)
    rules.teams = {{1, 2}, {3}}
    local replay = ReplayV3("050", rules, {sourceType = ReplayV3.panelSourceTypes.seedV2})
    replay.metadata.gameModeName = gameMode.name
    for i, name in ipairs({"Amy", "Bob", "Cat"}) do
      replay.metadata.stacks[i] = {stackIndex = i, name = name}
    end
    assert(replay:generatePath("/"):match("/Teams$"), replay:generatePath("/"))
  end
  logger.trace("passed test testTheReplayOfAMatchOfTeamsGoesInTheTeamsFolder")
end

testAFreeForAllGivesEveryPlayerTheirOwnTeam()
testTheReplayOfAMatchOfTeamsGoesInTheTeamsFolder()
testTheReplayOfAFreeForAllIsNamedByItsPlayerCount()
testAServerRoomPlaysInTheClientsOwnScene()
testTheNetworkDataLeavesOutTheGameScene()
