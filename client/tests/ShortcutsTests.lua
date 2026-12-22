local handleShortcuts = require("client.src.Shortcuts")
local input = require("client.src.inputManager")
local NotificationCenter = require("client.src.ui.NotificationCenter")
local BugReport = require("client.src.BugReport")

-- Runs test with the given keys held, a fresh notification center and the given stand-ins for love and the game in place,
-- putting all of it back afterwards
---@param keys {allKeys: string[]?, pressed: string[]?} keys in allKeys.isDown and menu keys in isPressed
---@param standIns {target: table, key: string, value: any}[] fields replaced for the test
---@param test fun(center: NotificationCenter)
local function withShortcutState(keys, standIns, test)
  local allKeysDown, pressed = input.allKeys.isDown, input.isPressed
  local notificationCenter = GAME.notificationCenter
  input.allKeys.isDown, input.isPressed = {}, {}
  for _, key in ipairs(keys.allKeys or {}) do
    input.allKeys.isDown[key] = true
  end
  for _, key in ipairs(keys.pressed or {}) do
    input.isPressed[key] = 1
  end
  GAME.notificationCenter = NotificationCenter({})
  local originals = {}
  for i, standIn in ipairs(standIns) do
    originals[i] = standIn.target[standIn.key]
    standIn.target[standIn.key] = standIn.value
  end

  local ok, err = pcall(test, GAME.notificationCenter)

  for i = #standIns, 1, -1 do
    standIns[i].target[standIns[i].key] = originals[i]
  end
  GAME.notificationCenter = notificationCenter
  input.allKeys.isDown, input.isPressed = allKeysDown, pressed
  assert(ok, err)
end

