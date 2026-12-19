local ReplayBrowserScene = require("client.src.scenes.ReplayBrowserScene")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local NetClient = require("client.src.network.NetClient")
local Match = require("common.engine.Match")
local GeneratorSource = require("common.engine.GeneratorSource")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local InputCompression = require("common.data.InputCompression")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local TouchDataEncoding = require("common.data.TouchDataEncoding")
local input = require("client.src.inputManager")
local ClientMatch = require("client.src.ClientMatch")
local ReplayV3 = require("common.data.ReplayV3")
local FileUtils = require("client.src.FileUtils")
local ReleaseBuild = require("client.tests.ReleaseBuild")
local TestScreen = require("client.tests.TestScreen")

local originalNavigation = GAME.navigationStack
local originalRoom = GAME.battleRoom
local originalNetState = GAME.netClient.state
local originalMessageBox = love.window.showMessageBox
local originalInputDown = input.everyDevice.isDown
local originalLastReplayPath = GAME.lastReplayPath
local replayTestDirectory
local cancelSounds = 0
local originalCancelSfx = GAME.theme.playCancelSfx
local liveMatches = {}

---@param file love.File
---@return boolean
local function handleReplayFileDrop(file)
  return GAME:onFileDropped(file)
end

---@return table
local function makeReplayData()
  local mode = GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS)
  local match = Match(GeneratorSource(1, false), mode.matchRules)
  match:createStackWithSettings(LevelPresets.getModern(5), false, "controller")
  local replay = json.decode(json.encode(match:createNewReplay()))
  replay.metadata.gameModeName = "endless"
  replay.metadata.stacks = {{stackIndex = 1, name = "Dropped Replay Player", level = 5, wins = 0}}
  replay.stacks[1].inputs = "A600"
  return replay
end

---@param contents string
---@param filename string?
---@param failure string?
---@return love.File
---@return table
local function droppedFile(contents, filename, failure)
  local calls = {opens = 0, reads = 0, closes = 0}
  ---@class ReplayDropTestFile : love.filesystem.File
  local file = {}
  function file:getFilename()
    return filename or "C:\\external folder\\test-replay.json"
  end
  function file:isOpen()
    return false
  end
  function file:open(mode)
    assert(mode == "r", "Dropped files must only be opened for reading")
    calls.opens = calls.opens + 1
    return failure ~= "open", "Test open failure"
  end
  function file:read()
    calls.reads = calls.reads + 1
    if failure == "read" then
      return nil, "Test read failure"
    end
    return contents, #contents
  end
  function file:close()
    calls.closes = calls.closes + 1
    return failure ~= "close", "Test close failure"
  end
  return file, calls
end

local function testMenu(name)
  ---@class ReplayDropTestScene : Scene
  local menu = Scene({})
  menu.name = name
  return menu
end

local function resetNavigation()
  GAME.navigationStack = NavigationStack({})
  TestScreen.put(GAME.navigationStack)
  local menu = MainMenuScene()
  GAME.navigationStack:push(menu)
  GAME.navigationStack:updateSelf(1 / 60)
  GAME.battleRoom = nil
  GAME.netClient.state = NetClient.STATES.OFFLINE
  input.everyDevice.isDown = {}
  cancelSounds = 0
  return menu
end

local function finishTransition()
  GAME.navigationStack:updateSelf(1 / 60)
  GAME.navigationStack:getRoot():layOut()
  return GAME.navigationStack:getActiveScene()
end

-- Returns whether a label under the element that isn't hidden shows the text
---@param element UiElement
---@param text string
---@return boolean
local function showsText(element, text)
  if not element.isVisible then
    return false
  end
  if element.TYPE == "Label" and element.shownText == text then
    return true
  end
  for _, child in ipairs(element.children) do
    if showsText(child, text) then
      return true
    end
  end
  return false
end

