local BugReport = require("client.src.BugReport")
local ClientProtocol = require("common.network.ClientProtocol")
local TcpClient = require("client.src.network.TcpClient")
local logger = require("common.lib.logger")
local ClientMatch = require("client.src.ClientMatch")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")
local LevelPresets = require("common.data.LevelPresets")
local Player = require("client.src.Player")
local json = require("common.lib.dkjson")
local Scene = require("client.src.scenes.Scene")
local tableUtils = require("common.lib.tableUtils")
local BugReportScene = require("client.src.scenes.BugReportScene")
local SetUserIdMenuScene = require("client.src.scenes.SetUserIdMenuScene")
local ServerMessages = require("client.src.network.ServerMessages")

local lastFinishedMatchReplayBeforeTheTests = GAME.lastFinishedMatchReplay

---@return ClientMatch
local function createRunningVersusMatch()
  ---@type Player[]
  local players = {}
  for i = 1, 2 do
    local player = Player.createLocalPlayerFromConfig()
    player.isLocal = false
    player:setLevel(10)
    player:setLevelData(LevelPresets.getModern(10))
    player:setStyle(GameModes.Styles.MODERN)
    player.playerNumber = i
    players[#players + 1] = player
  end
  local match = ClientMatch.createFromGameMode(players, GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), GeneratorSource(1, true), false)
  match:start()
  for _, player in ipairs(players) do
    local engine = match:getStackOfPlayer(player).engine
    engine:receiveConfirmedInput(string.rep(engine:idleInput(), 10))
  end
  match:run()
  return match
end

-- the user id is what logs a player in, so whoever read it could play as them; the log a report sends must not hold it
local function theLoginSecretIsNotInTheReportedLog()
  local userId = "bugReportTestsUserId9f3a"
  local logLevel = logger.logLevel
  logger.setLogLevel(logger.levels.DEBUG)
  local fakeClient = {send = function() end}
  local ok, err = pcall(TcpClient.sendRequest, fakeClient, ClientProtocol.requestLogin(userId, "Bob"))
  logger.setLogLevel(logLevel)
  assert(ok, err)

  local log = BugReport.collect("", nil).log
  assert(log:find("login_request", 1, true), "The login request should be in the log")
  assert(not log:find(userId, 1, true), "The user id should not be in the log")
end

-- the server gives a new player their user id in its answer to their first login
local function theLoginSecretTheServerGivesANewPlayerIsNotInTheReportedLog()
  local userId = "bugReportTestsNewUserId4c7e"
  local logLevel = logger.logLevel
  logger.setLogLevel(logger.levels.DEBUG)
  local queue = ServerQueue()
  queue:push(ServerMessages.sanitizeServerMessage({type = "loginResponse", content = {approved = true, newUserId = userId}}))
  logger.setLogLevel(logLevel)

  local log = BugReport.collect("", nil).log
  assert(log:find("login_successful", 1, true), "The server's answer should be in the log")
  assert(not log:find(userId, 1, true), "The new user id should not be in the log")
  assert(queue:pop().new_user_id == userId, "The login should still get the new user id")
end

local function aShortLogIsKeptWhole()
  local log = "first line\nsecond line\n"
  assert(BugReport.getLogTail(log, 100) == log)
end

local function aLongLogKeepsItsEndFromALineStart()
  local log = "old line one\nold line two\nnew line\n"
  local tail = BugReport.getLogTail(log, 15)
  assert(tail == "new line\n", "Expected the last whole line, got " .. tail)
end

