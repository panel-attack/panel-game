local MainMenuScene = require("client.src.scenes.MainMenuScene")
local MenuScene = require("client.src.scenes.MenuScene")
local Scene = require("client.src.scenes.Scene")
local CharacterSelect2pScene = require("client.src.scenes.CharacterSelect2pScene")
local BattleRoom = require("client.src.BattleRoom")
local Player = require("client.src.Player")
local GameModes = require("common.data.GameModes")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SceneRecorder = require("client.tests.SceneRecorder")
local TrackRecorder = require("client.tests.TrackRecorder")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual
local playingTrack = TrackRecorder.playingTrack

-- Runs the test on Home, on a navigation stack of its own, with stand-in tracks for the labels
---@param labels MusicLabel[]
---@param testFunction fun(stack: NavigationStack, tracks: TrackRecording)
local function onHome(labels, testFunction)
  TrackRecorder.run(labels, function(tracks)
    SceneRecorder.runOnStack(MainMenuScene(), function(_, stack)
      testFunction(stack, tracks)
    end)
  end)
end

-- Returns a scene playing the music, standing in for a scene with logic of its own
---@param music SceneMusic
---@return Scene
local function createSceneWith(music)
  ---@class MusicTestScene : Scene
  local scene = Scene({})
  scene.name = "MusicTestScene"
  scene.music = music
  return scene
end

---@param stack NavigationStack
local function pop(stack)
  stack:pop()
  SceneRecorder.settle()
end

-- Settings plays main again after the music test stopped it
local function testAudioPlaysMainAfterTheMusicTest()
  onHome({"main"}, function(stack)
    SceneRecorder.openRowTitled(stack, "menu_settings")
    SceneRecorder.openRowTitled(stack, "op_audio")
    SceneRecorder.openRowTitled(stack, "mm_music_test")
    assertEqual(playingTrack(), nil, "The track playing on the music test")
    pop(stack)
    assertEqual(playingTrack(), "main", "The track playing on Audio after the music test")
  end)
  logger.trace("passed test testAudioPlaysMainAfterTheMusicTest")
end

-- Character select plays select_screen where the theme has it, and Single Player main again after it
local function testSinglePlayerPlaysMainAfterCharacterSelect()
  local room = BattleRoom(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), nil, true)
  room.spectating = true
  room:addPlayer(Player("Player1", -1, false))
  room:addPlayer(Player("Player2", -2, false))
  onHome({"main", "select_screen"}, function(stack)
    SceneRecorder.openRowTitled(stack, "menu_single_player")
    stack:push(CharacterSelect2pScene({battleRoom = room}))
    SceneRecorder.settle()
    assertEqual(playingTrack(), "select_screen", "The track playing on character select")
    pop(stack)
    assertEqual(playingTrack(), "main", "The track playing on Single Player after character select")
  end)
  room:shutdown()
  logger.trace("passed test testSinglePlayerPlaysMainAfterCharacterSelect")
end

-- A scene naming a label the theme has no track for plays the next label it names
local function testTheFirstLabelTheThemeHasPlays()
  onHome({"main"}, function(stack)
    stack:push(createSceneWith({"select_screen", "main"}))
    assertEqual(playingTrack(), "main", "The track playing on a theme without select_screen")
  end)
  logger.trace("passed test testTheFirstLabelTheThemeHasPlays")
end

-- Turning menu music off on Audio stops the music, and on again plays it
local function testTurningMenuMusicOffOnAudioStopsIt()
  onHome({"main"}, function(stack)
    SceneRecorder.openRowTitled(stack, "menu_settings")
    SceneRecorder.openRowTitled(stack, "op_audio")
    local audio = stack:getActiveScene()
    local menuRows = SceneRecorder.getMenuRows(audio)
    for i, row in ipairs(menuRows.shownRows) do
      if row.title == "op_menu_music" then
        menuRows.menu:setSelectedIndex(i)
      end
    end
    TestInput.dispatchToScene(audio, UIKeyPress.SELECT)
    assertEqual(config.enableMenuMusic, false, "Menu music after a select on its row")
    assertEqual(playingTrack(), nil, "The track playing with menu music off")
    TestInput.dispatchToScene(audio, UIKeyPress.SELECT)
    assertEqual(playingTrack(), "main", "The track playing with menu music on again")
  end)
  logger.trace("passed test testTurningMenuMusicOffOnAudioStopsIt")
end

-- Walking into menus and back out keeps the track that was playing going, never starting it again
local function testWalkingMenusNeverRestartsTheTrack()
  onHome({"main"}, function(stack, tracks)
    SceneRecorder.openRowTitled(stack, "menu_settings")
    SceneRecorder.openRowTitled(stack, "op_audio")
    pop(stack)
    SceneRecorder.openRowTitled(stack, "menu_profile")
    pop(stack)
    pop(stack)
    SceneRecorder.openRowTitled(stack, "menu_single_player")
    pop(stack)
    assertEqual(table.concat(tracks.events, ", "), "start main", "What the tracks did")
  end)
  logger.trace("passed test testWalkingMenusNeverRestartsTheTrack")
end

-- A scene inheriting its music plays what the nearest scene below it that names its own plays, worked out each time it is shown:
-- a scene playing none below it silences it
local function testInheritingPlaysTheMusicOfTheNearestSceneNamingItsOwn()
  onHome({"main", "select_screen"}, function(stack)
    local selectScreen = createSceneWith({"select_screen"})
    stack:push(selectScreen)
    stack:push(MenuScene(selectScreen, {title = "first", rows = {}}))
    stack:push(MenuScene(selectScreen, {title = "second", rows = {}}))
    assertEqual(playingTrack(), "select_screen", "The track playing two menus above a scene playing select_screen")
    stack:push(createSceneWith("none"))
    assertEqual(playingTrack(), nil, "The track playing on a scene playing none")
    stack:push(createSceneWith("inherit"))
    assertEqual(playingTrack(), nil, "The track playing above a scene playing none")
    pop(stack)
    pop(stack)
    assertEqual(playingTrack(), "select_screen", "The track playing on the menu again")
  end)
  logger.trace("passed test testInheritingPlaysTheMusicOfTheNearestSceneNamingItsOwn")
end

logger.info("running SceneMusicTests")
testAudioPlaysMainAfterTheMusicTest()
testSinglePlayerPlaysMainAfterCharacterSelect()
testTheFirstLabelTheThemeHasPlays()
testTurningMenuMusicOffOnAudioStopsIt()
testWalkingMenusNeverRestartsTheTrack()
testInheritingPlaysTheMusicOfTheNearestSceneNamingItsOwn()