-- Updates, lays out and draws the scene, as a frame does, and errors unless it shows the text
---@param scene Scene
---@param text string
local function assertDisplayed(scene, text)
  scene.uiRoot:update(0)
  scene:layOut()
  scene:draw()
  assert(showsText(scene.uiRoot, text), "Expected the replay browser to display: " .. text)
end

-- Dispatches a frame in which every device presses the key to the scene
---@param scene Scene
---@param key string
local function press(scene, key)
  input.everyDevice.isDown[key] = 1
  scene:dispatchPresses(1 / 60)
  input.everyDevice.isDown[key] = nil
end

-- Confirms the replay selected in the browser, which plays it
---@param browser Scene
local function confirmReplay(browser)
  press(browser, "Swap1")
  local scene = finishTransition()
  assert(scene.name == "ReplayGameScene", "Confirm should start replay playback")
  liveMatches[scene.match] = true
  return scene
end

local function testDropShowsDetailsBeforePlaying()
  local menu = resetNavigation()
  local file, calls = droppedFile(json.encode(makeReplayData()))
  assert(handleReplayFileDrop(file))
  assert(calls.opens == 1 and calls.reads == 1 and calls.closes == 1)
  local browser = finishTransition() --[[@as ReplayBrowserScene]]
  assert(browser.name == "ReplayBrowserScene", "A drop should show details, not immediately play")
  local scenes = GAME.navigationStack.scenes
  assert(#scenes == 2 and scenes[1] == menu and #browser.menus == 2, "the browser shows the drop in a menu of its own")
  assertDisplayed(browser, "test-replay.json")
  assertDisplayed(browser, loc("rp_level", 5))
  assert(browser.page.card ~= nil, "the card shows the dropped replay")
  assert(cancelSounds == 0)

  local scene = confirmReplay(browser)
  assert(scene.match.supportsPause and scene.match.renderDuringPause)
  local clock = scene.match.engine.clock
  scene:update(1 / 60)
  assert(scene.match.engine.clock > clock, "The dropped replay should actually advance")
  assert(scene.saveReplay == false, "Watching should not save or overwrite the replay")
end

-- A dropped replay saved before replays kept their time says no date, rather than the moment it was dropped
local function testADroppedReplayWithoutATimeHasNoDate()
  resetNavigation()
  local contents = love.filesystem.read("common/tests/engine/replays/v047-2023-02-13-02-07-36-Spd3-Dif1-endless.json")
  assert(handleReplayFileDrop(droppedFile(contents)))
  local browser = finishTransition() --[[@as ReplayBrowserScene]]
  assert(browser.page.shownRows[1].entry:getTimestamp() == nil, "the replay doesn't say when it was played")
end

local function testPlaybackRefusesDropsWithoutReadingTheFile()
  resetNavigation()
  assert(handleReplayFileDrop(droppedFile(json.encode(makeReplayData()))))
  local scene = confirmReplay(finishTransition())
  local file, calls = droppedFile(json.encode(makeReplayData()), "replacement.json")
  assert(not handleReplayFileDrop(file), "A drop during playback must be refused")
  assert(calls.opens == 0 and cancelSounds == 1)
  assert(GAME.navigationStack:getActiveScene() == scene and not scene.match.engine.aborted,
    "A refused drop must leave the replay playing")
end

local function testDropReplacesTheReplayShownInTheBrowser()
  resetNavigation()
  assert(handleReplayFileDrop(droppedFile(json.encode(makeReplayData()))))
  local browser = finishTransition() --[[@as ReplayBrowserScene]]
  local malformed = makeReplayData()
  malformed.panelSource = nil
  assert(not handleReplayFileDrop(droppedFile(json.encode(malformed), "invalid.json")))
  assertDisplayed(browser, "test-replay.json")

  assert(handleReplayFileDrop(droppedFile(json.encode(makeReplayData()), "replacement.JSON")))
  assert(finishTransition() == browser and #browser.menus == 2,
         "the browser shows the new drop in place of the menu of the one before")
  assertDisplayed(browser, "replacement.JSON")
  assert(not showsText(browser.uiRoot, "test-replay.json"), "the new replay replaces the one dropped before")
  confirmReplay(browser)
end

local function testDropIntoBrowserAndBackNavigation()
  local menu = resetNavigation()
  GAME.lastReplayPath = nil
  local browser = ReplayBrowserScene({basePath = "replayFileDropTestsNoReplays"})
  GAME.navigationStack:push(browser)
  finishTransition()
  for i = 1, 3 do
    assert(handleReplayFileDrop(droppedFile(json.encode(makeReplayData()), "replay" .. i .. ".json")))
    assert(finishTransition() == browser)
    assert(#GAME.navigationStack.scenes == 2 and #browser.menus == 2)
  end
  press(browser, "Swap2")
  assert(finishTransition() == browser)
  assertDisplayed(browser, loc("menu_replays"))
  press(browser, "Swap2")
  assert(finishTransition() == menu)
end

-- A replay dropped on a page of the main menu's, such as Settings, opens in a new replay browser over it
local function testADropOnSettingsOpensTheBrowser()
  local menu = resetNavigation()
  local settings = menu:createSettingsScene()
  GAME.navigationStack:push(settings)
  finishTransition()

  assert(handleReplayFileDrop(droppedFile(json.encode(makeReplayData()))), "Settings takes a dropped replay")

  local browser = finishTransition()
  local scenes = GAME.navigationStack.scenes
  assert(#scenes == 3 and scenes[2] == settings and browser.name == "ReplayBrowserScene",
         "a new browser over Settings shows the drop")
  assertDisplayed(browser, "test-replay.json")
end

-- A replay dropped inside a folder of the replay browser, opened on its first menu, is shown by that browser, over the folder;
-- the browser lists a replays folder of the test's own holding one folder
local function testADropInsideAReplayFolderShowsItInThatBrowser()
  local basePath = "__ReplayFileDropTestsFolders"
  assert(not love.filesystem.getInfo(basePath), "the test's replays folder must not overwrite existing files")
  assert(love.filesystem.createDirectory(basePath .. "/a folder"))
  local ok, err = pcall(function()
    resetNavigation()
    GAME.lastReplayPath = nil
    local browser = ReplayBrowserScene({basePath = basePath})
    GAME.navigationStack:push(browser)
    finishTransition()
    browser.page:openRow(browser.page.shownRows[1])
    assert(finishTransition() == browser and #browser.menus == 2, "a folder of the browser is shown")
    local opened = browser.menus[2]

    assert(handleReplayFileDrop(droppedFile(json.encode(makeReplayData()))), "a folder takes a dropped replay")

    assert(finishTransition() == browser and #browser.menus == 3 and browser.menus[2] == opened,
           "the browser shows the drop over the folder")
    assertDisplayed(browser, "test-replay.json")
  end)
  assert(love.filesystem.remove(basePath .. "/a folder"))
  assert(love.filesystem.remove(basePath))
  assert(ok, err)
end

local function testOtherMenusRefuseDropsWithoutReadingTheFile()
  resetNavigation()
  local nested = testMenu("SoundTestScene")
  GAME.navigationStack:push(nested)
  finishTransition()
  local file, calls = droppedFile(json.encode(makeReplayData()))
  assert(not handleReplayFileDrop(file), "Only the main menu and the replay browser accept drops")
  assert(calls.opens == 0 and cancelSounds == 1)
  assert(GAME.navigationStack:getActiveScene() == nested and #GAME.navigationStack.scenes == 2)
end

local function testRejectedFilesKeepTheCurrentScene()
  local invalidContents = {"", "{broken json", "null", "true", "42", "[]", "{}", '{"puzzles":[]}', "{} {}"}
  local malformed = makeReplayData()
  malformed.metadata.stacks[1].stackIndex = nil
  invalidContents[#invalidContents + 1] = json.encode(malformed)
  malformed = makeReplayData()
  malformed.replayVersion = 99
  invalidContents[#invalidContents + 1] = json.encode(malformed)
  malformed = makeReplayData()
  malformed.stacks[1].levelData = {}
  invalidContents[#invalidContents + 1] = json.encode(malformed)
  malformed = makeReplayData()
  malformed.stacks[1].stackType = 2
  malformed.stacks[1].attackSettings = {}
  invalidContents[#invalidContents + 1] = json.encode(malformed)
  for _, contents in ipairs(invalidContents) do
    local menu = resetNavigation()
    local file, calls = droppedFile(contents)
    assert(not handleReplayFileDrop(file))
    assert(GAME.navigationStack:getActiveScene() == menu)
    assert(cancelSounds == 1)
    assert(calls.closes == 1, "Invalid JSON must not leave the dropped file open")
  end

  for _, filename in ipairs({"replay.txt", "replay.json.bak", "replay"}) do
    resetNavigation()
    local file, calls = droppedFile(json.encode(makeReplayData()), filename)
    assert(handleReplayFileDrop(file), "Valid replay contents must not require a .json extension")
    assert(calls.opens == 1 and calls.closes == 1 and cancelSounds == 0)
    assertDisplayed(finishTransition(), filename)
  end

  for _, failure in ipairs({"open", "read", "close"}) do
    local menu = resetNavigation()
    local file, calls = droppedFile("{}", nil, failure)
    assert(not handleReplayFileDrop(file))
    assert(GAME.navigationStack:getActiveScene() == menu and cancelSounds == 1)
    assert(calls.closes == (failure == "open" and 0 or 1))
  end
end

---@param replay table
---@param scene Scene
local function assertRejectedReplay(replay, scene)
  local priorCancels = cancelSounds
  local file, calls = droppedFile(json.encode(replay))
  assert(not handleReplayFileDrop(file), "Malformed replay should be rejected before changing scenes")
  assert(calls.closes == 1)
  assert(cancelSounds == priorCancels + 1)
  assert(GAME.navigationStack:getActiveScene() == scene, "Invalid replay should keep the current scene")
end

local function testRejectsMissingFields()
  local menu = resetNavigation()
  for _, field in ipairs({"engineVersion", "rules", "garbageFlows"}) do
    local replay = makeReplayData()
    replay[field] = nil
    assertRejectedReplay(replay, menu)
  end
  local replay = makeReplayData()
  replay.metadata.stacks = nil
  assertRejectedReplay(replay, menu)
  replay = makeReplayData()
  replay.stacks[1].levelData.colors = nil
  assertRejectedReplay(replay, menu)
end

local function testAcceptsDataPlaybackRunsWith()
  local unusedMetadata = makeReplayData()
  unusedMetadata.metadata.stacks[1].difficulty = true
  local threeStacks = makeReplayData()
  for i = 2, 3 do
    threeStacks.stacks[i] = threeStacks.stacks[1]
    local metadata = json.decode(json.encode(threeStacks.metadata.stacks[1]))
    metadata.stackIndex = i
    threeStacks.metadata.stacks[i] = metadata
  end
  local contents = {json.encode(makeReplayData()) .. " {}", json.encode(unusedMetadata), json.encode(threeStacks)}
  for _, content in ipairs(contents) do
    resetNavigation()
    assert(handleReplayFileDrop(droppedFile(content)), "Data the replay plays with must not be refused")
    assert(cancelSounds == 0)
  end
end

local function testValidControllerAndTouchInputStreams()
  local touchInputs = {
    "A",
    TouchDataEncoding.touchDataToLatinString(false, 0, 0, 6),
    TouchDataEncoding.touchDataToLatinString(true, 0, 0, 6),
    TouchDataEncoding.touchDataToLatinString(false, 1, 1, 6),
    TouchDataEncoding.touchDataToLatinString(true, 12, 6, 6)
  }
  for _, example in ipairs({
    {inputMethod = "controller", inputs = KeyDataEncoding.base64encode},
    {inputMethod = "touch", inputs = touchInputs}
  }) do
    resetNavigation()
    local replay = makeReplayData()
    replay.stacks[1].inputMethod = example.inputMethod
    replay.stacks[1].inputs = InputCompression.compressInputTable(example.inputs)
    assert(handleReplayFileDrop(droppedFile(json.encode(replay))))
    local browser = finishTransition()
    assertDisplayed(browser, "test-replay.json")
    local scene = confirmReplay(browser)
    for _ = 1, #example.inputs do
      scene.match:run()
    end
    assert(scene.match.engine.clock == #example.inputs, "Every input should be playable")
  end
end

local function testUnavailableStatesDoNotReadTheFile()
  for _, state in pairs(NetClient.STATES) do
    if state ~= NetClient.STATES.OFFLINE then
      resetNavigation()
      GAME.netClient.state = state
      local file, calls = droppedFile(json.encode(makeReplayData()))
      assert(not handleReplayFileDrop(file))
      assert(calls.opens == 0 and cancelSounds == 1)
    end
  end
  local blockers = {
    function()
      GAME.battleRoom = BattleRoom(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS))
    end,
    function()
      GAME.navigationStack:push(testMenu("TransitionTestScene"))
    end
  }
  for _, block in ipairs(blockers) do
    resetNavigation()
    block()
    local file, calls = droppedFile(json.encode(makeReplayData()))
    assert(not handleReplayFileDrop(file))
    assert(calls.opens == 0 and cancelSounds == 1)
    if GAME.battleRoom then
      GAME.battleRoom:shutdown()
    end
  end
end

local function testIncompatibleVersionUsesExistingWarning()
  resetNavigation()
  local data = makeReplayData()
  data.engineVersion = "999"
  assert(handleReplayFileDrop(droppedFile(json.encode(data))))
  local browser = finishTransition()
  assertDisplayed(browser, loc("rp_browser_wrong_version"))
  press(browser, "Swap1")
  assert(finishTransition() == browser and cancelSounds == 1, "a replay of another version doesn't start")
end

local function testLegacyReplayFiles()
  local path = "common/tests/engine/replays/"
  for _, filename in ipairs(love.filesystem.getDirectoryItems(path)) do
    if filename:match("%.json$") then
      resetNavigation()
      local contents = assert(love.filesystem.read(path .. filename))
      assert(ReplayBrowserScene.createFromReplayFile(FileUtils.openFile(path .. filename, "r")),
        "Could not read browser fixture " .. filename)
      assert(handleReplayFileDrop(droppedFile(contents, filename)), "Could not open fixture " .. filename)
      assertDisplayed(finishTransition(), filename)
    end
  end
end

local function testBrowserUsesSharedLoading()
  local directory = "replays/replayFileDropTests"
  assert(not love.filesystem.getInfo(directory), "Replay test directory must not overwrite existing files")
  assert(love.filesystem.createDirectory(directory))
  replayTestDirectory = directory
  local path = directory .. "/test.json"
  GAME.lastReplayPath = path

  -- Returns a new browser in the folder of the last replay saved, which its Go to Latest opens
  local function openReplaysFolder(contents)
    resetNavigation()
    assert(love.filesystem.write(path, contents))
    local browser = ReplayBrowserScene({})
    GAME.navigationStack:push(browser)
    finishTransition()
    browser.page:openRow(browser.menus[1].rowCache.latest)
    return finishTransition()
  end

  local browser = openReplaysFolder(json.encode(makeReplayData()))
  assertDisplayed(browser, "replayFileDropTests")
  assertDisplayed(browser, loc("rp_level", 5))
  assert(cancelSounds == 0)
  local scene = confirmReplay(browser)
  scene:update(1 / 60)
  assert(scene.match.engine.clock > 0, "A browser-selected replay should still play")

  local invalidContents = {"{}", "{broken json"}
  local malformed = makeReplayData()
  malformed.engineVersion = nil
  invalidContents[#invalidContents + 1] = json.encode(malformed)
  for _, contents in ipairs(invalidContents) do
    browser = openReplaysFolder(contents)
    assertDisplayed(browser, "test.json · " .. loc("rp_unreadable"))
    browser.page:openRow(browser.page.shownRows[browser.page.menu.selectedIndex])
    assert(GAME.navigationStack:getActiveScene() == browser, "Invalid replays should be listed but not start")
    assert(cancelSounds == 1, "Opening an invalid replay plays the cancel sound")
  end
end

local function testLoadingDoesNotCreateMatch()
  resetNavigation()
  local data = makeReplayData()
  local originalCreate = Match.createFromReplay
  local creations = 0
  Match.createFromReplay = function()
    creations = creations + 1
    error("Loading replay data must not construct a match")
  end
  local success, err = pcall(function()
    assert(ReplayV3.validate(data))
    assert(ReplayBrowserScene.createFromReplayFile(droppedFile(json.encode(data))))
    assert(handleReplayFileDrop(droppedFile(json.encode(data))))
  end)
  Match.createFromReplay = originalCreate
  assert(success, err)
  assert(creations == 0)
end

local function testBrowserPropagatesPlaybackFailure()
  resetNavigation()
  assert(handleReplayFileDrop(droppedFile(json.encode(makeReplayData()))))
  local browser = finishTransition()
  local originalCreate = ClientMatch.createFromReplay
  ClientMatch.createFromReplay = function()
    error("Unexpected replay setup bug")
  end
  local success, err = pcall(press, browser, "Swap1")
  input.everyDevice.isDown.Swap1 = nil
  ClientMatch.createFromReplay = originalCreate
  assert(not success and tostring(err):find("Unexpected replay setup bug", 1, true),
    "Unexpected playback errors must propagate instead of being reported as invalid files")
  assert(GAME.navigationStack:getActiveScene() == browser)
  assert(cancelSounds == 0)
end

local function runTests()
  love.window.showMessageBox = function()
    error("Replay loading must not open a modal dialog")
  end
  GAME.theme.playCancelSfx = function()
    cancelSounds = cancelSounds + 1
  end
  testDropShowsDetailsBeforePlaying()
  testPlaybackRefusesDropsWithoutReadingTheFile()
  testDropReplacesTheReplayShownInTheBrowser()
  testDropIntoBrowserAndBackNavigation()
  testADropOnSettingsOpensTheBrowser()
  testADropInsideAReplayFolderShowsItInThatBrowser()
  testOtherMenusRefuseDropsWithoutReadingTheFile()
  testRejectedFilesKeepTheCurrentScene()
  testRejectsMissingFields()
  testAcceptsDataPlaybackRunsWith()
  testValidControllerAndTouchInputStreams()
  testUnavailableStatesDoNotReadTheFile()
  ReleaseBuild.run(testIncompatibleVersionUsesExistingWarning)
  testLegacyReplayFiles()
  testADroppedReplayWithoutATimeHasNoDate()
  testBrowserUsesSharedLoading()
  testLoadingDoesNotCreateMatch()
  testBrowserPropagatesPlaybackFailure()
end

local success, err = xpcall(runTests, debug.traceback)
for match in pairs(liveMatches) do
  match:deinit()
end
if GAME.battleRoom and GAME.battleRoom ~= originalRoom then
  GAME.battleRoom:shutdown()
end
GAME.navigationStack = originalNavigation
GAME.battleRoom = originalRoom
GAME.netClient.state = originalNetState
love.window.showMessageBox = originalMessageBox
GAME.theme.playCancelSfx = originalCancelSfx
input.everyDevice.isDown = originalInputDown
if replayTestDirectory then
  assert(love.filesystem.remove(replayTestDirectory .. "/test.json"))
  assert(love.filesystem.remove(replayTestDirectory))
  GAME.lastReplayPath = originalLastReplayPath or "replays"
  ReplayBrowserScene({})
end
GAME.lastReplayPath = originalLastReplayPath
assert(success, err)
