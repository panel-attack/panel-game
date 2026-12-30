local GameBaseScene = require("client.src.scenes.GameBaseScene")
local LobbyScene = require("client.src.scenes.LobbyScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local logger = require("common.lib.logger")

-- Returns the scene to which a watched match, ended or not, went after Back, and whether the match was aborted
---@param ended boolean
---@param secondsSincePlaying number? how long ago the local player went out, nil if they never played
---@return table? poppedTo the scene class popped to
---@return boolean aborted
local function backFromAWatchedMatch(ended, secondsSincePlaying)
  local aborted = false
  local game = GameBaseScene({match = {
    ended = ended,
    abort = function() aborted = true end,
    isOnlyWatched = function() return true end,
  }})
  if secondsSincePlaying then
    game.lastPlayTime = love.timer.getTime() - secondsSincePlaying
  end
  local navigationStack, isConnected = GAME.navigationStack, GAME.netClient.isConnected
  local poppedTo
  GAME.navigationStack = {popToLowest = function(_, sceneClass) poppedTo = sceneClass end}
  GAME.netClient.isConnected = function() return false end
  local ok, err = pcall(game.handlePress, game, TestInput.sourcePressing(UIKeyPress.BACK), 0)
  GAME.navigationStack, GAME.netClient.isConnected = navigationStack, isConnected
  assert(ok, err)
  return poppedTo, aborted
end

local function testBackLeavesAWatchedMatchForTheLobby()
  local poppedTo, aborted = backFromAWatchedMatch(false)
  assert(poppedTo == LobbyScene and aborted, "Back aborts a watched match and returns to the lobby")
  logger.trace("passed test testBackLeavesAWatchedMatchForTheLobby")
end

local function testBackLeavesAnEndedWatchedMatchToItsGameOver()
  local poppedTo, aborted = backFromAWatchedMatch(true)
  assert(poppedTo == nil and not aborted, "an ended match is left through its game over")
  logger.trace("passed test testBackLeavesAnEndedWatchedMatchToItsGameOver")
end

-- A press meant for the stack that just went out must not leave the match
local function testBackLeavesOnlySomeTimeAfterGoingOut()
  local poppedTo, aborted = backFromAWatchedMatch(false, 0.5)
  assert(poppedTo == nil and not aborted, "back left the match right after the player went out")
  poppedTo = backFromAWatchedMatch(false, 5)
  assert(poppedTo == LobbyScene, "back doesn't leave the match long after the player went out")
  logger.trace("passed test testBackLeavesOnlySomeTimeAfterGoingOut")
end

testBackLeavesAWatchedMatchForTheLobby()
testBackLeavesOnlySomeTimeAfterGoingOut()
testBackLeavesAnEndedWatchedMatchToItsGameOver()
