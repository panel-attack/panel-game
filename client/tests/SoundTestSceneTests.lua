local SoundTestScene = require("client.src.scenes.SoundTestScene")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")
local consts = require("common.engine.consts")

local assertEqual = TestUtils.assertEqual

---@class SoundTestRecording : SceneRecording
---@field music string[] what the sound test asked of the music in order: "play" or "stop"
---@field audioStops integer how many times every playing sound was stopped
---@field played any[] the sources of the sounds played

-- Runs the test on a new sound test without touching the music, the sounds or the navigation stack
---@param testFunction fun(soundTest: SoundTestScene, recording: SoundTestRecording)
local function withSoundTest(testFunction)
  local playMusic = SoundController.playMusic
  local stopMusic = SoundController.stopMusic
  local audioStop = love.audio.stop
  local audioPlay = love.audio.play
  local ok, err = pcall(SceneRecorder.run, function(sceneRecording)
    local recording = sceneRecording --[[@as SoundTestRecording]]
    recording.music = {}
    recording.audioStops = 0
    recording.played = {}
    SoundController.playMusic = function()
      recording.music[#recording.music + 1] = "play"
    end
    SoundController.stopMusic = function()
      recording.music[#recording.music + 1] = "stop"
    end
    love.audio.stop = function()
      recording.audioStops = recording.audioStops + 1
    end
    love.audio.play = function(source)
      recording.played[#recording.played + 1] = source
    end
    testFunction(SceneRecorder.show(SoundTestScene()), recording)
  end)
  SoundController.playMusic = playMusic
  SoundController.stopMusic = stopMusic
  love.audio.stop = audioStop
  love.audio.play = audioPlay
  assert(ok, err)
end

---@param soundTest SoundTestScene
---@param index integer
---@return MenuItem
local function rowOf(soundTest, index)
  return soundTest.page.menu.menuItems[index]
end

local function testTheRowsPickWhatToHearAndPlayIt()
  withSoundTest(function(soundTest)
    local titles = {"character", "stage", "op_music_type", "Background", "op_music_sfx", "op_music_play"}
    assertEqual(#soundTest.page.menu.menuItems, #titles, "The rows")
    for i, title in ipairs(titles) do
      assertEqual(rowOf(soundTest, i).title.text, title, "The title of row " .. i)
    end
    local musicType = rowOf(soundTest, 3) --[[@as ButtonGroupMenuItem]]
    local background = rowOf(soundTest, 4) --[[@as ButtonGroupMenuItem]]
    assertEqual(musicType.buttonGroup.value, "normal_music", "The music type it starts on")
    assertEqual(background.buttonGroup.value, "", "The background music it starts on, none")
  end)
  logger.trace("passed test testTheRowsPickWhatToHearAndPlayIt")
end

-- The music test opened from the main menu's Settings > Audio names them in its top bar, and its back arrow returns to Audio
local function testTheTopBarNamesItInSettingsAudio()
  SceneRecorder.runOnStack(MainMenuScene(), function(recording)
    local stack = recording.stack --[[@as NavigationStack]]
    SceneRecorder.openRowTitled(stack, "menu_settings")
    SceneRecorder.openRowTitled(stack, "op_audio")
    local audio = stack:getActiveScene()
    SceneRecorder.openRowTitled(stack, "mm_music_test")
    local soundTest = stack:getActiveScene() --[[@as SoundTestScene]]
    assertEqual(soundTest.name, "SoundTestScene", "The scene Music test opens")
    local topBar = soundTest.page.topBar
    assertEqual(topBar.crumb.text, loc("menu_settings") .. "  ›  " .. loc("op_audio") .. "  ›", "The crumb")
    assertEqual(topBar.heading.text, loc("mm_music_test"), "The heading")
    topBar.backButton:onClick()
    assert(stack:getActiveScene() == audio, "the back arrow returns to Audio")
  end)
  logger.trace("passed test testTheTopBarNamesItInSettingsAudio")
end

-- Opening the music test stops the menu's music, so only what is tested is heard, and draws nothing, as it happens during an
-- update, where anything drawn is cleared before the frame is shown
local function testOpeningStopsTheMusicAndDrawsNothing()
  local print, printf = GraphicsUtil.print, GraphicsUtil.printf
  local drawn = 0
  GraphicsUtil.print = function()
    drawn = drawn + 1
  end
  GraphicsUtil.printf = GraphicsUtil.print
  local ok, err = pcall(withSoundTest, function(_, recording)
    assertEqual(recording.music[1], "stop", "What opening asked of the music")
  end)
  GraphicsUtil.print, GraphicsUtil.printf = print, printf
  assert(ok, err)
  assertEqual(drawn, 0, "The texts opening drew")
  logger.trace("passed test testOpeningStopsTheMusicAndDrawsNothing")
end

local function testBackStopsEverySoundAndLeaves()
  withSoundTest(function(soundTest, recording)
    recording.music = {}
    TestInput.dispatchToScene(soundTest, UIKeyPress.BACK)
    assertEqual(recording.music[1], "stop", "What back asked of the music")
    assertEqual(recording.audioStops, 1, "The times back stopped every sound")
    assertEqual(recording.pops, 1, "The times back left")
  end)
  logger.trace("passed test testBackStopsEverySoundAndLeaves")
end

-- Picking another character lists its sounds in the same row, starting on the first
local function testPickingACharacterListsItsSoundsInTheSameRow()
  withSoundTest(function(soundTest, recording)
    local characterRow = rowOf(soundTest, 1) --[[@as PopupPickerMenuItem]]
    assert(#characterRow.picker.values >= 2, "there are characters to step between")
    local sfxRow = rowOf(soundTest, 5) --[[@as PopupPickerMenuItem]]
    characterRow.picker:choose(2)
    assert(rowOf(soundTest, 5) == sfxRow, "the sound row stays")
    local files = SoundTestScene.getCharacterSfxFiles(soundTest.characterId)
    assertEqual(#sfxRow.picker.values, #files, "The sounds the row lists")
    assertEqual(sfxRow.picker.value, files[1], "The sound the row is on")
    assertEqual(recording.sounds[1], "move", "The sound picking played")
  end)
  logger.trace("passed test testPickingACharacterListsItsSoundsInTheSameRow")
end

-- Returns the ids of the mods in use, in the player's order, without the random mod
---@param ids string[]
---@param modsInUse table<string, table>
---@param randomId string
---@return string
local function idsInUseWithoutRandom(ids, modsInUse, randomId)
  local inUse = {}
  for _, id in ipairs(ids) do
    if modsInUse[id] and id ~= randomId then
      inUse[#inUse + 1] = id
    end
  end
  return table.concat(inUse, ",")
end

local function testTheRowsListTheCharactersAndStagesInUseInOrderWithoutRandom()
  withSoundTest(function(soundTest)
    local characterRow = rowOf(soundTest, 1) --[[@as PopupPickerMenuItem]]
    local stageRow = rowOf(soundTest, 2) --[[@as PopupPickerMenuItem]]
    assertEqual(table.concat(characterRow.picker.values, ","),
                idsInUseWithoutRandom(characterIds, characters, consts.RANDOM_CHARACTER_SPECIAL_VALUE), "The characters listed")
    assertEqual(table.concat(stageRow.picker.values, ","), idsInUseWithoutRandom(stageIds, stages, consts.RANDOM_STAGE_SPECIAL_VALUE),
                "The stages listed")
  end)
  logger.trace("passed test testTheRowsListTheCharactersAndStagesInUseInOrderWithoutRandom")
end

-- A refreshed screen, as on a language change, shows what was picked and the picked character's sounds
local function testARefreshedScreenShowsWhatWasPicked()
  withSoundTest(function(soundTest)
    local characterRow = rowOf(soundTest, 1) --[[@as PopupPickerMenuItem]]
    characterRow.picker:choose(2)
    local sfxRow = rowOf(soundTest, 5) --[[@as PopupPickerMenuItem]]
    sfxRow.picker:choose(2)
    local sfx = sfxRow.picker.value
    soundTest.page:refresh()
    assertEqual((rowOf(soundTest, 1) --[[@as PopupPickerMenuItem]]).picker.value, soundTest.characterId, "The character shown")
    local refreshedSfxRow = rowOf(soundTest, 5) --[[@as PopupPickerMenuItem]]
    assertEqual(#refreshedSfxRow.picker.values, #SoundTestScene.getCharacterSfxFiles(soundTest.characterId), "The sounds listed")
    assertEqual(refreshedSfxRow.picker.value, sfx, "The sound shown")
  end)
  logger.trace("passed test testARefreshedScreenShowsWhatWasPicked")
end

local function testTheBackgroundPlaysTheMusicPickedAndOffStopsIt()
  withSoundTest(function(soundTest, recording)
    local musicType = (rowOf(soundTest, 3) --[[@as ButtonGroupMenuItem]]).buttonGroup
    local background = (rowOf(soundTest, 4) --[[@as ButtonGroupMenuItem]]).buttonGroup
    recording.music = {}
    musicType:choose(2)
    musicType:choose(1)
    assertEqual(#recording.music, 0, "What the music type asked of the music while the background is off")
    background:choose(2)
    assertEqual(soundTest.backgroundMusic, "character", "The background music")
    assertEqual(#recording.music, 1, "The times picking the character's music asked something of the music")
    musicType:choose(2)
    assertEqual(soundTest.musicType, "danger_music", "The music type")
    assertEqual(#recording.music, 2, "The times the music type asked something of the music while the background is on")
    background:choose(3)
    assertEqual(soundTest.backgroundMusic, "stage", "The background music")
    assertEqual(#recording.music, 3, "The times picking the stage's music asked something of the music")
    background:choose(1)
    assertEqual(recording.music[4], "stop", "What turning the background off asked of the music")
  end)
  logger.trace("passed test testTheBackgroundPlaysTheMusicPickedAndOffStopsIt")
end

-- Picking a choice plays the move sound alone, no validation sound over the music it starts
local function testChoosingAMusicTypePlaysOnlyTheMoveSound()
  withSoundTest(function(soundTest, recording)
    local musicType = (rowOf(soundTest, 3) --[[@as ButtonGroupMenuItem]]).buttonGroup
    musicType.buttons[2]:onClick(nil, 0)
    assertEqual(musicType.value, "danger_music", "The music type")
    assertEqual(table.concat(recording.sounds, ","), "move", "The sounds picking played")
  end)
  logger.trace("passed test testChoosingAMusicTypePlaysOnlyTheMoveSound")
end

local function testPlayPlaysThePickedSound()
  withSoundTest(function(soundTest, recording)
    local newSource = love.audio.newSource
    love.audio.newSource = function(path)
      return path
    end
    local ok, err = pcall(function()
      rowOf(soundTest, 6):activate(TestInput.playerSource())
    end)
    love.audio.newSource = newSource
    assert(ok, err)
    local sfx = (rowOf(soundTest, 5) --[[@as PopupPickerMenuItem]]).picker.value
    if sfx then
      assertEqual(recording.played[1], characters[soundTest.characterId].path .. "/" .. sfx, "The sound played")
    else
      assertEqual(#recording.played, 0, "The sounds a character without sounds played")
    end
  end)
  logger.trace("passed test testPlayPlaysThePickedSound")
end

local function testTheSoundTestLeavesTheThemesValidationSoundAlone()
  local menuValidate = GAME.theme.sounds.menu_validate
  withSoundTest(function()
    assert(GAME.theme.sounds.menu_validate == menuValidate, "the theme keeps its validation sound")
  end)
  logger.trace("passed test testTheSoundTestLeavesTheThemesValidationSoundAlone")
end

local function testTheMenuBackgroundIsUnderTheRows()
  withSoundTest(function(soundTest)
    assert(soundTest.showsMenuBackground, "the music test shows the menu background")
  end)
  logger.trace("passed test testTheMenuBackgroundIsUnderTheRows")
end

logger.info("running SoundTestSceneTests")
testTheRowsPickWhatToHearAndPlayIt()
testTheTopBarNamesItInSettingsAudio()
testOpeningStopsTheMusicAndDrawsNothing()
testBackStopsEverySoundAndLeaves()
testPickingACharacterListsItsSoundsInTheSameRow()
testTheRowsListTheCharactersAndStagesInUseInOrderWithoutRandom()
testARefreshedScreenShowsWhatWasPicked()
testTheBackgroundPlaysTheMusicPickedAndOffStopsIt()
testChoosingAMusicTypePlaysOnlyTheMoveSound()
testPlayPlaysThePickedSound()
testTheSoundTestLeavesTheThemesValidationSoundAlone()
testTheMenuBackgroundIsUnderTheRows()
