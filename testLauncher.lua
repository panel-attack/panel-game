---@diagnostic disable: duplicate-set-field
-- with love 12 you can pass the name of a lua file as an argument when starting love
-- this will cause that file to be used in place of main.lua
-- so by passing "./testLauncher.lua" as the first arg this becomes a testrunner that shares the game's conf.lua
-- Usage: 
--   love ./testLauncher.lua [debug] [test_name]
--   Examples:
--     love ./testLauncher.lua debug PuzzleSetIteratorTests
--     love ./testLauncher.lua PuzzleSetIteratorTests
--     love ./testLauncher.lua debug
DEBUG_ENABLED = true
if arg[2] == "debug" then
  require("client.src.developer")
end
local t = love.timer.getTime()
--jit.off()
print("jit version: " .. require("jit").version)
-- for luajit's built-in profiler to run, luajit with the version matching love's has to be installed
-- jit.version yields the timestamp of the commit that was used to build as its patch number
-- clone the luajit repo, checkout the commit belonging to the time stamp and compile and jit.p should "just work"
-- assuming it is in the lua path which on linux may require this next line to be used
--package.path = package.path .. ";/usr/local/share/luajit-2.1/?.lua"
--require("jit.p").start("vFi1m1", "profiling/jitProfile.log")

require("common.lib.mathExtensions")
local util = require("common.lib.util")
util.addToCPath("./common/lib/??")
util.addToCPath("./server/lib/??")
local logger = require("common.lib.logger")

-- Set log level based on debug argument
if arg[2] == "debug" then
  logger.setLogLevel(logger.levels.DEBUG)
else
  logger.setLogLevel(logger.levels.INFO)
end

require("client.src.globals")
local system = require("client.src.system")
local Game = require("client.src.Game")
local fileUtils = require("client.src.FileUtils")
local DebugSettings = require("client.src.debug.DebugSettings")
local Localization = require("client.src.localization")

---@class TestLauncherSettings
---@field debug DebugConfig
---@field languageCode string?

---@type TestLauncherSettings
local profileSettings = {debug = config.debug, languageCode = config.language_code}
local writeConfFile = write_conf_file

-- Puts the settings in the config, and lays the canvas out and writes texts by them, in a game already running, as when
-- panelAttackControl runs the tests, or the one love.load makes
---@param settings TestLauncherSettings
local function applySettings(settings)
  config.debug = settings.debug
  config.language_code = settings.languageCode
  DebugSettings.init()
  if GAME then
    GAME:resizeCanvasForDebugSetting()
    GAME:setLanguage(Localization:getCurrentLanguageCode())
  end
end

-- the tests run in English on the default debug settings whatever the profile saved, as a language or a setting like
-- canvasMatchesWindow changes what they find, and never write the profile's conf.json; _G, as panelAttackControl runs
-- this file with globals of its own
_G.write_conf_file = function() end
applySettings({debug = DebugSettings.getDefaultConfigValues(), languageCode = "EN"})

function love.load()
  -- this is necessary setup of globals while non-client tests still depend on client components
  GAME = Game()
  GAME:load()
  GAME.muteSound = true

  local cr = coroutine.create(GAME.setupRoutine)
  while coroutine.status(cr) ~= "dead" do
    local success, status = coroutine.resume(cr, GAME)
    if not success then
      GAME.crashTrace = debug.traceback(cr)
      error(status)
    end
  end
end

