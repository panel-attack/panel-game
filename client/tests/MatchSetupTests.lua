local Player = require("client.src.Player")
local MatchSetup = require("client.src.MatchSetup")
local BattleRoom = require("client.src.BattleRoom")
local ChallengeMode = require("client.src.ChallengeMode")
local ChallengeModeSave = require("client.src.ChallengeModeSave")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local logger = require("common.lib.logger")

local CLASSIC, MODERN = GameModes.Styles.CLASSIC, GameModes.Styles.MODERN

-- Asserts which settings a local player of the mode picks from, in order
---@param modeId string
---@param isOnline boolean
---@param style Styles
---@param expected string the names separated by spaces
---@param playerCount integer? 1 if nil
local function assertSettings(modeId, isOnline, style, expected, playerCount)
  local mode = GameModes.getPreset(modeId)
  if playerCount then
    mode = GameModes.createFreeForAll(playerCount)
  end
  local room = BattleRoom(mode, nil, isOnline)
  local player = Player("Player1", -1, true)
  room:addPlayer(player)
  for i = 2, playerCount or 1 do
    room:addPlayer(Player("Player" .. i, -i, true))
  end
  player:setStyle(style)
  local names = table.concat(MatchSetup.getForMode(room.mode):listSettings(room, player), " ")
  room:shutdown()
  assert(names == expected, modeId .. " offers " .. names .. " instead of " .. expected)
end

-- An open room has one level for everyone
local function testAnOpenRoomOffersNoLevel()
  local settings = {level = 5, levelData = LevelPresets.getModern(5), characterId = visibleCharacters[1]}
  local room = BattleRoom.createFromServerMessage({
    roomNumber = 1, gameMode = GameModes.getJSONData(GameModes.createFreeForAll(2)), ranked = false, isOpen = true,
    hasTaunts = false, isLevelChosen = false, isSpectating = false, isMatchRunning = false,
    players = {{name = GAME.localPlayer.name, publicId = GAME.localPlayer.publicId, playerNumber = 1, winCount = 0, settings = settings}},
  })
  local setup = MatchSetup.getForMode(room.mode)
  local names = table.concat(setup:listSettings(room, room.players[1]), " ")
  local title = setup:getTitle(room)
  room:shutdown()
  assert(names == "character stage panels input ready", "the free for all room offers " .. names)
  assert(title == loc("rp_mode_free_for_all"), "the room is called " .. title)
  logger.trace("passed test testAnOpenRoomOffersNoLevel")
end

local function testEachModeOffersItsSettings()
  local ids = GameModes.IDs
  local level = "character stage panels level input ready"
  assertSettings(ids.TWO_PLAYER_VS, false, MODERN, level)
  assertSettings(ids.FREE_FOR_ALL, false, MODERN, "character stage panels level team healthBoost attackBoost input ready", 3)
  assertSettings(ids.TWO_PLAYER_VS, true, MODERN, "character stage panels level ranked input ready")
  assertSettings(ids.TWO_PLAYER_TIME_ATTACK, true, MODERN, "character stage panels level ranked input ready")
  assertSettings(ids.ONE_PLAYER_VS_SELF, false, MODERN, level)
  assertSettings(ids.ONE_PLAYER_TRAINING, false, MODERN, level)
  for _, id in ipairs({ids.ONE_PLAYER_ENDLESS, ids.ONE_PLAYER_TIME_ATTACK}) do
    assertSettings(id, false, MODERN, "character stage panels style level input ready")
    assertSettings(id, false, CLASSIC, "character stage panels style speed difficulty input ready")
  end
  logger.trace("passed test testEachModeOffersItsSettings")
end

-- Puzzles are picked in a menu of their own
local function testEveryModeButPuzzlesHasASetup()
  for _, id in pairs(GameModes.IDs) do
    if id ~= GameModes.IDs.ONE_PLAYER_PUZZLE then
      local title = MatchSetup.getForMode(GameModes.getPreset(id)).title
      assert(loc(title) ~= title, id .. "'s title " .. title .. " is not localized")
    end
  end
  logger.trace("passed test testEveryModeButPuzzlesHasASetup")
end

local function testARoomThatSetsTheLevelOffersNone()
  local room = ChallengeMode.create(1, ChallengeModeSave("matchSetupTests"))
  local names = table.concat(MatchSetup.getForMode(room.mode):listSettings(room, GAME.localPlayer), " ")
  room:shutdown()
  assert(names == "character stage panels input ready", "a challenge offers " .. names)
  logger.trace("passed test testARoomThatSetsTheLevelOffersNone")
end

