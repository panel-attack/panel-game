local GameBaseScene = require("client.src.scenes.GameBaseScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local ui = require("client.src.ui")
local logger = require("common.lib.logger")
local ClientMatch = require("client.src.ClientMatch")
local Signal = require("common.lib.signal")
local tableUtils = require("common.lib.tableUtils")
local TestScreen = require("client.tests.TestScreen")
local TestUtils = require("common.tests.TestUtils")
local Player = require("client.src.Player")
local input = require("client.src.inputManager")

-- Returns a running game scene with its pause menu, after a local player made the press
---@param press UIKeyPress
---@param supportsPause boolean?
---@param leaveWarning string?
---@return GameBaseScene
local function runningGamePressing(press, supportsPause, leaveWarning)
  local match = {
    isPaused = false,
    ended = false,
    players = {},
    supportsPause = supportsPause ~= false,
    hasLocalPlayer = function() return true end,
    togglePause = ClientMatch.togglePause,
  }
  Signal.turnIntoEmitter(match)
  match:createSignal("pauseChanged")
  local game = GameBaseScene({match = match, leaveWarning = leaveWarning})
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

local function testStartResumesFromAnyRow()
  local game = runningGamePressing(UIKeyPress.PAUSE)
  game.pauseMenu:setSelectedIndex(#game.pauseMenu.menuItems)
  game:handlePress(TestInput.sourcePressing(UIKeyPress.PAUSE), 0)
  assert(not game.match.isPaused and not game.pauseScreen.isVisible, "Start resumes with the last row selected")
  logger.trace("passed test testStartResumesFromAnyRow")
end

local function testPausingAgainAfterTheLeaveWarningShowsThePauseMenu()
  local game = runningGamePressing(UIKeyPress.PAUSE, true, "challenge_leave_warning")
  game:showLeaveWarning()
  game:handlePress(TestInput.sourcePressing(UIKeyPress.PAUSE), 0)
  game:handlePress(TestInput.sourcePressing(UIKeyPress.PAUSE), 0)
  assert(game.match.isPaused and game.pauseScreen.title.text == "pause", "the heading is the pause menu's again")
  assert(#game.pauseMenu.menuItems == 3 and game.pauseMenu.selectedIndex == 1, "the pause menu is back on Resume")
  logger.trace("passed test testPausingAgainAfterTheLeaveWarningShowsThePauseMenu")
end

local function testTheHintsNameWhatTheMatchOffers()
  local game = runningGamePressing(UIKeyPress.BACK)
  local hintsTold = 0
  game:connectSignal("hintsChanged", game, function() hintsTold = hintsTold + 1 end)
  local function assertHints(expected, when)
    TestUtils.assertEqual(table.concat(game:getHintActions(), " "), expected, "The hints " .. when)
  end
  assertHints("pause", "while playing")
  game:handlePress(TestInput.sourcePressing(UIKeyPress.PAUSE), 0)
  assertHints("resume open", "while paused")
  assert(hintsTold == 1, "pausing tells that the hints changed")
  game:handlePress(TestInput.sourcePressing(UIKeyPress.PAUSE), 0)
  game.match.supportsPause = false
  assertHints("", "in a match that can't pause")
  game.match.hasLocalPlayer = function() return false end
  assertHints("", "while watching without a press")
  game.leaveHintSecondsLeft = 1
  assertHints("leaveMatch", "while watching just after a press")
  game.match.ended = true
  assertHints("", "once the match ended")
  logger.trace("passed test testTheHintsNameWhatTheMatchOffers")
end

local function testAWatchedMatchShowsHowToLeaveForAFewSecondsAfterAPress()
  local game = runningGamePressing(UIKeyPress.BACK)
  game.match.hasLocalPlayer = function() return false end
  game:updateLeaveHint(1 / 60)
  assert(#game:getHintActions() == 0, "nothing is shown before a press")
  input.mouse.isDown[1] = 1
  game:updateLeaveHint(1 / 60)
  input.mouse.isDown[1] = nil
  game:updateLeaveHint(1)
  TestUtils.assertEqual(table.concat(game:getHintActions(), " "), "leaveMatch", "The hints a second after a press")
  game:updateLeaveHint(10)
  assert(#game:getHintActions() == 0, "the hint goes away again")
  logger.trace("passed test testAWatchedMatchShowsHowToLeaveForAFewSecondsAfterAPress")
end

local function testATouchPlayerPausesWithAButton()
  local game = runningGamePressing(UIKeyPress.BACK)
  assert(not game:getHintTapHandler(), "a player with keys gets no button")
  local player = Player.createLocalPlayerFromConfig()
  player.settings.inputMethod = "touch"
  game.match.players = {player}
  assert(game:getHintTapHandler(), "a touch player gets buttons")("pause")
  assert(game.match.isPaused, "the Pause button pauses")
  assert(#game:getHintActions() == 0, "the pause menu is tapped itself")
  logger.trace("passed test testATouchPlayerPausesWithAButton")
end

-- The heading and every row of the menu are on the canvas, one under the other, however a phone is turned
local function testThePauseScreenFitsEveryCanvas()
  for _, size in ipairs({{1280, 720}, {868, 362}, {410, 844}}) do
    local game = runningGamePressing(UIKeyPress.PAUSE)
    local width, height = size[1], size[2]
    TestScreen.put(game.pauseScreen:detach(), width, height):layOut()
    local bottomAbove = 0
    local shown = {game.pauseScreen.title}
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
testStartResumesFromAnyRow()
testPausingAgainAfterTheLeaveWarningShowsThePauseMenu()
testTheHintsNameWhatTheMatchOffers()
testAWatchedMatchShowsHowToLeaveForAFewSecondsAfterAPress()
testATouchPlayerPausesWithAButton()
testThePauseScreenFitsEveryCanvas()
testBackDoesNotPauseTheMatch()
testAMatchThatCannotPauseIgnoresStart()
