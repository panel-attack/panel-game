local PuzzleMenuScene = require("client.src.scenes.PuzzleMenuScene")
local PuzzleGameScene = require("client.src.scenes.PuzzleGameScene")
local PuzzleSet = require("client.src.PuzzleSet")
local PuzzleSetIterator = require("client.src.PuzzleSetIterator")
local Puzzle = require("common.engine.Puzzle")
local BattleRoom = require("client.src.BattleRoom")
local BlackFadeTransition = require("client.src.scenes.Transitions.BlackFadeTransition")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local NavigationStack = require("client.src.NavigationStack")
local input = require("client.src.inputManager")
local SoundController = require("client.src.music.SoundController")
local TrackRecorder = require("client.tests.TrackRecorder")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")
local TestScreen = require("client.tests.TestScreen")

-- a clear puzzle that has a recorded solution, so it plays the solution back at the solution level
local function clearPuzzleWithSolution()
  return Puzzle({
    puzzleType = Puzzle.PUZZLE_TYPES.clear,
    startTiming = "immediately",
    stack = "000060500014600011300024502542203135466243",
    solution = "A20",
  })
end

---@type PuzzleGameScene? the latest game the room of withPuzzleGame made for a match
local latestGame

-- Runs the room until its match has started and the puzzle game the match is played in is shown, and returns that game and
-- the transition the game was put on the stack with, nil for one shown at once
---@param battleRoom BattleRoom
---@return PuzzleGameScene game
---@return Transition? transition
local function runUntilMatchStarts(battleRoom)
  for _ = 1, 600 do
    if battleRoom.state == BattleRoom.states.MatchInProgress then
      break
    end
    battleRoom:update(1 / 60)
  end
  assert(battleRoom.state == BattleRoom.states.MatchInProgress, "the match started")
  local scene = GAME.navigationStack.scenes[#GAME.navigationStack.scenes]
  local game = assert(latestGame, "the room made a puzzle game for the match")
  assert(scene == game, "the puzzle game is on top, not " .. tostring(scene.name))
  local transition = GAME.navigationStack.transition
  -- the first game fades in, and the player plays it once it is shown
  for _ = 1, 60 do
    if not GAME.navigationStack.transition then
      break
    end
    GAME.navigationStack:update(1 / 60)
  end
  assert(not GAME.navigationStack.transition and GAME.navigationStack:getActiveScene() == game, "the puzzle game is shown")
  return game, transition
end

-- Runs the test on a puzzle game started from the puzzle menu on the puzzle at the given puzzle level, for a player with a
-- controller configuration, on a navigation stack of its own; restores the stack afterwards
---@param puzzle Puzzle
---@param level integer
---@param test fun(game: PuzzleGameScene, player: Player, battleRoom: BattleRoom, transition: Transition?)
local function withPuzzleGame(puzzle, level, test)
  local originalNavigationStack, originalBattleRoom = GAME.navigationStack, GAME.battleRoom
  local previousPuzzleLevel = config.puzzle_level
  local previousInputMethod = GAME.localPlayer.settings.inputMethod
  local previousLastUsedInputConfiguration = GAME.localPlayer.lastUsedInputConfiguration
  GAME.navigationStack = NavigationStack({})
  TestScreen.put(GAME.navigationStack)
  local battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_PUZZLE), PuzzleGameScene)
  assert(battleRoom)
  function battleRoom:createScene(sceneParams)
    latestGame = PuzzleGameScene(sceneParams)
    return latestGame
  end
  GAME.battleRoom = battleRoom
  local player = battleRoom.players[1]

  local ok, err = pcall(function()
    if not player.inputConfiguration then
      player:restrictInputs(input.inputConfigurations[1])
    end
    config.puzzle_level = level
    local menu = PuzzleMenuScene({battleRoom = battleRoom})
    GAME.navigationStack:push(menu)
    local puzzleSet = PuzzleSet("PuzzleGameTests", nil, {puzzle})
    menu:startGame(puzzleSet, PuzzleSetIterator.makePuzzleSetIterator(puzzleSet, {}, 1))
    local game, transition = runUntilMatchStarts(battleRoom)
    test(game, player, battleRoom, transition)
  end)

  battleRoom:shutdown()
  GAME.navigationStack, GAME.battleRoom = originalNavigationStack, originalBattleRoom
  config.puzzle_level = previousPuzzleLevel
  GAME.localPlayer:setInputMethod(previousInputMethod)
  GAME.localPlayer.lastUsedInputConfiguration = previousLastUsedInputConfiguration
  assert(ok, err)
