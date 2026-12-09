local GameBaseScene = require("client.src.scenes.GameBaseScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local logger = require("common.lib.logger")

-- Returns the scene to which a watched match, ended or not, went after Back, and whether the match was aborted
---@param ended boolean
---@return string? poppedTo
---@return boolean aborted
local function backFromAWatchedMatch(ended)
  local aborted = false
  local game = GameBaseScene({match = {
    ended = ended,
    abort = function() aborted = true end,
    hasLocalPlayer = function() return false end,
  }})
  local navigationStack, isConnected = GAME.navigationStack, GAME.netClient.isConnected
  local poppedTo
  GAME.navigationStack = {popToName = function(_, name) poppedTo = name end}
  GAME.netClient.isConnected = function() return false end
  local ok, err = pcall(game.handlePress, game, TestInput.sourcePressing(UIKeyPress.BACK), 0)
  GAME.navigationStack, GAME.netClient.isConnected = navigationStack, isConnected
  assert(ok, err)
  return poppedTo, aborted
end

local function testBackLeavesAWatchedMatchForTheLobby()
  local poppedTo, aborted = backFromAWatchedMatch(false)
  assert(poppedTo == "LobbyScene" and aborted, "Back aborts a watched match and returns to the lobby")
  logger.trace("passed test testBackLeavesAWatchedMatchForTheLobby")
end

local function testBackLeavesAnEndedWatchedMatchToItsGameOver()
  local poppedTo, aborted = backFromAWatchedMatch(true)
  assert(poppedTo == nil and not aborted, "an ended match is left through its game over")
  logger.trace("passed test testBackLeavesAnEndedWatchedMatchToItsGameOver")
end

testBackLeavesAWatchedMatchForTheLobby()
testBackLeavesAnEndedWatchedMatchToItsGameOver()
