local PuzzleMenuScene = require("client.src.scenes.PuzzleMenuScene")
local PuzzleGameScene = require("client.src.scenes.PuzzleGameScene")
local PuzzleSet = require("client.src.PuzzleSet")
local PuzzleSetIterator = require("client.src.PuzzleSetIterator")
local Puzzle = require("common.engine.Puzzle")
local BattleRoom = require("client.src.BattleRoom")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local NavigationStack = require("client.src.NavigationStack")
local input = require("client.src.inputManager")
local logger = require("common.lib.logger")

-- a clear puzzle that has a recorded solution, so it plays the solution back at the solution level
local function clearPuzzleWithSolution()
  return Puzzle({
    puzzleType = Puzzle.PUZZLE_TYPES.clear,
    startTiming = "immediately",
    stack = "000060500014600011300024502542203135466243",
    solution = "A20",
  })
end

-- Runs the room until its match has started and returns the puzzle game the match is played in
---@param battleRoom BattleRoom
---@return PuzzleGameScene
local function runUntilMatchStarts(battleRoom)
  for _ = 1, 600 do
    if battleRoom.state == BattleRoom.states.MatchInProgress then
      break
    end
    battleRoom:update(1 / 60)
  end
  assert(battleRoom.state == BattleRoom.states.MatchInProgress, "the match started")
  local scene = GAME.navigationStack.scenes[#GAME.navigationStack.scenes]
  assert(scene.name == "PuzzleGameScene", "the puzzle game is on top, not " .. tostring(scene.name))
  return scene
end

-- Runs the test on a puzzle game started from the puzzle menu on the puzzle, for a player at the given level with a
-- controller configuration, on a navigation stack of its own; restores the player's level and the stack afterwards
---@param puzzle Puzzle
---@param level integer
---@param test fun(game: PuzzleGameScene, player: Player, battleRoom: BattleRoom)
local function withPuzzleGame(puzzle, level, test)
  local originalNavigationStack, originalBattleRoom = GAME.navigationStack, GAME.battleRoom
  local previousLevel, previousLevelData = GAME.localPlayer.settings.level, GAME.localPlayer.settings.levelData
  local previousPuzzleLevel = config.puzzle_level
  local previousInputMethod = GAME.localPlayer.settings.inputMethod
  local previousLastUsedInputConfiguration = GAME.localPlayer.lastUsedInputConfiguration
  GAME.navigationStack = NavigationStack({})
  local battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_PUZZLE), PuzzleGameScene)
  assert(battleRoom)
  GAME.battleRoom = battleRoom
  local player = battleRoom.players[1]
  ---@cast player Player

  local ok, err = pcall(function()
    if not player.inputConfiguration then
      player:restrictInputs(input.inputConfigurations[1])
    end
    config.puzzle_level = level
    local menu = PuzzleMenuScene({battleRoom = battleRoom})
    GAME.navigationStack:push(menu)
    local puzzleSet = PuzzleSet("PuzzleGameTests", nil, {puzzle})
    menu:startGame(puzzleSet, PuzzleSetIterator.makePuzzleSetIterator(puzzleSet, {}, 1))
    test(runUntilMatchStarts(battleRoom), player, battleRoom)
  end)

  battleRoom:shutdown()
  GAME.navigationStack, GAME.battleRoom = originalNavigationStack, originalBattleRoom
  config.puzzle_level = previousPuzzleLevel
  GAME.localPlayer:setLevel(previousLevel)
  GAME.localPlayer:setLevelData(previousLevelData)
  GAME.localPlayer:setInputMethod(previousInputMethod)
  GAME.localPlayer.lastUsedInputConfiguration = previousLastUsedInputConfiguration
  assert(ok, err)
end

local function testPlayingTheSolutionLeavesThePlayersSettingsAlone()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game, player, battleRoom)
    local levelData = player.settings.levelData

    game:playPuzzleSolution(game:getCurrentPuzzle().solution)

    local playback = runUntilMatchStarts(battleRoom)
    assert(playback ~= game, "the solution plays in a match of its own")
    assert(player.settings.level == 3, "the player's level stays 3, not " .. tostring(player.settings.level))
    assert(player.settings.levelData == levelData, "the player's level data stays the same")
    assert(player.settings.inputMethod == "controller", "the player's input method stays the same")
    local stack = playback.playerStack
    local preset = LevelPresets.getStyleAndPreset(stack.engine.levelData)
    assert(preset and preset.level == Puzzle.SOLUTION_LEVEL, "the playback stack plays at the solution level")
    assert(stack.level == Puzzle.SOLUTION_LEVEL, "the playback stack shows the solution level")
    assert(stack.engine.inputMethod == "controller", "the playback stack reads controller inputs")
    assert(#playback.queuedInputs > 0, "the playback match plays the solution")
    assert(playback.hintUsed, "the playback counts as a used hint")
  end)
  logger.trace("passed test testPlayingTheSolutionLeavesThePlayersSettingsAlone")
end

local function testResettingAfterThePlaybackPlaysThePuzzleAtThePlayersLevel()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game, player, battleRoom)
    game:playPuzzleSolution(game:getCurrentPuzzle().solution)
    local playback = runUntilMatchStarts(battleRoom)

    playback:resetPuzzle()

    local replay = runUntilMatchStarts(battleRoom)
    assert(replay ~= playback, "the puzzle restarts in a new match")
    assert(#replay.queuedInputs == 0, "the player plays the puzzle themselves")
    assert(not replay.hintUsed, "no hint is used yet")
    local preset = LevelPresets.getStyleAndPreset(replay.playerStack.engine.levelData)
    assert(preset and preset.level == 3, "the stack plays at the player's level")
  end)
  logger.trace("passed test testResettingAfterThePlaybackPlaysThePuzzleAtThePlayersLevel")
end

local function testRestartingKeepsTheInputConfigurationThePlayerHolds()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game, player, battleRoom)
    local held = player.inputConfiguration
    -- a configuration the player let go of earlier, before taking the one they hold
    player.lastUsedInputConfiguration = input.inputConfigurations[2]

    game:resetPuzzle()

    assert(player.inputConfiguration == held, "the player keeps the configuration they hold")
    local restarted = runUntilMatchStarts(battleRoom)
    assert(restarted ~= game, "the puzzle restarts in a new match")
  end)
  logger.trace("passed test testRestartingKeepsTheInputConfigurationThePlayerHolds")
end

logger.info("running PuzzleGameTests")
testRestartingKeepsTheInputConfigurationThePlayerHolds()
testPlayingTheSolutionLeavesThePlayersSettingsAlone()
testResettingAfterThePlaybackPlaysThePuzzleAtThePlayersLevel()
