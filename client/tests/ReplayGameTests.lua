local ReplayGameScene = require("client.src.scenes.ReplayGameScene")
local ReplayV3 = require("common.data.ReplayV3")
local FileUtils = require("client.src.FileUtils")
local UIKeyPress = require("client.src.input.UIKeyPress")
local ui = require("client.src.ui")
local logger = require("common.lib.logger")
local TestInput = require("client.tests.TestInput")

-- a one player replay whose stack tops out, so its player wins it
local replayPath = "common/tests/engine/replays/rollbackFromDeath.json"

local function speedIndex(game, speed)
  for index, playbackSpeed in ipairs(game.playbackSpeeds) do
    if playbackSpeed == speed then
      return index
    end
  end
  error("the replay game has no playback speed " .. speed)
end

-- Runs the test with a replay game of the replay, played to its end
---@param test fun(game: ReplayGameScene, winner: MatchParticipant, winsBefore: integer)
local function withEndedReplayGame(test)
  local replay = ReplayV3.createFromTable(FileUtils.readJsonFile(replayPath), true)
  local game = ReplayGameScene.createFromReplay(replay)
  local match = game.match
  local ok, err = pcall(function()
    local winner = match.players[1]
    local winsBefore = winner.wins
    for _ = 1, replay.metadata.duration + 60 do
      if match.ended then
        break
      end
      game:update(1 / 60)
    end
    assert(match.ended, "the replay plays to its end")
    test(game, winner, winsBefore)
  end)
  match:deinit()
  assert(ok, err)
end

-- A replay plays as its scene updates, can be paused while still drawn, and isn't saved again
local function testAReplayPlaysAndCanBePaused()
  local game = ReplayGameScene.createFromReplay(ReplayV3.createFromTable(FileUtils.readJsonFile(replayPath), true))
  local match = game.match
  local clock = match.engine.clock

  game:update(1 / 60)

  assert(match.engine.clock > clock, "the replay advances")
  assert(match.supportsPause and match.renderDuringPause, "the replay can be paused and is drawn while it is")
  assert(not game.saveReplay, "watching a replay doesn't save it")
  match:deinit()
  logger.trace("passed test testAReplayPlaysAndCanBePaused")
end

-- The attack engine of a training match has no health to show
local function testATrainingReplayPlays()
  local trainingReplayPath = "common/tests/engine/replays/3x2TrainingModeGarbageMatch.json"
  local game = ReplayGameScene.createFromReplay(ReplayV3.createFromTable(FileUtils.readJsonFile(trainingReplayPath), true))
  local match = game.match
  local clock = match.engine.clock

  game:update(1 / 60)

  assert(match.stacks[2].engine.healthEngine == nil, "the second stack only attacks")
  assert(match.engine.clock > clock, "the replay advances")
  match:deinit()
  logger.trace("passed test testATrainingReplayPlays")
end

local function testAdvancingAFrameKeepsThePauseScreen()
  local game = ReplayGameScene.createFromReplay(ReplayV3.createFromTable(FileUtils.readJsonFile(replayPath), true))
  local match = game.match
  assert(not game.pauseScreen.isVisible, "a playing replay shows no pause screen")
  match:togglePause()
  local clock = match.engine.clock
  game.frameAdvance = true
  game:update(1 / 60)
  assert(match.engine.clock == clock + 1, "the paused replay advances a frame")
  assert(match.isPaused and game.pauseScreen.isVisible, "the replay stays paused, showing its pause screen")
  match:deinit()
  logger.trace("passed test testAdvancingAFrameKeepsThePauseScreen")
end

