local ChallengeModeRecapScene = require("client.src.scenes.ChallengeModeRecapScene")
local ChallengeModeTimeSplitsUIElement = require("client.src.graphics.ChallengeModeTimeSplitsUIElement")
local TestUtils = require("common.tests.TestUtils")
local InputSource = require("client.src.input.InputSource")
local inputManager = require("client.src.inputManager")
local logger = require("common.lib.logger")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestScreen = require("client.tests.TestScreen")
local ui = require("client.src.ui")

local assertEqual = TestUtils.assertEqual

local openedFromScene = {}

local STAGES_BEATEN = 3

-- Returns a recap shown for the seconds, of a challenge with only the difficulty, stage times, continues and scene it was opened
-- from that the recap reads
---@param seconds number
---@return ChallengeModeRecapScene
local function recapShownFor(seconds)
  local run = {stageIndex = STAGES_BEATEN, getContinues = function()
    return 0
  end, getStageTime = function(_, stage)
    return stage * 600
  end}
  local challengeMode = {difficultyName = "Easy", openedFromScene = openedFromScene, run = run}
  local recap = ChallengeModeRecapScene({challengeMode = challengeMode})
  recap.recapStartTime = love.timer.getTime() - seconds
  return recap
end

-- Returns whether the recap left for the scene the challenge was opened from while the action ran
---@param action function
---@return boolean
local function leftWhile(action)
  local left = false
  SceneRecorder.run(function(recording)
    action()
    left = recording.poppedTo[1] == openedFromScene
  end)
  return left
end

-- Returns whether the recap, shown for the seconds, left for the scene the challenge was opened from on the select button
---@param seconds number
---@return boolean
local function leavesOnSelectAfter(seconds)
  local recap = recapShownFor(seconds)
  return leftWhile(function()
    inputManager.everyDevice.isDown.Swap1 = 1
    local ok, err = pcall(recap.uiRoot.dispatchPresses, recap.uiRoot, InputSource.anyPlayer, 0)
    inputManager.everyDevice.isDown.Swap1 = nil
    assert(ok, err)
  end)
end

local function testSelectLeavesOnceShownForTwoSeconds()
  assert(leavesOnSelectAfter(2.1), "select leaves after two seconds")
  logger.trace("passed test testSelectLeavesOnceShownForTwoSeconds")
end

local function testSelectStaysInTheFirstTwoSeconds()
  assert(not leavesOnSelectAfter(1), "the recap stays for two seconds")
  logger.trace("passed test testSelectStaysInTheFirstTwoSeconds")
end

local function testAKeyOtherThanSelectStays()
  local recap = recapShownFor(2.1)
  assert(not leftWhile(function()
    inputManager.mappedKeys.isDown.q = 1
    local ok, err = pcall(recap.uiRoot.dispatchPresses, recap.uiRoot, InputSource.anyPlayer, 0)
    inputManager.mappedKeys.isDown.q = nil
    inputManager.ignoredKeys.q = nil
    assert(ok, err)
  end), "a key that isn't select doesn't leave")
  logger.trace("passed test testAKeyOtherThanSelectStays")
end

local function testTheHintBarNamesSelectAsNext()
  assertEqual(table.concat(recapShownFor(0):getHintActions(), ","), "next", "The actions the recap offers")
  logger.trace("passed test testTheHintBarNamesSelectAsNext")
end

local function testAClickLeavesOnceShownForTwoSeconds()
  local recap = recapShownFor(2.1)
  assert(leftWhile(function()
    inputManager.mouse.isDown[1] = 1
    local ok, err = pcall(recap.updateSelf, recap, 0)
    inputManager.mouse.isDown[1] = nil
    assert(ok, err)
  end), "a click leaves after two seconds")
  logger.trace("passed test testAClickLeavesOnceShownForTwoSeconds")
end

local function testTheMenuBackgroundIsUnderTheRecap()
  assert(recapShownFor(0).showsMenuBackground, "the recap shows the menu background")
  logger.trace("passed test testTheMenuBackgroundIsUnderTheRecap")
end

-- Whether the element is the ancestor's descendant
---@param element UiElement
---@param ancestor UiElement
---@return boolean
local function isInside(element, ancestor)
  local parent = element.parent
  while parent do
    if parent == ancestor then
      return true
    end
    parent = parent.parent
  end
  return false
end

-- The recap's texts and stage times are on a dark panel within a unit of the screen's middle, so they read over the menu
-- background, with room for a line of times for each stage beaten and the total
local function testTheRecapIsOnADarkPanelInTheMiddle()
  local recap = TestScreen.layOutScene(recapShownFor(0))
  local panel = recap.recapPanel
  assert(panel and panel.TYPE == ui.BackingPanel.TYPE, "the recap is on a backing panel")
  assert(isInside(panel, recap.uiRoot), "the panel is in the recap's ui")
  assert(isInside(recap.timeSplitElement, panel), "the stage times are on the panel")
  assert(isInside(recap.continuesLabel, panel), "the continues are on the panel")
  local screenWidth, screenHeight = GAME:getCanvasSize()
  local rect = panel.layoutRect
  local x, y = panel:getPositionRelativeToElement(recap.uiRoot)
  local offCenterX, offCenterY = x + rect.width / 2 - screenWidth / 2, y + rect.height / 2 - screenHeight / 2
  assert(math.abs(offCenterX) <= 1 and math.abs(offCenterY) <= 1,
         "the panel is " .. offCenterX .. ", " .. offCenterY .. " off the screen's middle")
  assertEqual(recap.timeSplitElement.layoutRect.height, (STAGES_BEATEN + 1) * ChallengeModeTimeSplitsUIElement.ROW_HEIGHT,
              "The stage times' height, a row for each stage beaten and the total")
  logger.trace("passed test testTheRecapIsOnADarkPanelInTheMiddle")
end

testSelectLeavesOnceShownForTwoSeconds()
testSelectStaysInTheFirstTwoSeconds()
testAKeyOtherThanSelectStays()
testTheHintBarNamesSelectAsNext()
testAClickLeavesOnceShownForTwoSeconds()
testTheMenuBackgroundIsUnderTheRecap()
testTheRecapIsOnADarkPanelInTheMiddle()
