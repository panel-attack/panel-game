local GameBaseScene = require("client.src.scenes.GameBaseScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local ui = require("client.src.ui")
local logger = require("common.lib.logger")
local ClientMatch = require("client.src.ClientMatch")
local Signal = require("common.lib.signal")
local tableUtils = require("common.lib.tableUtils")
local TestScreen = require("client.tests.TestScreen")

-- Returns a running game scene with its pause menu, after a local player made the press
---@param press UIKeyPress
---@param supportsPause boolean?
---@return GameBaseScene
local function runningGamePressing(press, supportsPause)
  local match = {
    isPaused = false,
    ended = false,
    supportsPause = supportsPause ~= false,
    hasLocalPlayer = function() return true end,
    togglePause = ClientMatch.togglePause,
  }
  Signal.turnIntoEmitter(match)
  match:createSignal("pauseChanged")
  local game = GameBaseScene({match = match})
  game.customPauseMenuItems = function()
    return {ui.ButtonMenuItem({title = "pause_skip_puzzle", leastWidth = 0}, function() end)}
  end
  game:createPauseScreen()
  game:handlePress(TestInput.sourcePressing(press), 0)
  return game
end

local function testStartPausesTheMatch()
  local game = runningGamePressing(UIKeyPress.PAUSE)
  assert(game.match.isPaused and game.pauseScreen.isVisible, "Start pauses and shows the pause screen")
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

local function testResumingHidesThePauseScreen()
  local game = runningGamePressing(UIKeyPress.PAUSE)
  game.pauseMenu.menuItems[1]:activate(TestInput.sourcePressing(UIKeyPress.SELECT))
  assert(not game.match.isPaused and not game.pauseScreen.isVisible, "Resume resumes and hides the pause screen")
  logger.trace("passed test testResumingHidesThePauseScreen")
end

-- The heading, the line under it and every row of the menu are on the canvas, one under the other, however a phone is turned
local function testThePauseScreenFitsEveryCanvas()
  for _, size in ipairs({{1280, 720}, {868, 362}, {410, 844}}) do
    local game = runningGamePressing(UIKeyPress.PAUSE)
    local width, height = size[1], size[2]
    TestScreen.put(game.pauseScreen:detach(), width, height):layOut()
    local bottomAbove = 0
    local shown = {game.pauseScreen.title, game.pauseScreen.subtitle}
    tableUtils.appendToList(shown, game.pauseMenu.menuItems)
    for i, element in ipairs(shown) do
      local x, y = element:getScreenPos()
      local rect = element.layoutRect
      local where = " on a canvas of " .. width .. "x" .. height
      assert(x >= 0 and x + rect.width <= width, "part " .. i .. " is " .. rect.width .. " wide at " .. x .. where)
      assert(y >= bottomAbove, "part " .. i .. " starts at " .. y .. ", above the end of the one before at " .. bottomAbove .. where)
      bottomAbove = y + rect.height
    end
    assert(bottomAbove <= height, "the last row ends at " .. bottomAbove .. " on a canvas " .. height .. " high")
  end
  logger.trace("passed test testThePauseScreenFitsEveryCanvas")
end

testStartPausesTheMatch()
testResumingHidesThePauseScreen()
testThePauseScreenFitsEveryCanvas()
testBackDoesNotPauseTheMatch()
testAMatchThatCannotPauseIgnoresStart()
