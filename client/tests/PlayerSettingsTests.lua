local Player = require("client.src.Player")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local CharacterSelectScene = require("client.src.scenes.CharacterSelectScene")
local BattleRoom = require("client.src.BattleRoom")
local CharacterSelectVsSelfScene = require("client.src.scenes.CharacterSelectVsSelfScene")
local EndlessMenuScene = require("client.src.scenes.EndlessMenuScene")
local TimeAttackMenuScene = require("client.src.scenes.TimeAttackMenuScene")
local TestEndlessSettings = require("client.tests.TestEndlessSettings")
local TestScreen = require("client.tests.TestScreen")

local function testDifficultyCarouselShouldNotMutatePlayerOnCreation()

  local player = Player("TestPlayer", 1, true)

  local gameMode = GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS)
  local battleRoom = BattleRoom(gameMode)
  battleRoom:addPlayer(player)

  local characterSelect = CharacterSelectScene({battleRoom = battleRoom})
  
  local originalLevel = player.settings.level
  local originalDifficulty = player.settings.difficulty
  local originalStyle = player.settings.style
  local originalGarbageHover = player.settings.levelData.frameConstants.GARBAGE_HOVER
  local originalColorCount = player.settings.levelData.colors

  local _ = characterSelect:createDifficultyCarousel(player)

  assert(player.settings.level == originalLevel, "createDifficultyCarousel should not change level, but changed from " .. originalLevel .. " to " .. player.settings.level)
  assert(player.settings.difficulty == originalDifficulty, "createDifficultyCarousel should not change difficulty, but changed from " .. tostring(originalDifficulty) .. " to " .. tostring(player.settings.difficulty))
  assert(player.settings.style == originalStyle, "createDifficultyCarousel should not change style, but changed from " .. originalStyle .. " to " .. player.settings.style)
  assert(player.settings.levelData.frameConstants.GARBAGE_HOVER == originalGarbageHover, "createDifficultyCarousel should not change GARBAGE_HOVER, but changed from " .. tostring(originalGarbageHover) .. " to " .. tostring(player.settings.levelData.frameConstants.GARBAGE_HOVER))
  assert(player.settings.levelData.colors == originalColorCount, "createDifficultyCarousel should not change color count, but changed from " .. originalColorCount .. " to " .. player.settings.levelData.colors)

  battleRoom:shutdown()
end

testDifficultyCarouselShouldNotMutatePlayerOnCreation()

local function testEndlessModeClassicDifficulty1SetsCorrectSettings()

  local gameMode = GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS)
  local battleRoom = BattleRoom.createLocalFromGameMode(gameMode, nil, false)

  assert(battleRoom ~= nil, "BattleRoom should be created successfully")
  assert(#battleRoom.players == 1, "BattleRoom should have exactly 1 player")

  local battleRoomPlayer = battleRoom.players[1]

  battleRoomPlayer:setLevelData(LevelPresets.getClassicEndless(1))

  assert(battleRoomPlayer.settings.levelData.colors == 5,
    "Endless mode with classic difficulty 1 should have 5 colors, but got " ..
    tostring(battleRoomPlayer.settings.levelData.colors))

  assert(battleRoomPlayer.settings.levelData.adjacentDenialFrequency == 0,
    "Endless mode with classic difficulty 1 should have adjacent denial frequency of 0, but got " ..
    tostring(battleRoomPlayer.settings.levelData.adjacentDenialFrequency))

  battleRoom:shutdown()
end

testEndlessModeClassicDifficulty1SetsCorrectSettings()

local function testVsSelfChangesEndlessClassicSettingsToModern()
  -- First create an endless battle room with classic difficulty 1
  local gameMode = GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS)
  local endlessBattleRoom = BattleRoom.createLocalFromGameMode(gameMode, nil, false)

  assert(endlessBattleRoom ~= nil, "Endless BattleRoom should be created successfully")

  local endlessPlayer = endlessBattleRoom.players[1]

  -- Set to classic difficulty 1 (simulating what happens in endless mode)
  endlessPlayer:setLevelData(LevelPresets.getClassicEndless(1))

  -- Verify endless settings
  assert(endlessPlayer.settings.levelData.colors == 5,
    "Player should have 5 colors before vs self")
  assert(endlessPlayer.settings.levelData.adjacentDenialFrequency == 0,
    "Player should have adjacent denial frequency of 0 before vs self")

  endlessBattleRoom:shutdown()

  -- Now create a vs self battle room which should change settings to modern
  local vsSelfGameMode = GameModes.getPreset(GameModes.IDs.ONE_PLAYER_VS_SELF)
  local vsSelfBattleRoom = BattleRoom.createLocalFromGameMode(vsSelfGameMode, nil, false)

  assert(vsSelfBattleRoom ~= nil, "Vs self BattleRoom should be created successfully")

  local vsSelfPlayer = vsSelfBattleRoom.players[1]
  vsSelfPlayer:setLevelData(LevelPresets.getModern(10))

  assert(vsSelfPlayer.settings.levelData.frameConstants.GARBAGE_HOVER ~= nil,
    "Modern style should have GARBAGE_HOVER set")

  -- Modern levels have 6 colors (not 5 like endless classic difficulty 1)
  assert(vsSelfPlayer.settings.levelData.colors == 6,
    "Vs self should change color count to 6 (modern default), but got " ..
    tostring(vsSelfPlayer.settings.levelData.colors))

  -- Modern levels have non-zero adjacent denial frequency
  assert(vsSelfPlayer.settings.levelData.adjacentDenialFrequency > 0,
    "Vs self should have adjacent denial frequency > 0 (modern default), but got " ..
    tostring(vsSelfPlayer.settings.levelData.adjacentDenialFrequency))

  vsSelfBattleRoom:shutdown()
