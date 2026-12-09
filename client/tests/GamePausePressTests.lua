local GameBaseScene = require("client.src.scenes.GameBaseScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local ui = require("client.src.ui")
local logger = require("common.lib.logger")
local ClientMatch = require("client.src.ClientMatch")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local consts = require("common.engine.consts")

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

-- The pause menu starts under the pause screen's subtitle, however many rows it has, rather than over it
local function testThePauseMenuSitsBelowThePauseSubtitle()
  local game = GameBaseScene({match = {}, leaveWarning = "leave_warning"})
  game.customPauseMenuItems = function()
    return {ui.ButtonMenuItem({title = "pause_skip_puzzle", onClick = function() end})}
  end
  game:createPauseMenu()
  game.pauseMenu:setVisibility(true)
  local screen = UIElement({layoutRules = {sizing = Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)}})
  screen:addChild(game.pauseMenu:detach())
  screen:layOut()

  local subtitleBottom = ClientMatch.PAUSE_SUBTITLE_Y + GraphicsUtil.getGlobalFont():getHeight()
  local _, menuTop = game.pauseMenu:getScreenPos()
  assert(menuTop >= subtitleBottom, "the menu's top " .. menuTop .. " is below the subtitle's bottom " .. subtitleBottom)
  logger.trace("passed test testThePauseMenuSitsBelowThePauseSubtitle")
end

testStartPausesTheMatch()
testThePauseMenuSitsBelowThePauseSubtitle()
testBackDoesNotPauseTheMatch()
testAMatchThatCannotPauseIgnoresStart()
