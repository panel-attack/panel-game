local class = require("common.lib.class")
local MatchRules = require("common.data.MatchRules")
local TIME_ATTACK_TIME = 120

local GameModes = {}

---@class GameMode
---@field stackInteraction StackInteractions
---@field matchRules MatchRules
---@field playerCount integer
---@field name string
--- the following properties should be strictly client side rather than universal
--- but since they're just magic strings without dependencies it's not like they ruin anything for now
---@field gameScene string
---@field style Styles
---@field richPresenceLabel string?
---@field updateLocalPlayersDerivedSettings function
---@field gameModeId GameModeID
local GameMode = class(function(self, properties)
  for key, value in pairs(properties) do
    self[key] = value
  end
end)


-- longterm we want to abandon the concept of "style" on the engine and room setup level
-- the engine only cares about levelData, style is a menu-only concept
-- there is no technical reason why someone on level 10 shouldn't be able to play against someone on Hard
-- meaning the props which scene uses which style should live on the scenes, not here
---@enum Styles
local Styles = { CHOOSE = 0, CLASSIC = 1, MODERN = 2}
---@enum StackInteractions
local StackInteractions = { NONE = 0, VERSUS = 1, SELF = 2, ATTACK_ENGINE = 3 }

---@type GameMode
local OnePlayerVsSelf = GameMode({
  gameScene = "VsSelfGameScene",
  richPresenceLabel = "1p vs self",
  name = "vsSelf",

  -- already known match properties
  playerCount = 1,
  stackInteraction = StackInteractions.SELF,
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 0 },
    matchWinRuleset = { { [MatchRules.MatchWinCriterias.GAME_OVER_CLOCK] = MatchRules.orders.HIGHEST} },
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    stackWinConditions = {},
    stackSetupModifications = {},
    doCountdown = true,
  },

})

---@type GameMode
local OnePlayerTimeAttack = GameMode({
  gameScene = "TimeAttackGameScene",
  richPresenceLabel = "Time Attack",
  name = "timeattack",

  -- already known match properties
  playerCount = 1,
  stackInteraction = StackInteractions.NONE,
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 0, [MatchRules.MatchEndConditions.TIME_LIMIT] = TIME_ATTACK_TIME * 60 },
    matchWinRuleset = { { [MatchRules.MatchWinCriterias.SCORE] = MatchRules.orders.HIGHEST} },
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    stackWinConditions = {},
    stackSetupModifications = {},
    doCountdown = true,
  },

})

---@type GameMode
local OnePlayerEndless = GameMode({
  gameScene = "EndlessGameScene",
  richPresenceLabel = "Endless",
  name = "endless",

  -- already known match properties
  playerCount = 1,
  stackInteraction = StackInteractions.NONE,
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 0 },
    matchWinRuleset = { {[MatchRules.MatchWinCriterias.SCORE] = MatchRules.orders.HIGHEST}, { [MatchRules.MatchWinCriterias.GAME_OVER_CLOCK] = MatchRules.orders.HIGHEST} },
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    stackWinConditions = {},
    stackSetupModifications = {},
    doCountdown = true,
  },

})

---@type GameMode
local OnePlayerTraining = GameMode({
  gameScene = "GameBaseScene",
  richPresenceLabel = "Training",
  name = "training",

  -- already known match properties
  playerCount = 1,
  stackInteraction = StackInteractions.ATTACK_ENGINE,
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 1 },
    matchWinRuleset = { { [MatchRules.MatchWinCriterias.GAME_OVER_CLOCK] = MatchRules.orders.HIGHEST} },
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    stackWinConditions = {},
    stackSetupModifications = {},
    doCountdown = true,
  },

})

---@type GameMode
local OnePlayerPuzzle = GameMode({
  -- flags for battleRoom to evaluate and in some cases offer UI for
  richPresenceLabel = "Puzzle",
  gameScene = "PuzzleGameScene",
  name = "puzzle",

  -- already known match properties
  playerCount = 1,
  stackInteraction = StackInteractions.NONE,
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 0 },
    matchWinRuleset = { { [MatchRules.MatchWinCriterias.TIME] = MatchRules.orders.LOWEST} },
    -- these are extended based on the loaded puzzle
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    -- these are extended based on the loaded puzzle
    stackWinConditions = {},
    -- these are extended based on the loaded puzzle
    stackSetupModifications = {},
    doCountdown = false,
  },

})