local function testAScreenshotShowsANotification()
  local captured = {}
  local standIns = {
    {target = love.graphics, key = "captureScreenshot", value = function(path) captured[#captured + 1] = path end},
    {target = love.filesystem, key = "createDirectory", value = function() return true end},
  }
  withShortcutState({allKeys = {"f2"}}, standIns, function(center)
    handleShortcuts()

    assert(#captured == 1, "f2 should take one screenshot, but took " .. #captured)
    assert(#center.notifications == 1, "taking a screenshot should show one notification, but showed " .. #center.notifications)
    assert(center.notifications[1].label.text == "notification_screenshot_saved", "the notification should say the screenshot was saved")
  end)
end

testAScreenshotShowsANotification()

local function testAScreenshotLeavesTheNotificationsOutOfItself()
  local standIns = {
    {target = love.graphics, key = "captureScreenshot", value = function() end},
    {target = love.filesystem, key = "createDirectory", value = function() return true end},
  }
  withShortcutState({allKeys = {"f2"}}, standIns, function(center)
    handleShortcuts()

    assert(center.skippingNextDraw, "the frame the screenshot is taken at should be drawn without the notifications")
  end)
end

testAScreenshotLeavesTheNotificationsOutOfItself()

-- A scene with a one player match whose stack can describe itself as a puzzle
local function sceneWithAMatch()
  local engine = {toPuzzleInfo = function() return {Stack = "123456"} end}
  local match = {players = {{name = "Player", stack = {engine = engine}}}}
  match.stacks = {match.players[1].stack}
  return {match = match}
end

local function testCopyingStackInfoShowsANotification()
  local copied = {}
  local scene = sceneWithAMatch()
  local standIns = {
    {target = love.system, key = "setClipboardText", value = function(text) copied[#copied + 1] = text end},
    {target = GAME.navigationStack, key = "getActiveScene", value = function() return scene end},
  }
  withShortcutState({allKeys = {"c"}, pressed = {"Ctrl"}}, standIns, function(center)
    handleShortcuts()

    assert(#copied == 1, "ctrl+c in a match should copy the stack info once, but copied " .. #copied .. " times")
    assert(#center.notifications == 1, "copying the stack info should show one notification, but showed " .. #center.notifications)
    assert(center.notifications[1].label.text == "notification_stack_copied", "the notification should say the stack info was copied")
  end)
end

testCopyingStackInfoShowsANotification()

local function testCopyingOutsideAMatchShowsNoNotification()
  local standIns = {
    {target = love.system, key = "setClipboardText", value = function() end},
    {target = GAME.navigationStack, key = "getActiveScene", value = function() return {} end},
  }
  withShortcutState({allKeys = {"c"}, pressed = {"Ctrl"}}, standIns, function(center)
    handleShortcuts()

    assert(#center.notifications == 0, "ctrl+c outside a match copies nothing and should show no notification")
  end)
end

testCopyingOutsideAMatchShowsNoNotification()

-- A navigation stack whose active scene is the given one, recording the scenes pushed onto it
local function recordingNavigationStack(activeScene)
  local stack = {pushed = {}}
  function stack:getActiveScene()
    return activeScene
  end
  function stack:containsScene(sceneClass)
    return activeScene.name == sceneClass.name
  end
  function stack:push(scene)
    self.pushed[#self.pushed + 1] = scene
  end
  return stack
end

-- Runs the shortcuts once with the first input configuration holding Up and Start for the given seconds
local function holdUpAndStart(navigationStack, upSeconds, startSeconds)
  local configurations = {{isDown = {}, isPressed = {Up = upSeconds, Start = startSeconds}}, {isDown = {}, isPressed = {}}}
  withShortcutState({}, {
    {target = input, key = "inputConfigurations", value = configurations},
    {target = GAME, key = "navigationStack", value = navigationStack},
  }, function()
    handleShortcuts()
  end)
end

local function testHoldingUpAndStartOpensABugReportOnce()
  local gameScene = {name = "GameBaseScene"}
  local navigationStack = recordingNavigationStack(gameScene)

  holdUpAndStart(navigationStack, 2.9, 3.5)
  assert(#navigationStack.pushed == 0, "Holding for less than 3 seconds should not open a bug report")
  holdUpAndStart(navigationStack, 3.0, 3.6)
  assert(#navigationStack.pushed == 1, "Holding Up and Start for 3 seconds should open a bug report, opened " .. #navigationStack.pushed)
  local pushed = navigationStack.pushed[1]
  assert(pushed.name == "BugReportScene" and pushed.draft.reportedScene == gameScene, "The bug report should report the scene the player was in")
  holdUpAndStart(navigationStack, 3.1, 3.7)
  assert(#navigationStack.pushed == 1, "Holding on should not open another bug report")

  holdUpAndStart(navigationStack, nil, 3.8)
  holdUpAndStart(navigationStack, 3.0, 3.9)
  assert(#navigationStack.pushed == 2, "Letting go and holding again should open a bug report again")
  holdUpAndStart(navigationStack, nil, nil)
end

local function testHoldingUpAndStartInABugReportOpensNoOther()
  local navigationStack = recordingNavigationStack({name = "BugReportScene"})
  holdUpAndStart(navigationStack, 3.0, 3.0)
  holdUpAndStart(navigationStack, nil, nil)
  assert(#navigationStack.pushed == 0, "A bug report should not open over another")
end

-- A scene over a match stops it, and a match that can't pause would end for the player on the other side
local function testHoldingUpAndStartOpensNoBugReportOverAMatchThatCannotPause()
  local match = {supportsPause = false, ended = false, isPlayedHere = true}
  function match:hasLocalPlayer()
    return self.isPlayedHere
  end
  local navigationStack = recordingNavigationStack({name = "GameBaseScene", match = match})

  holdUpAndStart(navigationStack, 3.0, 3.0)
  assert(#navigationStack.pushed == 0, "A bug report should not open over a running match that can't pause")
  match.ended = true
  holdUpAndStart(navigationStack, 3.1, 3.1)
  assert(#navigationStack.pushed == 1, "A bug report should open once the match has ended")
  holdUpAndStart(navigationStack, nil, nil)

  match.ended, match.supportsPause = false, true
  holdUpAndStart(navigationStack, 3.0, 3.0)
  assert(#navigationStack.pushed == 2, "A bug report should open over a match that can pause")
  holdUpAndStart(navigationStack, nil, nil)

  match.supportsPause, match.isPlayedHere = false, false
  holdUpAndStart(navigationStack, 3.0, 3.0)
  assert(#navigationStack.pushed == 3, "A bug report should open over a match being watched")
  holdUpAndStart(navigationStack, nil, nil)
end

-- A stand-in for a copy of a frame, which records whether it was released
local function frameCopy()
  local copy = {released = false}
  function copy:release()
    self.released = true
  end
  return copy
end

-- Runs the shortcuts once with the first input configuration in the given state and the frames copied and read
-- recorded
---@param navigationStack table
---@param configuration {isDown: table, isPressed: table}
---@param frames {copies: table[], read: table[]}
local function runShortcutsRecordingFrames(navigationStack, configuration, frames)
  withShortcutState({}, {
    {target = input, key = "inputConfigurations", value = {configuration}},
    {target = GAME, key = "navigationStack", value = navigationStack},
    {target = BugReport, key = "copyFrame", value = function()
      frames.copies[#frames.copies + 1] = frameCopy()
      return frames.copies[#frames.copies]
    end},
    {target = BugReport, key = "readFrame", value = function(frame)
      frames.read[#frames.read + 1] = frame
    end},
  }, function()
    handleShortcuts()
  end)
end

-- Start pauses a match, and the pause hides the boards, so the screenshot is of the frame from before Start went down
local function testABugReportOpenedByHoldShowsTheFrameFromBeforeStartWentDown()
  local navigationStack = recordingNavigationStack({name = "GameBaseScene"})
  local frames = {copies = {}, read = {}}

  runShortcutsRecordingFrames(navigationStack, {isDown = {Start = true}, isPressed = {Up = 1}}, frames)
  assert(#frames.copies == 1, "Start going down should copy the frame, copied " .. #frames.copies)
  runShortcutsRecordingFrames(navigationStack, {isDown = {}, isPressed = {Up = 3.5, Start = 3.0}}, frames)

  assert(#navigationStack.pushed == 1, "The hold should open a bug report")
  assert(frames.read[1] == frames.copies[1], "The screenshot should be of the frame copied when Start went down")
  assert(frames.copies[1].released, "The copy should be released once the screenshot is taken")
  runShortcutsRecordingFrames(navigationStack, {isDown = {}, isPressed = {}}, frames)
end

local function testLettingGoOfStartReleasesTheCopiedFrame()
  local navigationStack = recordingNavigationStack({name = "GameBaseScene"})
  local frames = {copies = {}, read = {}}

  runShortcutsRecordingFrames(navigationStack, {isDown = {Start = true}, isPressed = {}}, frames)
  runShortcutsRecordingFrames(navigationStack, {isDown = {}, isPressed = {Start = 0.5}}, frames)
  assert(not frames.copies[1].released, "The copy should be kept while Start is held")
  runShortcutsRecordingFrames(navigationStack, {isDown = {}, isPressed = {}}, frames)

  assert(frames.copies[1].released, "Letting go of Start without a bug report should release the copy")
  assert(#navigationStack.pushed == 0)
end

testHoldingUpAndStartOpensABugReportOnce()
testHoldingUpAndStartInABugReportOpensNoOther()
testHoldingUpAndStartOpensNoBugReportOverAMatchThatCannotPause()
testABugReportOpenedByHoldShowsTheFrameFromBeforeStartWentDown()
testLettingGoOfStartReleasesTheCopiedFrame()