local function modsAreListedSorted()
  local mods = BugReport.getInstalledMods()
  for kind, ids in pairs(mods) do
    for i = 2, #ids do
      assert(ids[i - 1] <= ids[i], kind .. " should be sorted")
    end
  end
  assert(#mods.characters == #tableUtils.getKeys(characters), "Every character should be listed")
end

-- a match still being played has no inputs in its replay yet, so the report sends the last finished one
local function aRunningMatchSendsTheReplayOfTheLastFinishedMatch()
  local finishedMatch = createRunningVersusMatch()
  finishedMatch:abort()
  GAME.lastFinishedMatchReplay = finishedMatch.replay
  local runningMatch = createRunningVersusMatch()

  assert(BugReport.findFinishedReplay(runningMatch) == finishedMatch.replay)
  assert(BugReport.findFinishedReplay(nil) == finishedMatch.replay)
  runningMatch:deinit()
  finishedMatch:deinit()
end

-- on the game over screen, or watching a replay, the match's own replay is complete
local function aFinishedMatchSendsItsOwnReplay()
  GAME.lastFinishedMatchReplay = nil
  local match = createRunningVersusMatch()
  match:abort()

  local replay = assert(BugReport.findFinishedReplay(match), "The report should send a replay")
  assert(replay == match.replay and replay.metadata.completed, "The report should send the match's finished replay")
  assert(replay.stacks[1].inputs, "The finished replay should hold the inputs")
  match:deinit()
end

-- A PNG of noise, which compresses poorly, as large as the scale of a 64 pixel square
---@param scale number
---@return love.ImageData
local function noiseAtScale(scale)
  local size = 64 * scale
  local imageData = love.image.newImageData(size, size)
  local random = love.math.newRandomGenerator(1)
  imageData:mapPixel(function()
    return random:random(), random:random(), random:random(), 1
  end)
  return imageData
end

local function aScreenshotIsSentAsItsPngInBase64()
  local png = assert(BugReport.takeScreenshot(noiseAtScale))
  local report = BugReport.collect("", nil, png)

  assert(love.data.decode("string", "base64", report.screenshot) == png:getString(), "The report should hold the PNG")
  local readable = BugReport.toReadableJson(report)
  assert(not readable:find(report.screenshot, 1, true), "The player should read the screenshot's size, not its base64")
  assert(readable:find('"screenshot":"PNG, ' .. math.ceil(png:getSize() / 1024) .. ' KB"', 1, true), readable)
end

local function aScreenshotTooLargeIsTakenSmaller()
  local maximumBytes = BugReport.SCREENSHOT_MAXIMUM_BYTES
  BugReport.SCREENSHOT_MAXIMUM_BYTES = noiseAtScale(0.5):encode("png"):getSize()
  local ok, png, imageData = pcall(BugReport.takeScreenshot, noiseAtScale)
  BugReport.SCREENSHOT_MAXIMUM_BYTES = maximumBytes
  assert(ok, png)

  assert(png and imageData and imageData:getWidth() == 32, "The screenshot should be taken at half the size")
end

local function aScreenshotTooLargeAtEveryScaleIsLeftOut()
  local maximumBytes = BugReport.SCREENSHOT_MAXIMUM_BYTES
  BugReport.SCREENSHOT_MAXIMUM_BYTES = 1
  local ok, png = pcall(BugReport.takeScreenshot, noiseAtScale)
  BugReport.SCREENSHOT_MAXIMUM_BYTES = maximumBytes
  assert(ok, png)

  assert(png == nil)
end

local function theReportHoldsWhatADeveloperNeeds()
  local match = createRunningVersusMatch()
  match:abort()
  -- a scene with a match, as a game scene is
  ---@class BugReportTestsGameScene : Scene
  ---@field name string
  ---@field match ClientMatch
  local scene = Scene({})
  scene.name = "GameBaseScene"
  scene.match = match
  local report = BugReport.collect("garbage fell twice", scene)

  assert(report.description == "garbage fell twice")
  assert(report.scene == "GameBaseScene")
  assert(report.engine_version and report.love_version and report.operating_system, "The report should say what the game ran on")
  assert(report.mods.characters, "The report should list the installed mods")
  assert(report.settings ~= config and report.settings.name == config.name, "The report should hold a copy of the settings")
  assert(type(report.log) == "string")
  assert(report.replay and report.replay.stacks, "The report should hold the replay")
  assert(json.decode(BugReport.toReadableJson(report)).description == "garbage fell twice", "The report should survive the trip to JSON")
  match:deinit()
end

local function aReplayTooLargeIsLeftOutAndSaysSo()
  local maximumBytes = BugReport.REPLAY_MAXIMUM_BYTES
  BugReport.REPLAY_MAXIMUM_BYTES = 10
  local match = createRunningVersusMatch()
  match:abort()
  GAME.lastFinishedMatchReplay = match.replay
  match:deinit()
  local ok, report = pcall(BugReport.collect, "", nil)
  BugReport.REPLAY_MAXIMUM_BYTES = maximumBytes
  assert(ok, report)

  assert(report.replay == nil, "A replay over the limit should not be sent")
  assert(report.replayLeftOut and report.replayLeftOut:find("over the limit", 1, true), "The report should say the replay was left out")
end

local function theReadableReportStartsWithTheDescription()
  local text = BugReport.toReadableJson({log = "x", description = "it broke", engine_version = "047"})
  assert(text:find("description", 1, true) < text:find("engine_version", 1, true), text)
  assert(text:find("engine_version", 1, true) < text:find("log", 1, true), text)
end

-- Opens a bug report about the scene and returns how many frames it read for its screenshot
---@param reportedScene table
---@return integer
local function framesReadOpeningABugReportAbout(reportedScene)
  local readFrame = BugReport.readFrame
  local framesRead = 0
  BugReport.readFrame = function()
    framesRead = framesRead + 1
  end
  local ok, err = pcall(function()
    return BugReportScene({reportedScene = reportedScene})
  end)
  BugReport.readFrame = readFrame
  assert(ok, err)
  return framesRead
end

-- the user id is on that screen, and whoever read it could play as the player
local function aBugReportAboutTheUserIdScreenTakesNoScreenshot()
  local userIdScreen = setmetatable({name = SetUserIdMenuScene.name}, {__index = SetUserIdMenuScene})
  assert(framesReadOpeningABugReportAbout(userIdScreen) == 0, "The screen with the user id should not be in the screenshot")
  assert(framesReadOpeningABugReportAbout({name = "MainMenuScene"}) > 0, "Another screen should be")
end

-- the save folder's path in the log has the player's name on the computer in it
local function theReportedLogHidesTheHomeFolder()
  local home = love.filesystem.getUserDirectory():gsub("/$", "")
  logger.warn("bugReportTests moved " .. home .. "/Library/old to " .. home .. "/Library/bugReportTests")

  local log = BugReport.collect("", nil).log
  assert(not log:find(home, 1, true), "The home folder should not be in the log")
  assert(log:find("bugReportTests moved ~/Library/old to ~/Library/bugReportTests", 1, true), "The paths should start with ~ instead")
end

-- the answer comes over plain TCP, so whatever arrives must not crash the game
local function anAnswerWithoutContentIsNotSaved()
  local answer = ServerMessages.sanitizeServerMessage({sender = "server", type = "bugReportResult"})
  assert(answer.bugReportResult.saved == false)
end

aShortLogIsKeptWhole()
aLongLogKeepsItsEndFromALineStart()
modsAreListedSorted()
aRunningMatchSendsTheReplayOfTheLastFinishedMatch()
aFinishedMatchSendsItsOwnReplay()
aScreenshotIsSentAsItsPngInBase64()
aScreenshotTooLargeIsTakenSmaller()
aScreenshotTooLargeAtEveryScaleIsLeftOut()
theReportHoldsWhatADeveloperNeeds()
aReplayTooLargeIsLeftOutAndSaysSo()
theReadableReportStartsWithTheDescription()
theLoginSecretIsNotInTheReportedLog()
theLoginSecretTheServerGivesANewPlayerIsNotInTheReportedLog()
aBugReportAboutTheUserIdScreenTakesNoScreenshot()
theReportedLogHidesTheHomeFolder()
anAnswerWithoutContentIsNotSaved()

GAME.lastFinishedMatchReplay = lastFinishedMatchReplayBeforeTheTests