end

-- The puzzle level is a setting of its own, apart from the level the player's other modes play at and the config saves
local function testAPuzzlePlaysAtThePuzzleLevelAndLeavesThePlayersLevelAlone()
  local savedLevel, savedEndlessLevel = config.level, config.endless_level
  local level, levelData = GAME.localPlayer.settings.level, GAME.localPlayer.settings.levelData
  local puzzleLevel = level % 10 + 1
  withPuzzleGame(clearPuzzleWithSolution(), puzzleLevel, function(game, player)
    local stack = game.playerStack
    assert(stack)
    local preset = LevelPresets.getStyleAndPreset(stack.engine.levelData)
    assert(preset and preset.level == puzzleLevel, "the stack plays at the puzzle level")
    assert(stack.level == puzzleLevel, "the stack shows the puzzle level, not " .. tostring(stack.level))
    assert(player.settings.level == level, "the player's level stays " .. level .. ", not " .. player.settings.level)
    assert(player.settings.levelData == levelData, "the player's level data stays the same")
    assert(config.level == savedLevel, "the saved level stays the same")
    assert(config.endless_level == savedEndlessLevel, "the saved Endless level stays the same")
  end)
  logger.trace("passed test testAPuzzlePlaysAtThePuzzleLevelAndLeavesThePlayersLevelAlone")
end

local function testPlayingTheSolutionLeavesThePlayersSettingsAlone()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game, player, battleRoom)
    local level, levelData = player.settings.level, player.settings.levelData

    game:playPuzzleSolution(assert(game:getCurrentPuzzle()).solution)

    local playback = runUntilMatchStarts(battleRoom)
    assert(playback ~= game, "the solution plays in a match of its own")
    assert(player.settings.level == level, "the player's level stays " .. level .. ", not " .. player.settings.level)
    assert(player.settings.levelData == levelData, "the player's level data stays the same")
    assert(player.settings.inputMethod == "controller", "the player's input method stays the same")
    local stack = playback.playerStack
    assert(stack)
    local preset = LevelPresets.getStyleAndPreset(stack.engine.levelData)
    assert(preset and preset.level == Puzzle.SOLUTION_LEVEL, "the playback stack plays at the solution level")
    assert(stack.level == Puzzle.SOLUTION_LEVEL, "the playback stack shows the solution level")
    assert(stack.engine.inputMethod == "controller", "the playback stack reads controller inputs")
    assert(#playback.queuedInputs > 0, "the playback match plays the solution")
    assert(playback.hintUsed, "the playback counts as a used hint")
  end)
  logger.trace("passed test testPlayingTheSolutionLeavesThePlayersSettingsAlone")
end

local function testResettingAfterThePlaybackPlaysThePuzzleAtThePuzzleLevel()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game, player, battleRoom)
    game:playPuzzleSolution(assert(game:getCurrentPuzzle()).solution)
    local playback = runUntilMatchStarts(battleRoom)

    playback:resetPuzzle()

    local replay = runUntilMatchStarts(battleRoom)
    assert(replay ~= playback, "the puzzle restarts in a new match")
    assert(#replay.queuedInputs == 0, "the player plays the puzzle themselves")
    assert(not replay.hintUsed, "no hint is used yet")
    local preset = LevelPresets.getStyleAndPreset(assert(replay.playerStack).engine.levelData)
    assert(preset and preset.level == 3, "the stack plays at the puzzle level")
  end)
  logger.trace("passed test testResettingAfterThePlaybackPlaysThePuzzleAtThePuzzleLevel")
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