---@type GameMode
local OnePlayerChallenge = GameMode({
  gameScene = "Game1pChallengeScene",
  richPresenceLabel = "Challenge Mode",
  name = "challenge",

  -- already known match properties
  playerCount = 1,
  stackInteraction = StackInteractions.VERSUS,
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 1 },
    matchWinRuleset = { { [MatchRules.MatchWinCriterias.GAME_OVER_CLOCK] = MatchRules.orders.HIGHEST} },
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    stackWinConditions = {},
    stackSetupModifications = {},
    doCountdown = true,
  },

})

---@type GameMode
local TwoPlayerVersus = GameMode({
  gameScene = "GameBaseScene",
  richPresenceLabel = "2p versus",
  name = "VS",

  -- already known match properties
  playerCount = 2,
  stackInteraction = StackInteractions.VERSUS,
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 1 },
    matchWinRuleset = { { [MatchRules.MatchWinCriterias.GAME_OVER_CLOCK] = MatchRules.orders.HIGHEST} },
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    stackWinConditions = {},
    stackSetupModifications = {},
    doCountdown = true
  },

})

---@type GameMode
local FreeForAll = GameMode({
  gameScene = "GameBaseScene",
  richPresenceLabel = "free for all",
  name = "freeForAll",

  playerCount = 2,
  stackInteraction = StackInteractions.VERSUS,
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.TEAMS_ACTIVE] = 1 },
    matchWinRuleset = { { [MatchRules.MatchWinCriterias.GAME_OVER_CLOCK] = MatchRules.orders.HIGHEST} },
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    stackWinConditions = {},
    stackSetupModifications = {},
    doCountdown = true
  },

})

---@type GameMode
local TwoPlayerTimeAttack = GameMode({
  gameScene = "TimeAttackGameScene",
  richPresenceLabel = "2p Time Attack",
  name = "2p_timeattack",

  playerCount = 2,
  stackInteraction = StackInteractions.NONE, -- Cambia VERSUS por NONE
  matchRules = {
    matchEndConditions = { [MatchRules.MatchEndConditions.STACKS_ACTIVE] = 1, [MatchRules.MatchEndConditions.TIME_LIMIT] = TIME_ATTACK_TIME * 60},
    matchWinRuleset = { { [MatchRules.MatchWinCriterias.GAME_OVER_CLOCK] = MatchRules.orders.HIGHEST }, { [MatchRules.MatchWinCriterias.SCORE] = MatchRules.orders.HIGHEST }},
    stackOverConditions = { [MatchRules.StackOverConditions.HEALTH] = 0 },
    stackWinConditions = {},
    stackSetupModifications = {},
    doCountdown = true,
  },

})

GameModes.Styles = Styles
GameModes.StackInteractions = StackInteractions

---@enum (key) GameModeID Used as identifier for the type of game that is being played
GameModes.IDs = {
  TWO_PLAYER_VS = "TWO_PLAYER_VS",
  ONE_PLAYER_TIME_ATTACK = "ONE_PLAYER_TIME_ATTACK",
  ONE_PLAYER_ENDLESS = "ONE_PLAYER_ENDLESS",
  ONE_PLAYER_TRAINING = "ONE_PLAYER_TRAINING",
  ONE_PLAYER_CHALLENGE = "ONE_PLAYER_CHALLENGE",
  ONE_PLAYER_VS_SELF = "ONE_PLAYER_VS_SELF",
  ONE_PLAYER_PUZZLE = "ONE_PLAYER_PUZZLE",
  TWO_PLAYER_TIME_ATTACK = "TWO_PLAYER_TIME_ATTACK",
  FREE_FOR_ALL = "FREE_FOR_ALL",
}

