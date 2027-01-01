local ChallengeModePlayerStack = require("client.src.ChallengeModePlayerStack")
local handleShortcuts = require("client.src.Shortcuts")
local input = require("client.src.inputManager")
local FileUtils = require("client.src.FileUtils")
local Player = require("client.src.Player")
local NotificationCenter = require("client.src.ui.NotificationCenter")
local BugReport = require("client.src.BugReport")
local UIElement = require("client.src.ui.UIElement")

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
  return {match = {players = {{name = "Player"}}, stacks = {{engine = engine}}}}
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

local function testExportingAComputerPlayersAttacksWritesNothing()
  local written = {}
  local stack = setmetatable({}, {__index = ChallengeModePlayerStack})
  local scene = {match = {players = {{name = "Player"}, {name = "Stage 1"}}, stacks = {{}, stack}}}
  local standIns = {
    {target = FileUtils, key = "writeJson", value = function(_, fileName) written[#written + 1] = fileName end},
    {target = GAME.navigationStack, key = "getActiveScene", value = function() return scene end},
  }
  withShortcutState({allKeys = {"2"}, pressed = {"Ctrl"}}, standIns, function()
    handleShortcuts()

    assert(#written == 0, "ctrl+2 on a computer player's stack should write no attack file, but wrote " .. #written)
  end)
end

testExportingAComputerPlayersAttacksWritesNothing()

-- A stand-in for the overlay over a game in the scene, recording the scenes opened on it, with the root of the game's elements
---@param activeScene table the scene the game is in
local function recordingOverlay(activeScene)
  local overlay = {opened = {}, hasSceneOpen = false, gameStack = {}, uiRoot = UIElement({})}
  function overlay.gameStack:getActiveScene()
    return activeScene
  end
  function overlay.gameStack:containsScene(sceneClass)
    return activeScene.name == sceneClass.name
  end
  function overlay:isOpen()
    return self.hasSceneOpen
  end
  function overlay:open(scene)
    self.opened[#self.opened + 1] = scene
  end
  return overlay
end

-- Runs the shortcuts once with the first input configuration's Up and Start keys held for the given seconds. The configuration
-- itself holds nothing, as after a press that picked the player's device, which is ignored until it is let go.
local function holdUpAndStart(overlay, upSeconds, startSeconds)
  local configurations = {{Up = "up", Start = "return", isDown = {}, isPressed = {}}, {isDown = {}, isPressed = {}}}
  withShortcutState({}, {
    {target = input, key = "inputConfigurations", value = configurations},
    {target = input.allKeys, key = "isPressed", value = {up = upSeconds, ["return"] = startSeconds}},
    {target = GAME, key = "navigationStack", value = overlay.gameStack},
    {target = GAME, key = "overlayStack", value = overlay},
    {target = GAME, key = "uiRoot", value = overlay.uiRoot},
  }, function()
    handleShortcuts()
  end)
end

local function testHoldingUpAndStartOpensABugReportOnce()
  local gameScene = {name = "GameBaseScene"}
  local overlay = recordingOverlay(gameScene)

  holdUpAndStart(overlay, 0.9, 1.5)
  assert(#overlay.opened == 0, "Holding for less than 1 second should not open a bug report")
  holdUpAndStart(overlay, 1.0, 1.6)
  assert(#overlay.opened == 1, "Holding Up and Start for 1 second should open a bug report, opened " .. #overlay.opened)
  local bugReport = overlay.opened[1]
  assert(bugReport.name == "BugReportScene" and bugReport.draft.reportedScene == gameScene, "The bug report should report the scene the player was in")
  assert(table.concat(bugReport.keysHeldToOpen, " ") == "up return", "The bug report should know the keys still held")
  holdUpAndStart(overlay, 1.1, 1.7)
  assert(#overlay.opened == 1, "Holding on should not open another bug report")

  holdUpAndStart(overlay, nil, 1.8)
  holdUpAndStart(overlay, 1.0, 1.9)
  assert(#overlay.opened == 2, "Letting go and holding again should open a bug report again")
  holdUpAndStart(overlay, nil, nil)
end

local function testHoldingUpAndStartShowsHowFarTheHoldIs()
  local overlay = recordingOverlay({name = "GameBaseScene"})
  local shown = overlay.uiRoot.children

  holdUpAndStart(overlay, nil, 0.5)
  assert(#shown == 0, "Start alone should show no hold")
  holdUpAndStart(overlay, 0.25, 0.5)
  assert(#shown == 1 and shown[1].holdBar.fill.endFraction == 0.25, "The hold should show a quarter of the way")
  holdUpAndStart(overlay, 0.75, 1.0)
  assert(#shown == 1 and shown[1].holdBar.fill.endFraction == 0.75, "The same card should show three quarters of the way")
  holdUpAndStart(overlay, nil, 1.1)
  assert(#shown == 0, "Letting go should take the card away")

  holdUpAndStart(overlay, 0.5, 0.5)
  holdUpAndStart(overlay, 1.0, 1.0)
  assert(#overlay.opened == 1 and #shown == 0, "The card should be gone once the bug report opens")
  holdUpAndStart(overlay, nil, nil)
end

local function testAHoldThatOpensNoBugReportShowsNoProgress()
  local overlay = recordingOverlay({name = "LobbyScene"})
  overlay.hasSceneOpen = true
  holdUpAndStart(overlay, 0.5, 0.5)
  assert(#overlay.uiRoot.children == 0, "A hold over another overlay should show nothing")
  holdUpAndStart(overlay, nil, nil)
end

local function testHoldingUpAndStartWithAnOverlayOpenOpensNoBugReport()
  local overlay = recordingOverlay({name = "LobbyScene"})
  overlay.hasSceneOpen = true
  holdUpAndStart(overlay, 1.0, 1.0)
  holdUpAndStart(overlay, nil, nil)
  assert(#overlay.opened == 0, "A bug report should not open over another overlay")
end

-- Help opens it on the game's own navigation stack
local function testHoldingUpAndStartInABugReportFromHelpOpensNoOther()
  local overlay = recordingOverlay({name = "BugReportScene"})
  holdUpAndStart(overlay, 1.0, 1.0)
  holdUpAndStart(overlay, nil, nil)
  assert(#overlay.opened == 0, "A bug report should not open over another")
end

-- The match goes on under the report, so the other player's game doesn't wait
local function testHoldingUpAndStartOpensABugReportOverAMatchThatCannotPause()
  local overlay = recordingOverlay({name = "GameBaseScene", match = {supportsPause = false, ended = false}})
  holdUpAndStart(overlay, 1.0, 1.0)
  holdUpAndStart(overlay, nil, nil)
  assert(#overlay.opened == 1, "A bug report should open over a running match that can't pause")
end

-- A stand-in for a copy of a frame, which records whether it was released
local function frameCopy()
  local copy = {released = false}
  function copy:release()
    self.released = true
  end
  return copy
end

-- Runs the shortcuts once with the keys of an input configuration in the given state and the frames copied and read recorded
---@param overlay table
---@param keys {isDown: table<string, boolean>, isPressed: table<string, number>} by key, up for Up and return for Start
---@param frames {copies: table[], read: table[]}
local function runShortcutsRecordingFrames(overlay, keys, frames)
  withShortcutState({}, {
    {target = input, key = "inputConfigurations", value = {{Up = "up", Start = "return", isDown = {}, isPressed = {}}}},
    {target = input.allKeys, key = "isDown", value = keys.isDown},
    {target = input.allKeys, key = "isPressed", value = keys.isPressed},
    {target = GAME, key = "navigationStack", value = overlay.gameStack},
    {target = GAME, key = "overlayStack", value = overlay},
    {target = GAME, key = "uiRoot", value = overlay.uiRoot},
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
  local overlay = recordingOverlay({name = "GameBaseScene"})
  local frames = {copies = {}, read = {}}

  runShortcutsRecordingFrames(overlay, {isDown = {["return"] = true}, isPressed = {up = 1}}, frames)
  assert(#frames.copies == 1, "Start going down should copy the frame, copied " .. #frames.copies)
  runShortcutsRecordingFrames(overlay, {isDown = {}, isPressed = {up = 1.5, ["return"] = 1.0}}, frames)

  assert(#overlay.opened == 1, "The hold should open a bug report")
  assert(frames.read[1] == frames.copies[1], "The screenshot should be of the frame copied when Start went down")
  assert(frames.copies[1].released, "The copy should be released once the screenshot is taken")
  runShortcutsRecordingFrames(overlay, {isDown = {}, isPressed = {}}, frames)
end

local function testLettingGoOfStartReleasesTheCopiedFrame()
  local overlay = recordingOverlay({name = "GameBaseScene"})
  local frames = {copies = {}, read = {}}

  runShortcutsRecordingFrames(overlay, {isDown = {["return"] = true}, isPressed = {}}, frames)
  runShortcutsRecordingFrames(overlay, {isDown = {}, isPressed = {["return"] = 0.5}}, frames)
  assert(not frames.copies[1].released, "The copy should be kept while Start is held")
  runShortcutsRecordingFrames(overlay, {isDown = {}, isPressed = {}}, frames)

  assert(frames.copies[1].released, "Letting go of Start without a bug report should release the copy")
  assert(#overlay.opened == 0)
end

testHoldingUpAndStartOpensABugReportOnce()
testHoldingUpAndStartShowsHowFarTheHoldIs()
testAHoldThatOpensNoBugReportShowsNoProgress()
testHoldingUpAndStartWithAnOverlayOpenOpensNoBugReport()
testHoldingUpAndStartInABugReportFromHelpOpensNoOther()
testHoldingUpAndStartOpensABugReportOverAMatchThatCannotPause()
testABugReportOpenedByHoldShowsTheFrameFromBeforeStartWentDown()
testLettingGoOfStartReleasesTheCopiedFrame()

local function testAltWithANumberChangesTheWinCounts()
  local players = {Player("Left", 1), Player("Right", 2)}
  local standIns = {{target = GAME, key = "battleRoom", value = {players = players}}}
  local presses = {
    {number = "1", left = 1, right = 0}, {number = "1", left = 2, right = 0}, {number = "3", left = 2, right = 1},
    {number = "2", left = 1, right = 1}, {number = "4", left = 1, right = 0}, {number = "4", left = 1, right = 0},
    {number = "3", left = 1, right = 1}, {number = "5", left = 0, right = 0}, {number = "2", left = 0, right = 0},
  }
  for i, press in ipairs(presses) do
    withShortcutState({allKeys = {press.number}, pressed = {"Alt"}}, standIns, handleShortcuts)
    local left, right = players[1]:getWinCountForDisplay(), players[2]:getWinCountForDisplay()
    assert(left == press.left and right == press.right, "press " .. i .. ", Alt+" .. press.number .. ", left " .. left .. " and " .. right .. " wins")
  end
end

testAltWithANumberChangesTheWinCounts()