-- The scene's root draws its children in order, so the pause screen, drawn last, covers the goal and help boxes
local function testThePauseScreenDrawsOverThePuzzleGoals()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game)
    assert(game.puzzleGoalDisplay, "the puzzle shows its goal")
    local children = game.uiRoot.children
    assert(children[#children] == game.pauseScreen, "the pause screen is the last of the scene's elements drawn")
  end)
  logger.trace("passed test testThePauseScreenDrawsOverThePuzzleGoals")
end

-- Returns whether the element and every element above it up to the scene's root are visible
---@param element UiElement
---@param root UiElement
---@return boolean
local function isShownInScene(element, root)
  while element and element ~= root do
    if not element.isVisible then
      return false
    end
    element = element.parent
  end
  return element == root
end

-- The pause screen covers the match, so the puzzle's goal and help boxes hide while it is paused, as its multibar does
local function testPausingHidesTheGoalAndHelpBoxes()
  local puzzle = clearPuzzleWithSolution()
  puzzle.helpDescription = "Clear every panel"
  withPuzzleGame(puzzle, 3, function(game)
    game.match:togglePause()
    assert(not isShownInScene(game.puzzleGoalDisplay, game.uiRoot), "the goal box hides while paused")
    assert(not isShownInScene(game.puzzleHelpDisplay, game.uiRoot), "the help box hides while paused")

    game.match:togglePause()
    assert(isShownInScene(game.puzzleGoalDisplay, game.uiRoot), "the goal box shows again on resuming")
    assert(isShownInScene(game.puzzleHelpDisplay, game.uiRoot), "the help box shows again on resuming")
  end)
  logger.trace("passed test testPausingHidesTheGoalAndHelpBoxes")
end

-- A puzzle without help hides its help box, which takes no room beside the stack
local function testAPuzzleWithoutHelpHidesItsHelpBox()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game)
    game:update(1 / 60)
    GAME.navigationStack:getRoot():layOut()
    assert(not assert(game.puzzleHelpDisplay).isVisible, "the help box is hidden")
  end)
  logger.trace("passed test testAPuzzleWithoutHelpHidesItsHelpBox")
end

-- Each retry replaces the game it retries, so backing out of the puzzle after retries takes one press
local function testRetryingLeavesOneGameAboveThePuzzleMenu()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game, player, battleRoom)
    for _ = 1, 3 do
      game:resetPuzzle()
      game = runUntilMatchStarts(battleRoom)
    end

    local scenes = GAME.navigationStack.scenes
    assert(#scenes == 2, "the puzzle menu and one game should be on the stack, not " .. #scenes .. " scenes")
    assert(scenes[1].name == "PuzzleMenuScene" and scenes[2] == game, "the game retried last is on the puzzle menu")
  end)
  logger.trace("passed test testRetryingLeavesOneGameAboveThePuzzleMenu")
end

-- The first game fades in through black, as a match started from a menu always has, and a retry takes its place at once
local function testTheFirstGameFadesInAndARetryReplacesItAtOnce()
  withPuzzleGame(clearPuzzleWithSolution(), 3, function(game, player, battleRoom, firstTransition)
    assert(getmetatable(firstTransition) == BlackFadeTransition, "the first game fades in through black")

    game:resetPuzzle()
    local retried, retryTransition = runUntilMatchStarts(battleRoom)

    assert(retried ~= game, "the retry is a game of its own")
    assert(retryTransition == nil, "the retry is shown at once")
  end)
  logger.trace("passed test testTheFirstGameFadesInAndARetryReplacesItAtOnce")
end

-- A retry plays on in the stage track the retried game was playing, rather than going back to the menu's track and starting
-- the stage track over
local function testRetryingPlaysOnInTheStageTrack()
  TrackRecorder.run({"main", "select_screen"}, function(tracks)
    withPuzzleGame(clearPuzzleWithSolution(), 3, function(game, player, battleRoom)
      local stageTrack = TrackRecorder.createTrack(tracks, "stage")
      game.stageTrack = stageTrack
      SoundController:playMusic(stageTrack)
      game:resetPuzzle()
      game = runUntilMatchStarts(battleRoom)
      assert(game.stageTrack == stageTrack, "the retry plays the stage track the retried game played")
      TestUtils.assertEqual(table.concat(tracks.events, ", "), "start select_screen, stop select_screen, start stage",
                            "What the tracks did")
    end)
  end)
  logger.trace("passed test testRetryingPlaysOnInTheStageTrack")
end

logger.info("running PuzzleGameTests")
testRestartingKeepsTheInputConfigurationThePlayerHolds()
testAPuzzlePlaysAtThePuzzleLevelAndLeavesThePlayersLevelAlone()
testPlayingTheSolutionLeavesThePlayersSettingsAlone()
testResettingAfterThePlaybackPlaysThePuzzleAtThePuzzleLevel()
testThePauseScreenDrawsOverThePuzzleGoals()
testPausingHidesTheGoalAndHelpBoxes()
testAPuzzleWithoutHelpHidesItsHelpBox()
testRetryingLeavesOneGameAboveThePuzzleMenu()
testTheFirstGameFadesInAndARetryReplacesItAtOnce()
testRetryingPlaysOnInTheStageTrack()