local allTests = {
  "common.tests.lib.JsonPrecisionTests",
  "common.tests.lib.JitSetupTests",
  "client.tests.CustomRunTests",
  "client.tests.AnimatorTests",
  "client.tests.AnimationLoaderTests",
  "client.tests.UpdatingImageTests",
  "client.tests.GameBaseStageBackgroundTests",
  "client.tests.NavigationStackTests",
  "client.tests.OverlayStackTests",
  "client.tests.SceneNameTests",
  "client.tests.SceneAnimationTests",
  "client.tests.TitleScreenTests",
  "client.tests.LanguageSelectSetupTests",
  "client.tests.DiscordCommunitySetupTests",
  "client.tests.MainMenuTests",
  "client.tests.SystemInfoTests",
  "client.tests.MenuBackgroundTests",
  "client.tests.SettingsPagesTests",
  "client.tests.SettingRowsTests",
  "client.tests.InputConfigMenuTests",
  "client.tests.TransitionTests",
  "client.tests.TextureAtlasTests",
  "client.tests.AnimationBakerTests",
  "common.tests.engine.PanelGenTests",
  "common.tests.engine.HealthTests",
  "common.tests.engine.GarbageQueueRollbackTests",
  "common.tests.engine.RollbackBufferTests",
  "common.tests.engine.ChainComboTallyTests",
  "common.tests.engine.StackTests",
  "common.tests.engine.ComboGarbageLinesTests",
  "common.tests.engine.AttackEngineAttackSentTests",
  "common.tests.engine.ReplayTests",
  "common.tests.engine.StackReplayTests",
  "common.tests.engine.GarbageQueueTests",
  "common.tests.engine.HealthSettingsTests",
  "common.tests.engine.ToppedOutRaiseTests",
  "common.tests.engine.StopTimeSettingsTests",
  "common.tests.engine.GarbageSentTests",
  "common.tests.engine.TeamMatchTests",
  "common.tests.engine.AttackTurnsTests",
  "common.tests.engine.GiveUpTests",
  "common.tests.engine.PuzzleTests",
  "common.tests.PuzzleHintHelperTests",
  "common.tests.engine.StackTouchReplayTests",
  "common.tests.engine.SimulatedStackRollbackTests",
  "common.tests.engine.StackRollbackReplayTests",
  -- disabled for testLauncher because it needs the client love callbacks
  --"common.tests.lib.InputTests",
  "common.tests.lib.JsonEncodingTests",
  "common.tests.lib.joystickManagerTests",
  "common.tests.lib.SignalTests",
  "common.tests.lib.tableUtilsTest",
  "common.tests.lib.utf8AdditionsTests",
  "common.tests.lib.playerNameTests",
  "common.tests.lib.utilTests",
  "common.tests.lib.TimeTests",
  "common.tests.network.NetworkProtocolTests",
  "common.tests.network.TouchDataEncodingTests",
  "common.tests.network.PingStatsTests",
  "common.tests.data.InputCompressionTests",
  "common.tests.data.GameModesTests",
  "common.tests.data.LeagueLadderTests",
  "common.tests.data.OnlinePlayerTests",
  "common.tests.data.ReplayV3Tests",
  "server.tests.LoginTests",
  "server.tests.LeaderboardTests",
  "server.tests.RoomTests",
  "server.tests.ServerMatchInputBroadcasterTests",
  "server.tests.BoostsTests",
  "server.tests.FreeForAllRoomTests",
  "server.tests.ServerTests",
  "server.tests.RealSocketPartialSendTest",
  "server.tests.ConnectionPingTests",
  "server.tests.ConnectionClosingTests",
  "server.tests.ServerPingTests",
  "server.tests.ServerRestartTests",
  "server.tests.ErrorReportTests",
  "client.tests.FileUtilsTests",
  "client.tests.SaveTests",
  "client.tests.GraphicsUtilTests",
  "client.tests.DebugSettingsTests",
  "client.tests.RendererSettingTests",
  "client.tests.RendererFallbackSetupTests",
  "client.tests.ReplayFileDropTests",
  "client.tests.DateFormatTests",
  "client.tests.ReplayDateGroupTests",
  "client.tests.ReplayLibraryTests",
  "client.tests.ReplayTextFormatterTests",
  "client.tests.ReplayBrowserTests",
  "client.tests.ReplayGameTests",
  "client.tests.SetUserIdMenuTests",
  "client.tests.SoundTestSceneTests",
  "client.tests.SceneMusicTests",
  "client.tests.CanvasSizeTests",
  "client.tests.ModLoaderTests",
  "client.tests.ModControllerTests",
  "client.tests.ModSettingsTests",
  "client.tests.ModFolderTreeTests",
  "client.tests.ModStatusTests",
  "client.tests.ModManagementTests",
  "client.tests.PanelStatusTests",
  "client.tests.PanelLoaderTests",
  "client.tests.QueueTests",
  "client.tests.PlayerStackRollbackTests",
  "client.tests.AnalyticsTests",
  "client.tests.PuzzleSetTests",
  "client.tests.PuzzleSetIteratorTests",
  "client.tests.PuzzleLibraryTests",
  "client.tests.PuzzleMenuTests",
  "client.tests.PuzzleGameTests",
  "client.tests.PuzzleEditorSceneTests",
  "client.tests.PuzzleEditorStackOverlayTests",
  "client.tests.LocalizationTests",
  "client.tests.ScoresTests",
  "client.tests.ChallengeRunTests",
  "client.tests.ChallengeModeSaveTests",
  "client.tests.ChallengeModeTests",
  "client.tests.ChallengeModeMenuTests",
  "client.tests.ChallengeModeRecapSceneTests",
  "client.tests.DifficultyPanelTests",
  "client.tests.StackSoundRecorderTests",
  "client.tests.MatchSoundCoordinatorTests",
  "client.tests.MenuTests",
  "client.tests.ButtonGroupTests",
  "client.tests.ButtonMenuItemTests",
  "client.tests.MenuCardTests",
  "client.tests.MenuPageTests",
  "client.tests.MenuPartsTests",
  "client.tests.MenuRowsTests",
  "client.tests.MenuSceneTests",
  "client.tests.TrainingMenuTests",
  "client.tests.GameBaseLeaveWarningTests",
  "client.tests.GameWatchedMatchTests",
  "client.tests.GameOverContinueTests",
  "client.tests.GamePausePressTests",
  "client.tests.graphics_PuzzleHierarchyDisplayTests",
  "client.tests.graphics_PuzzleGoalDisplayTests",
  "client.tests.ServerQueueTests",
  "client.tests.SoundGroupTests",
  "client.tests.CharacterSoundTests",
  "client.tests.SoundControllerTests",
  "client.tests.MusicTests",
  "client.tests.TcpClientTests",
  "client.tests.ThemeTests",
  "client.tests.MultibarTests",
  "client.tests.ModValidationSceneTests",
  "client.tests.ImageFilterTests",
  "client.tests.BundledArtTests",
  "client.tests.CanvasScaleTests",
  "client.tests.GameScaleTests",
  "client.tests.StackGraphicsTests",
  "client.tests.ClientMatchTests",
  "client.tests.TelegraphTests",
  "client.tests.MatchViewTests",
  "client.tests.StackGridLayoutTests",
  "client.tests.TeamWinTests",
  "client.tests.BugReportTests",
  "client.tests.BugReportReviewSceneTests",
  "client.tests.BugReportSceneTests",
  "client.tests.BugReportUploadTests",
  "client.tests.InputConfigurationTests",
  "client.tests.InputDeviceOverlayTests",
  "client.tests.JoystickInputTests",
  "client.tests.ImageContainerTests",
  "client.tests.ScrollContainerTests",
  "client.tests.TouchHandlerTests",
  "client.tests.InputFieldTests",
  "client.tests.PlayerSettingsTests",
  "client.tests.MatchSetupTests",
  "client.tests.MatchSetupSceneTests",
  "client.tests.PortraitGameSceneTests",
  "client.tests.SavedScoreTests",
  "client.tests.SetNameMenuTests",
  "client.tests.BattleRoomLifecycleTests",
  "client.tests.LocalRoomHostTests",
  "client.tests.NetClientTests",
  "client.tests.MatchServerConnectionTests",
  "client.tests.MatchResultsTests",
  "client.tests.FreeForAllRoomClientTests",
  "client.tests.LoginRoutineTests",
  "client.tests.NotificationCenterTests",
  "client.tests.ShortcutsTests",
  "client.tests.GameTests",
  "client.tests.ConnectionWarningTests",
  "client.tests.LobbyTests",
  "client.tests.OnlineLeaderboardTests",
  "client.tests.InputSourceTests",
  "client.tests.UIElementFocusTests",
  "client.tests.ClipTests",
  "client.tests.LayoutSolverTests",
  "client.tests.MenuSwitchTests",
  "client.tests.ModMenuItemTests",
  "client.tests.MenuSliderTests",
  "client.tests.MenuButtonGroupTests",
  "client.tests.PopupPickerTests",
  "client.tests.KeyBindingMenuItemTests",
  "client.tests.ButtonRowMenuItemTests",
  "client.tests.FieldMenuItemTests",
  "client.tests.LabelTests",
  "client.tests.UIElementLayoutTests",
  "client.tests.ContainerLayoutTests",
  "client.tests.UIElementOnScreenTests",
  "client.tests.UIStyleTests",
}

