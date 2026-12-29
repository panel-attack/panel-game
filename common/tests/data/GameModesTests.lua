local GameModes = require("common.data.GameModes")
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

testAServerRoomPlaysInTheClientsOwnScene()
testTheNetworkDataLeavesOutTheGameScene()
