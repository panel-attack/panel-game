local ChallengeMode = require("client.src.ChallengeMode")
local ChallengeModeSave = require("client.src.ChallengeModeSave")
local ChallengeRun = require("client.src.ChallengeRun")
local CharacterSelectChallenge = require("client.src.scenes.CharacterSelectChallenge")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")

local SAVE_NAME = "challengeModeTests"
local DIFFICULTY = 1
local STAGE_COUNT = 10

local function removeSaveFiles()
  love.filesystem.remove(ChallengeModeSave.path(SAVE_NAME))
end

-- runs the test against a challenge of the easiest difficulty saving to files nobody else uses,
-- shutting the challenge down and removing the files afterwards even if the test fails
---@param run ChallengeRun?
---@param test fun(challengeMode: ChallengeMode, save: ChallengeModeSave)
local function withChallenge(run, test)
  removeSaveFiles()
  local save = ChallengeModeSave.load(SAVE_NAME)
  local challengeMode = ChallengeMode.create(DIFFICULTY, save, run)
  local ok, err = pcall(test, challengeMode, save)
  challengeMode:shutdown()
  removeSaveFiles()
  assert(ok, err)
end

-- the parts of a match that a challenge reads when the match starts and ends
local function fakeMatch(winners, frames, seed)
  return {
    getWinners = function() return winners end,
    stacks = {{engine = {stopWatch = frames}}},
    engine = {aborted = #winners == 0},
    panelSource = {seed = seed},
  }
end

local function savedRun()
  return ChallengeModeSave.load(SAVE_NAME):getRun(DIFFICULTY)
end

-- a run that has won its stages up to the given one
local function runOnStage(stageIndex)
  local run = ChallengeRun(DIFFICULTY, STAGE_COUNT)
  for i = 1, stageIndex - 1 do
    run:startStage(i)
    run:finishStage(ChallengeRun.results.WIN, 60)
  end
  return run
end

local function aStartedStageIsOnDiskAsALoss()
  withChallenge(nil, function(challengeMode)
    challengeMode:recordStageStart(fakeMatch({}, 0, 77))

    assert(challengeMode.run:getContinues() == 0, "the stage is not lost while it is played")
    local run = savedRun()
    assert(run ~= nil, "the run was saved when the stage started")
    assert(run:getContinues() == 1, "quitting the game now would count as a loss")
    assert(run.stages[1].attempts[1].seed == 77)
  end)
end

local function aWonStageIsSavedOnTheNextStage()
  withChallenge(nil, function(challengeMode)
    local match = fakeMatch({challengeMode.players[1]}, 600, 77)
    challengeMode:recordStageStart(match)

    challengeMode:onMatchEnded(match)

    local run = savedRun()
    assert(run.stageIndex == 2 and run:getContinues() == 0)
    assert(run.stages[1].attempts[1].frames == 600)
    assert(challengeMode.player.settings.level == 2, "the challenge moved on to the next opponent too")
  end)
end

local function aLostStageKeepsItsContinue()
  withChallenge(nil, function(challengeMode)
    local match = fakeMatch({challengeMode.player}, 600, 77)
    challengeMode:recordStageStart(match)

    challengeMode:onMatchEnded(match)

    local run = savedRun()
    assert(run.stageIndex == 1 and run:getContinues() == 1)
    assert(run.stages[1].attempts[1].result == ChallengeRun.results.LOSS)
  end)
end

local function leavingAStageKeepsItsContinue()
  withChallenge(nil, function(challengeMode)
    local match = fakeMatch({}, 300, 77)
    challengeMode:recordStageStart(match)

    challengeMode:onMatchEnded(match)

    local run = savedRun()
    assert(run.stageIndex == 1 and run:getContinues() == 1)
    assert(run.stages[1].attempts[1].result == ChallengeRun.results.ABANDONED)
    assert(run.stages[1].attempts[1].frames == 300)
  end)
end

local function aContinuedRunStartsOnItsSavedStage()
  withChallenge(runOnStage(3), function(challengeMode)
    assert(challengeMode.run.stageIndex == 3)
    assert(challengeMode.player.settings.level == 3, "the opponent is the one of the saved stage")
  end)
end

local function beatingTheLastStageRecordsTheRun()
  withChallenge(runOnStage(STAGE_COUNT), function(challengeMode)
    local match = fakeMatch({challengeMode.players[1]}, 600, 77)
    challengeMode:recordStageStart(match)

    challengeMode:onMatchEnded(match)

    assert(challengeMode.run.complete)
    local save = ChallengeModeSave.load(SAVE_NAME)
    assert(save:getRun(DIFFICULTY) == nil, "the run is no longer unfinished")
    assert(save:getBestContinues(DIFFICULTY) == 0)
  end)
end

-- whichever game scene the platform uses, leaving it during a stage warns that it counts as a loss
local function itsGamesWarnBeforeLeaving()
  withChallenge(nil, function(challengeMode)
    assert(challengeMode.sceneParameters.leaveWarning == "challenge_leave_warning")
  end)
end

local function challengePreservesEndlessSettings(style, endlessLevel)
  local localPlayer, oldLevel, oldEndlessLevel = GAME.localPlayer, config.level, config.endless_level
  local oldDifficulty = config.endless_difficulty
  config.level, config.endless_level, config.endless_difficulty = 5, endlessLevel, 2
  GAME:initializeLocalPlayer()
  local original = GAME.localPlayer
  local levelData = original.settings.levelData

  local function assertEndlessUnchanged()
    assert(config.level == 5 and config.endless_level == endlessLevel and config.endless_difficulty == 2)
    assert(original.settings.level == 5 and original.settings.style == style and original.settings.levelData == levelData)
  end

  local ok, err = pcall(function()
    withChallenge(nil, function(challengeMode)
      local human = challengeMode.players[1]
      assert(human.settings.level == 2 and human.settings.style == GameModes.Styles.MODERN)
      assert(LevelPresets.getStyleAndPreset(human.settings.levelData).level == 2)
      assertEndlessUnchanged()
      challengeMode:setStage(2)
      assertEndlessUnchanged()
    end)
    assertEndlessUnchanged()
  end)
  GAME.localPlayer = localPlayer
  config.level, config.endless_level, config.endless_difficulty = oldLevel, oldEndlessLevel, oldDifficulty
  assert(ok, err)
end

local function pointerReadyTargetsTheChallenger()
  withChallenge(nil, function(challengeMode)
    local original = GAME.localPlayer
    local wasReady = original.settings.wantsReady
    local challenger = challengeMode.players[1]
    local select = CharacterSelectChallenge({battleRoom = challengeMode})
    local readyButton = select.ui.readyButton
    local challengerWasReady = challenger.settings.wantsReady

    readyButton:onClick(nil, 0)
    assert(challenger.settings.wantsReady ~= challengerWasReady)
    assert(original.settings.wantsReady == wasReady)
  end)
end

pointerReadyTargetsTheChallenger()

challengePreservesEndlessSettings(GameModes.Styles.MODERN, 5)
challengePreservesEndlessSettings(GameModes.Styles.CLASSIC, nil)

aStartedStageIsOnDiskAsALoss()
aWonStageIsSavedOnTheNextStage()
aLostStageKeepsItsContinue()
leavingAStageKeepsItsContinue()
aContinuedRunStartsOnItsSavedStage()
beatingTheLastStageRecordsTheRun()
itsGamesWarnBeforeLeaving()