---@type table<GameModeID, GameMode>
local privateGameModes = {}
privateGameModes[GameModes.IDs.ONE_PLAYER_VS_SELF] = OnePlayerVsSelf
privateGameModes[GameModes.IDs.ONE_PLAYER_TIME_ATTACK] = OnePlayerTimeAttack
privateGameModes[GameModes.IDs.ONE_PLAYER_ENDLESS] = OnePlayerEndless
privateGameModes[GameModes.IDs.ONE_PLAYER_TRAINING] = OnePlayerTraining
privateGameModes[GameModes.IDs.ONE_PLAYER_PUZZLE] = OnePlayerPuzzle
privateGameModes[GameModes.IDs.ONE_PLAYER_CHALLENGE] = OnePlayerChallenge
privateGameModes[GameModes.IDs.TWO_PLAYER_VS] = TwoPlayerVersus
privateGameModes[GameModes.IDs.TWO_PLAYER_TIME_ATTACK] = TwoPlayerTimeAttack
privateGameModes[GameModes.IDs.FREE_FOR_ALL] = FreeForAll

-- Returns a copy of game mode data to send over the network, without its functions and without its game scene,
-- which names a module of the sender's version that a client of another version names differently
---@param gameModeData table a game mode or game mode data received over the network
---@return table
function GameModes.getJSONData(gameModeData)
  local jsonData = deepcpy(gameModeData)
  for key, value in pairs(jsonData) do
    if type(value) == "function" then
      jsonData[key] = nil
    end
  end
  jsonData.gameScene = nil
  return jsonData
end

---@param mode GameModeID
---@return GameMode
function GameModes.getPreset(mode)
  assert(privateGameModes[mode], "Trying to access non existing mode " .. mode)
  return deepcpy(privateGameModes[mode])
end

-- Returns the free for all preset for that many players, each on a team of their own.
---@param playerCount integer
---@return GameMode
function GameModes.createFreeForAll(playerCount)
  local mode = GameModes.getPreset(GameModes.IDs.FREE_FOR_ALL)
  mode.playerCount = playerCount
  local teams = {}
  for i = 1, playerCount do
    teams[i] = {i}
  end
  mode.matchRules.teams = teams
  return mode
end

-- Creates a GameMode from server message data by loading the preset and applying overrides.
-- The game scene stays the preset's, as it names a module of this client, which a server of another version names differently.
---@param gameModeData table The game mode data from the server message
---@return GameMode
function GameModes.createFromServerData(gameModeData)
  local preset = nil
  for _, gameMode in pairs(privateGameModes) do
    if gameMode.name == gameModeData.name then
      preset = gameMode
      break
    end
  end

  assert(preset, "Unknown game mode name: " .. tostring(gameModeData.name))

  local result = deepcpy(preset)

  for key, value in pairs(gameModeData) do
    if key ~= "gameScene" then
      result[key] = value
    end
  end

  return result
end

---@type table<GameModeID, string>
GameModes.gameModeIdToName = {
  TWO_PLAYER_VS = "VS",
  ONE_PLAYER_TIME_ATTACK = "timeattack",
  ONE_PLAYER_ENDLESS = "endless",
  ONE_PLAYER_TRAINING = "training",
  ONE_PLAYER_CHALLENGE = "challenge",
  ONE_PLAYER_VS_SELF = "vsSelf",
  ONE_PLAYER_PUZZLE = "puzzle",
  TWO_PLAYER_TIME_ATTACK = "2p_timeattack",
  FREE_FOR_ALL = "freeForAll",
}

---@type table<string, GameModeID>
GameModes.nameToGameModeId = {
  VS = "TWO_PLAYER_VS",
  timeattack = "ONE_PLAYER_TIME_ATTACK",
  endless = "ONE_PLAYER_ENDLESS",
  training = "ONE_PLAYER_TRAINING",
  challenge = "ONE_PLAYER_CHALLENGE",
  vsSelf = "ONE_PLAYER_VS_SELF",
  puzzle = "ONE_PLAYER_PUZZLE",
  ["2p_timeattack"] = "TWO_PLAYER_TIME_ATTACK",
  freeForAll = "FREE_FOR_ALL",
}

return GameModes