-- Check for specific test name argument
local testFilter = nil
if arg[2] == "debug" and arg[3] then
  testFilter = arg[3]
elseif arg[2] and arg[2] ~= "debug" then
  testFilter = arg[2]
end

local tests = {}
if testFilter then
  -- Filter tests to only run the specified test
  for _, testName in ipairs(allTests) do
    if string.find(testName, testFilter) then
      table.insert(tests, testName)
    end
  end
  if #tests == 0 then
    logger.error("No tests found matching filter: " .. testFilter)
    os.exit(1)
  else
    logger.info("Running " .. #tests .. " test(s) matching filter: " .. testFilter)
  end
else
  tests = allTests
end

local updateCount = 0
local testsFailed = false

function love.update(dt)
  if tests[updateCount] then
    logger.info("running test file " .. tests[updateCount])
    local success, err = true, nil
    if lldebugger then
      require(tests[updateCount])
    else
      success, err = pcall(require, tests[updateCount])
    end
    if not success then
      if err and string.find(err, "module.*not found") then
        logger.error("Test file does not exist: " .. tests[updateCount] .. " - " .. tostring(err))
        logger.error("Make sure the test file exists at the correct path and is properly named")
      else
        logger.error("Test failed: " .. tests[updateCount] .. " - " .. tostring(err))
      end
      testsFailed = true
    end
  end
  updateCount = updateCount + 1
end

-- the drawing somehow doesn't really work because the update does not wait for the require to finish?
function love.draw()
  local width, height = love.window.getMode()
  if tests[updateCount + 1] then
    love.graphics.printf("Running " .. tests[updateCount + 1], 0, height / 2, width, "center")
  elseif updateCount > #tests then
    love.graphics.printf("All tests completed", 0, height / 2, width, "center")
    love.event.quit()
  end
end

function love.quit()
  applySettings(profileSettings)
  _G.write_conf_file = writeConfFile
  logger.info("Tests completed in " .. love.timer.getTime() - t .. "s seconds")
  love.filesystem.write("test.log", tostring(logger.messageBuffer))
  
  if testsFailed then
    logger.error("Tests failed!")
    os.exit(1)
  else
    logger.info("All tests passed!")
    os.exit(0)
  end
end

local love_errorhandler = love.errorhandler
function love.errorhandler(msg)
  logger.error(msg)
  testsFailed = true
  pcall(love.filesystem.write, "test-crash.log", tostring(logger.messageBuffer))
  if lldebugger then
    error(msg, 2)
  else
    local crashInfo = fileUtils.exists("test-crash.log")
    if crashInfo and system.supportsFileBrowserOpen() then
      local sep = package.config:sub(1, 1)
      love.system.openURL("file://"..love.filesystem.getRealDirectory("test-crash.log") .. sep .. "test-crash.log")
    end
    return love_errorhandler(msg)
  end
end
