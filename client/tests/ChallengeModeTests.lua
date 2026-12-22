local ChallengeMode = require("client.src.ChallengeMode")
local ChallengeModeSave = require("client.src.ChallengeModeSave")
local ChallengeRun = require("client.src.ChallengeRun")
local CharacterSelectChallengeScene = require("client.src.scenes.CharacterSelectChallengeScene")
local ClientMatch = require("client.src.ClientMatch")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local TestScreen = require("client.tests.TestScreen")

local SAVE_NAME = "challengeModeTests"
local DIFFICULTY = 1
local STAGE_COUNT = 10

local function removeSaveFiles()
  love.filesystem.remove(ChallengeModeSave.path(SAVE_NAME))
end

-- runs the test against a challenge of the difficulty, the easiest unless given one, saving to files nobody else uses,
-- shutting the challenge down and removing the files afterwards even if the test fails
---@param run ChallengeRun?
---@param test fun(challengeMode: ChallengeMode, save: ChallengeModeSave)
---@param difficulty integer?
local function withChallenge(run, test, difficulty)
  removeSaveFiles()
  local save = ChallengeModeSave.load(SAVE_NAME)
  local challengeMode = ChallengeMode.create(difficulty or DIFFICULTY, save, run)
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
    local match = fakeMatch({GAME.localPlayer}, 600, 77)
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
    local match = fakeMatch({GAME.localPlayer}, 600, 77)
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

-- Runs the test for a local player made from a config with these Endless settings, and puts the player and config back
---@param endlessLevel integer? nil for Classic
---@param test fun()
local function withEndlessSettings(endlessLevel, test)
  local localPlayer = GAME.localPlayer
  local level, savedEndlessLevel, difficulty = config.level, config.endless_level, config.endless_difficulty
  config.level, config.endless_level, config.endless_difficulty = 5, endlessLevel, 2
  GAME:initializeLocalPlayer()
  test()
  GAME.localPlayer = localPlayer
  config.level, config.endless_level, config.endless_difficulty = level, savedEndlessLevel, difficulty
end

---@param endlessLevel integer?
---@param when string
local function assertEndlessSettingsAreSaved(endlessLevel, when)
  assert(config.level == 5, "the saved level is 5 " .. when .. ", not " .. tostring(config.level))
  assert(config.endless_level == endlessLevel, "the saved Endless level is " .. tostring(endlessLevel) .. " " .. when
         .. ", not " .. tostring(config.endless_level))
  assert(config.endless_difficulty == 2, "the saved Endless difficulty is 2 " .. when .. ", not "
         .. tostring(config.endless_difficulty))
end

---@param endlessLevel integer?
local function aChallengeLeavesTheEndlessSettingsAlone(endlessLevel)
  withEndlessSettings(endlessLevel, function()
    local style = GAME.localPlayer.settings.style
    withChallenge(nil, function(challengeMode)
      assertEndlessSettingsAreSaved(endlessLevel, "once the challenge is made")
      TestScreen.layOutScene(CharacterSelectChallengeScene({battleRoom = challengeMode}))
      assertEndlessSettingsAreSaved(endlessLevel, "in its character select")
      challengeMode:setStage(2)
      assertEndlessSettingsAreSaved(endlessLevel, "on its next stage")
      assert(GAME.localPlayer.settings.level == 5 and GAME.localPlayer.settings.style == style,
             "the player keeps their own level and style")
    end)
  end)
end

local function aStageIsPlayedAtItsOwnLevel()
  withEndlessSettings(nil, function()
    withChallenge(nil, function(challengeMode)
      local stack = ClientMatch.createFromBattleRoom(challengeMode).stacks[1] --[[@as PlayerStack]]

      local preset = LevelPresets.getStyleAndPreset(stack.engine.levelData)
      assert(preset and preset.style == GameModes.Styles.MODERN and preset.level == 2, "the stack plays at the stage's level")
      assert(stack.level == 2, "the stack shows the stage's level, not " .. tostring(stack.level))
    end)
  end)
end

-- the sixth difficulty is played at level 10, which has more colors than the player's own level
local function theCharacterSelectShowsTheStagesLevel()
  withEndlessSettings(nil, function()
    withChallenge(nil, function(challengeMode)
      local scene = TestScreen.layOutScene(CharacterSelectChallengeScene({battleRoom = challengeMode}))

      local levelImage = GAME.theme.images.IMG_levels[10]
      local showsLevel = false
      for _, child in ipairs(scene.ui.characterIcons[1].children) do
        showsLevel = showsLevel or child.image == levelImage
      end
      assert(showsLevel, "the player's icon shows the stage's level")
      local panelCarousel = scene.ui.panelSelection.selectors[GAME.localPlayer]
      assert(panelCarousel.colorCount == LevelPresets.getModern(10).colors, "the panels shown are the stage's colors")
    end, 6)
  end)
end

aChallengeLeavesTheEndlessSettingsAlone(5)
aChallengeLeavesTheEndlessSettingsAlone(nil)
aStageIsPlayedAtItsOwnLevel()
theCharacterSelectShowsTheStagesLevel()
aStartedStageIsOnDiskAsALoss()
aWonStageIsSavedOnTheNextStage()
aLostStageKeepsItsContinue()
leavingAStageKeepsItsContinue()
aContinuedRunStartsOnItsSavedStage()
beatingTheLastStageRecordsTheRun()
itsGamesWarnBeforeLeaving()