local function testAClassicPlayerStartsOnTheModesOwnPreset()
  local player = Player("Player1", -1, true)
  player:setEndlessStyle(CLASSIC)
  player:setDifficulty(1)

  MatchSetup.getForMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS)):startWithPlayersSettings(player)
  assert(player.settings.levelData.colors == LevelPresets.getClassicEndless(1).colors, "endless has colors of its own")
  assert(player.settings.style == CLASSIC, "the player's style is kept")

  MatchSetup.getForMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_TIME_ATTACK)):startWithPlayersSettings(player)
  assert(player.settings.levelData.colors == LevelPresets.getClassic(1).colors, "time attack plays the classic colors")

  MatchSetup.getForMode(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)):startWithPlayersSettings(player)
  assert(player.settings.style == MODERN, "versus has no classic style")

  MatchSetup.getForMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS)):startWithPlayersSettings(player)
  assert(player.settings.style == CLASSIC, "the style picked for endless is back after versus")
  logger.trace("passed test testAClassicPlayerStartsOnTheModesOwnPreset")
end

local function testChangingTheStyleGoesBackToTheLevelAndDifficultyPicked()
  local setup = MatchSetup.getForMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_TIME_ATTACK))
  local player = Player("Player1", -1, true)
  setup:setLevel(player, 7)
  setup:setDifficulty(player, 3)
  assert(player.settings.style == CLASSIC and player.settings.difficulty == 3, "a difficulty is a classic setting")

  setup:setStyle(player, MODERN)
  assert(player.settings.level == 7, "modern is played at the level picked before")
  assert(player.settings.levelData.startingSpeed == LevelPresets.getModern(7).startingSpeed, "with that level's data")

  setup:setStyle(player, CLASSIC)
  assert(player.settings.difficulty == 3, "classic is played at the difficulty picked before")
  assert(player.settings.levelData.startingSpeed == LevelPresets.getClassic(3).startingSpeed, "with that difficulty's data")
  logger.trace("passed test testChangingTheStyleGoesBackToTheLevelAndDifficultyPicked")
end

local function testLevelDataShowsThePresetItIsOf()
  local player = Player("Player1", -1, false)
  MatchSetup.showPresetOfLevelData(player, LevelPresets.getModern(9))
  assert(player.settings.style == MODERN and player.settings.level == 9, "a modern level is shown as its level")
  MatchSetup.showPresetOfLevelData(player, LevelPresets.getClassic(2))
  assert(player.settings.style == CLASSIC and player.settings.difficulty == 2, "classic is shown as its difficulty")

  local custom = LevelPresets.getModern(4)
  custom.maxHealth = 1234
  MatchSetup.showPresetOfLevelData(player, custom)
  assert(player.settings.difficulty == 2 and player.settings.level == 9, "custom level data is no preset")
  logger.trace("passed test testLevelDataShowsThePresetItIsOf")
end

local function testRecordsAreKeptForTheClassicStyleAndForVsYourself()
  local settings = {style = MODERN, level = 3, difficulty = 2}
  local endless = MatchSetup.getForMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS))
  assert(endless.getRecords(settings) == nil, "modern endless keeps no records")
  settings.style = CLASSIC
  local records = endless.getRecords(settings)
  assert(records and records.best == GAME.scores:recordEndlessForLevel(2), "classic endless keeps them by difficulty")

  local vsSelf = MatchSetup.getForMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_VS_SELF)).getRecords(settings)
  assert(vsSelf and vsSelf.last == GAME.scores:lastVsScoreForLevel(3), "vs yourself keeps them by level")
  local versus = MatchSetup.getForMode(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS))
  assert(versus.getRecords(settings) == nil, "versus keeps none")
  logger.trace("passed test testRecordsAreKeptForTheClassicStyleAndForVsYourself")
end

local function testChallengeNamesItsDifficultyAndStage()
  local room = ChallengeMode.create(2, ChallengeModeSave("matchSetupTests"))
  local text = room:getOpponentText()
  room:shutdown()
  assert(text:find(loc("challenge_difficulty_2"), 1, true), "the opponent is of the difficulty: " .. text)
  assert(text:find(loc("challenge_stage_of", 1, #room.stages), 1, true), "on the first stage: " .. text)
  logger.trace("passed test testChallengeNamesItsDifficultyAndStage")
end

testEachModeOffersItsSettings()
testEveryModeButPuzzlesHasASetup()
testAnOpenRoomOffersNoLevel()
testARoomThatSetsTheLevelOffersNone()
testAClassicPlayerStartsOnTheModesOwnPreset()
testChangingTheStyleGoesBackToTheLevelAndDifficultyPicked()
testLevelDataShowsThePresetItIsOf()
testRecordsAreKeptForTheClassicStyleAndForVsYourself()
testChallengeNamesItsDifficultyAndStage()