end

testVsSelfChangesEndlessClassicSettingsToModern()

-- Opens the scene as its mode's menu does, runs the test and leaves the mode
---@param gameModeId string
---@param sceneClass table
---@param test fun(scene: CharacterSelectScene)?
local function openMode(gameModeId, sceneClass, test)
  local battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(gameModeId))
  assert(battleRoom, "the battle room is set up")
  local scene = TestScreen.layOutScene(sceneClass({battleRoom = battleRoom}))
  if test then
    test(scene)
  end
  battleRoom:shutdown()
end

---@param style Styles
---@return fun(scene: CharacterSelectScene)
local function assertOpensIn(style)
  return function(scene)
    local settings = scene.players[1].settings
    local preset = LevelPresets.getStyleAndPreset(settings.levelData)
    assert(settings.style == style and preset and preset.style == style, scene.name .. " opens in the style picked in it")
    assert((scene.ui.levelSelection.parent ~= nil) == (style == GameModes.Styles.MODERN),
           scene.name .. " shows the selections of its style")
  end
end

---@param endlessLevel integer? nil for Classic
---@param style Styles
local function testVsSelfLeavesTheEndlessStyleAlone(endlessLevel, style)
  TestEndlessSettings.with(endlessLevel, function()
    openMode(GameModes.IDs.ONE_PLAYER_VS_SELF, CharacterSelectVsSelfScene, function(scene)
      assert(scene.players[1].settings.style == GameModes.Styles.MODERN, "Vs Self is played modern")
    end)
    TestEndlessSettings.assertSaved(endlessLevel, "after Vs Self")
    openMode(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessMenuScene, assertOpensIn(style))
    openMode(GameModes.IDs.ONE_PLAYER_VS_SELF, CharacterSelectVsSelfScene)
    openMode(GameModes.IDs.ONE_PLAYER_TIME_ATTACK, TimeAttackMenuScene, assertOpensIn(style))
    TestEndlessSettings.assertSaved(endlessLevel, "after Endless and Time Attack")
  end)
end

testVsSelfLeavesTheEndlessStyleAlone(nil, GameModes.Styles.CLASSIC)
testVsSelfLeavesTheEndlessStyleAlone(5, GameModes.Styles.MODERN)

---@param gameModeId string
---@param sceneClass table
local function testTheStyleToggleIsSaved(gameModeId, sceneClass)
  TestEndlessSettings.with(nil, function()
    openMode(gameModeId, sceneClass, function(scene)
      local styleSelector = scene.ui.styleSelection.selectors[scene.players[1]]
      styleSelector:setValue(true)
      TestEndlessSettings.assertSaved(5, "once Modern is picked")
      styleSelector:setValue(false)
      TestEndlessSettings.assertSaved(nil, "once Classic is picked")
    end)
  end)
end

testTheStyleToggleIsSaved(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessMenuScene)
testTheStyleToggleIsSaved(GameModes.IDs.ONE_PLAYER_TIME_ATTACK, TimeAttackMenuScene)

local function testAModernReplayGivesItsPlayerTheLevelsData()
  local player = Player.createFromReplayMetadata({name = "Rattles", publicId = 1, stackIndex = 1, wins = 0, level = 8})
  local preset = LevelPresets.getStyleAndPreset(player.settings.levelData)
  assert(preset and preset.level == 8, "the level data should be level 8's, not level " .. tostring(preset and preset.level) .. "'s")
end

testAModernReplayGivesItsPlayerTheLevelsData()