local function testRewindingFromTheEndTakesTheWinBack()
  withEndedReplayGame(function(game, winner, winsBefore)
    assert(winner.wins == winsBefore + 1, "the winner is credited with the win at the end")

    game.playbackSpeedIndex = speedIndex(game, -1)
    game:update(1 / 60)

    assert(not game.match.ended, "the rewound match runs again")
    assert(#game.match:getWinners() == 0, "the rewound match has no winners yet")
    assert(winner.wins == winsBefore, "the win is taken back, leaving " .. winner.wins .. " wins")
  end)
  logger.trace("passed test testRewindingFromTheEndTakesTheWinBack")
end

local function testReachingTheEndAgainCreditsTheWinOnce()
  withEndedReplayGame(function(game, winner, winsBefore)
    game.playbackSpeedIndex = speedIndex(game, -1)
    for _ = 1, 10 do
      game:update(1 / 60)
    end

    game.playbackSpeedIndex = speedIndex(game, 1)
    for _ = 1, 60 do
      if game.match.ended then
        break
      end
      game:update(1 / 60)
    end

    assert(game.match.ended, "the replay reaches its end again")
    assert(winner.wins == winsBefore + 1, "the win is credited once, not " .. winner.wins - winsBefore .. " times")
  end)
  logger.trace("passed test testReachingTheEndAgainCreditsTheWinOnce")
end

local function testRewindingWhilePausedAtTheEndWaitsForAFrame()
  withEndedReplayGame(function(game, winner, winsBefore)
    game.match:togglePause()
    game.playbackSpeedIndex = speedIndex(game, -1)
    game:update(1 / 60)

    assert(game.match.ended, "the paused match stays at its end")
    assert(winner.wins == winsBefore + 1, "the winner keeps the win while the match stays at its end")

    game.frameAdvance = true
    game:update(1 / 60)

    assert(not game.match.ended, "a frame back the match runs again")
    assert(winner.wins == winsBefore, "a frame back the win is taken back")
  end)
  logger.trace("passed test testRewindingWhilePausedAtTheEndWaitsForAFrame")
end

-- Returns a replay scene at normal speed, paused or playing, whose match only records its pause and its abort
---@param paused boolean?
---@return ReplayGameScene
local function replayWithAStandInMatch(paused)
  return setmetatable({
    uiRoot = ui.UiElement({}),
    playbackSpeeds = {-1, 0, 0.5, 1, 2},
    playbackSpeedIndex = 4,
    frameAdvance = false,
    match = {
      engine = {aborted = false},
      isPaused = paused == true,
      ended = false,
      togglePause = function(match)
        match.isPaused = not match.isPaused
      end,
      abort = function(match)
        match.engine.aborted = true
      end,
    },
  }, ReplayGameScene)
end

-- Returns a replay at normal speed, paused or playing, after a player made the press
---@param press UIKeyPress
---@param paused boolean?
---@return ReplayGameScene
local function replayPressing(press, paused)
  local replay = replayWithAStandInMatch(paused)
  replay:handlePress(TestInput.sourcePressing(press), 0)
  return replay
end

---@param replay ReplayGameScene
---@return number # frames per update
local function playbackSpeed(replay)
  return replay.playbackSpeeds[replay.playbackSpeedIndex]
end

local function testSelectAdvancesAFrame()
  assert(replayPressing(UIKeyPress.SELECT, true).frameAdvance, "select advances a paused replay a frame")
  logger.trace("passed test testSelectAdvancesAFrame")
end

-- Start held does nothing after the pause it made
local function testAHeldStartDoesNotToggleThePauseAgain()
  local player = TestInput.playerWithDevice()
  assert(player.inputConfiguration).isPressed[UIKeyPress.PAUSE.keyName] = 1
  local replay = replayWithAStandInMatch(true)
  replay:handlePress(player.inputSource, 0)
  assert(not replay.frameAdvance, "a held start doesn't advance frames")
  assert(replay.match.isPaused, "a held start doesn't toggle the pause again")
  logger.trace("passed test testAHeldStartDoesNotToggleThePauseAgain")
end

local function testRightPlaysFaster()
  assert(playbackSpeed(replayPressing(UIKeyPress.RIGHT)) == 2, "right raises the speed")
  logger.trace("passed test testRightPlaysFaster")
end

local function testLeftPlaysSlower()
  assert(playbackSpeed(replayPressing(UIKeyPress.LEFT)) == 0.5, "left lowers the speed")
  logger.trace("passed test testLeftPlaysSlower")
end

local function testStartPausesAndResumes()
  assert(replayPressing(UIKeyPress.PAUSE).match.isPaused, "start pauses")
  assert(not replayPressing(UIKeyPress.PAUSE, true).match.isPaused, "start resumes")
  logger.trace("passed test testStartPausesAndResumes")
end

local function testBackPausesAPlayingReplay()
  local replay = replayPressing(UIKeyPress.BACK)
  assert(replay.match.isPaused and not replay.match.engine.aborted, "back pauses a playing replay")
  logger.trace("passed test testBackPausesAPlayingReplay")
end

local function testBackLeavesAPausedReplay()
  local navigationStack = GAME.navigationStack
  local popped = false
  GAME.navigationStack = {pop = function() popped = true end}
  local ok, replay = pcall(replayPressing, UIKeyPress.BACK, true)
  GAME.navigationStack = navigationStack
  assert(ok, replay)
  assert(replay.match.engine.aborted and popped, "back leaves a paused replay")
  logger.trace("passed test testBackLeavesAPausedReplay")
end

local function testAnEndedReplayKeepsItsPlaybackControls()
  local replay = replayWithAStandInMatch()
  replay.match.ended = true
  replay:handlePress(TestInput.sourcePressing(UIKeyPress.LEFT), 0)
  assert(playbackSpeed(replay) == 0.5, "left still lowers the speed at the replay's end, so it can be rewound")
  logger.trace("passed test testAnEndedReplayKeepsItsPlaybackControls")
end

logger.info("running ReplayGameTests")
testAReplayPlaysAndCanBePaused()
testATrainingReplayPlays()
testAdvancingAFrameKeepsThePauseScreen()
testRewindingFromTheEndTakesTheWinBack()
testReachingTheEndAgainCreditsTheWinOnce()
testRewindingWhilePausedAtTheEndWaitsForAFrame()
testSelectAdvancesAFrame()
testAHeldStartDoesNotToggleThePauseAgain()
testRightPlaysFaster()
testLeftPlaysSlower()
testStartPausesAndResumes()
testBackPausesAPlayingReplay()
testBackLeavesAPausedReplay()
testAnEndedReplayKeepsItsPlaybackControls()
