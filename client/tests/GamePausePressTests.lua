local GameBaseScene = require("client.src.scenes.GameBaseScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local logger = require("common.lib.logger")

-- Returns a running game scene with its pause menu, after a local player made the press
---@param press UIKeyPress
---@param supportsPause boolean?
---@return GameBaseScene
local function runningGamePressing(press, supportsPause)
  local game = GameBaseScene({match = {
    isPaused = false,
    ended = false,
    supportsPause = supportsPause ~= false,
    hasLocalPlayer = function() return true end,
    togglePause = function(match)
      match.isPaused = not match.isPaused
    end,
  }})
  game:createPauseMenu()
  game:handlePress(TestInput.sourcePressing(press), 0)
  return game
end

local function testStartPausesTheMatch()
  local game = runningGamePressing(UIKeyPress.PAUSE)
  assert(game.match.isPaused and game.pauseMenu.isVisible, "Start pauses and shows the pause menu")
  logger.trace("passed test testStartPausesTheMatch")
end

local function testBackDoesNotPauseTheMatch()
  local game = runningGamePressing(UIKeyPress.BACK)
  assert(not game.match.isPaused, "back is Swap2, which players swap with, so it does not pause")
  logger.trace("passed test testBackDoesNotPauseTheMatch")
end

local function testAMatchThatCannotPauseIgnoresStart()
  local game = runningGamePressing(UIKeyPress.PAUSE, false)
  assert(not game.match.isPaused, "an online match does not pause")
  logger.trace("passed test testAMatchThatCannotPauseIgnoresStart")
end

testStartPausesTheMatch()
testBackDoesNotPauseTheMatch()
testAMatchThatCannotPauseIgnoresStart()
