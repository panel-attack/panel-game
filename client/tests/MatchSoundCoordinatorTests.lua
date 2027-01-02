local IdleMatchTestingUtils = require("client.tests.IdleMatchTestingUtils")
local TrackRecorder = require("client.tests.TrackRecorder")
local SoundController = require("client.src.music.SoundController")
local TestUtils = require("common.tests.TestUtils")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local TeamMatchTestingUtils = require("common.tests.engine.TeamMatchTestingUtils")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual
local COUNTDOWN_END = consts.COUNTDOWN_START + consts.COUNTDOWN_LENGTH

---@param match ClientMatch
---@param frameCount integer
local function runFrames(match, frameCount)
  for _ = 1, frameCount do
    for _, stack in ipairs(match.stacks) do
      if not stack:game_ended() then
        stack.engine:receiveConfirmedInput(KeyDataEncoding.idle)
      end
    end
    match:run()
  end
end

-- Runs the test with a new match whose sounds are written down as they play, each with the clock after the frame it played in
---@param playerCount integer
---@param test fun(match: ClientMatch, sounds: string[])
local function withRecordedSounds(playerCount, test)
  TrackRecorder.run({}, function()
    local match = IdleMatchTestingUtils.createIdleMatch(playerCount, nil, nil, true)
    local sounds = {}
    local themeSounds = themes[config.theme].sounds
    local names = {[themeSounds.countdown] = "countdown", [themeSounds.go] = "go", [themeSounds.game_over] = "game over"}
    local playSfx = SoundController.playSfx
    SoundController.playSfx = function(_, sound)
      sounds[#sounds + 1] = match.engine.clock .. " " .. (names[sound] or "another sound")
    end
    test(match, sounds)
    SoundController.playSfx = playSfx
    match:deinit()
  end)
end

local function testTheCountdownIsHeard()
  withRecordedSounds(2, function(match, sounds)
    runFrames(match, COUNTDOWN_END + 10)
    assertEqual(table.concat(sounds, ", "), "8 countdown, 68 countdown, 128 countdown, 188 go", "The sounds of the countdown")
  end)
  logger.trace("passed test testTheCountdownIsHeard")
end

local function testEveryStackGoingOutIsHeardOnce()
  withRecordedSounds(4, function(match, sounds)
    runFrames(match, COUNTDOWN_END)
    local soundCount = #sounds
    match.stacks[3].engine:setGameOver()
    runFrames(match, 5)
    match.stacks[1].engine:setGameOver()
    runFrames(match, 5)
    assertEqual(table.concat(sounds, ", ", soundCount + 1), "189 game over, 194 game over", "The sounds of two going out")
  end)
  logger.trace("passed test testEveryStackGoingOutIsHeardOnce")
end

local function testAStackGoingOutAgainAfterARewindIsHeardAgain()
  withRecordedSounds(2, function(match, sounds)
    runFrames(match, COUNTDOWN_END + 5)
    match.stacks[2].engine:setGameOver()
    runFrames(match, 1)
    match:rewindToFrame(COUNTDOWN_END + 2)
    local soundCount = #sounds
    runFrames(match, 1)
    match.stacks[2].engine:setGameOver()
    runFrames(match, 1)
    assertEqual(#sounds - soundCount, 1, "The sounds of going out again")
  end)
  logger.trace("passed test testAStackGoingOutAgainAfterARewindIsHeardAgain")
end

-- Puts a stand-in in place of the character that counts its win sounds, which the other stacks may share
---@param stack ClientStack
---@return {winSoundCount: integer}
local function countWinSounds(stack)
  local counter = {winSoundCount = 0}
  stack.character = setmetatable({
    playWinSfx = function() counter.winSoundCount = counter.winSoundCount + 1 end,
  }, {__index = stack.character})
  return counter
end

local function testOnlyAWinnerIsHeardAtTheEnd()
  withRecordedSounds(2, function(match)
    local first, second = countWinSounds(match.stacks[1]), countWinSounds(match.stacks[2])
    runFrames(match, COUNTDOWN_END)
    match.stacks[1].engine:setGameOver()
    runFrames(match, 5)
    assert(match.ended, "a match of two ends once one is out")
    assertEqual(first.winSoundCount, 0, "The win sounds of the player who went out")
    assertEqual(second.winSoundCount, 1, "The win sounds of the winner")
  end)
  logger.trace("passed test testOnlyAWinnerIsHeardAtTheEnd")
end

-- The music starts with the match, turns to danger and back with its stacks, and waits while it is paused
local function testTheMusicFollowsTheMatch()
  TrackRecorder.run({}, function(tracks)
    local match = IdleMatchTestingUtils.createIdleMatch(2, nil, nil, true)
    local stack = match.stacks[1]
    match.supportsPause = true
    local shouldPlayDangerMusic = false
    stack.shouldPlayDangerMusic = function() return shouldPlayDangerMusic end
    match.soundCoordinator:setMusic(TrackRecorder.createTrack(tracks, "stage"), true)

    runFrames(match, COUNTDOWN_END - 1)
    assertEqual(#tracks.events, 0, "What the music did in the countdown")
    runFrames(match, 1)
    shouldPlayDangerMusic = true
    runFrames(match, 5)
    match:togglePause()
    match:togglePause()
    shouldPlayDangerMusic = false
    runFrames(match, 5)
    shouldPlayDangerMusic = true
    runFrames(match, 1)
    stack.engine:setGameOver()
    runFrames(match, 1)
    assertEqual(table.concat(tracks.events, ", "), "start stage, danger stage, pause stage, start stage, normal stage, danger stage",
                "What the music did")
    match:deinit()
  end)
  logger.trace("passed test testTheMusicFollowsTheMatch")
end

-- A match caught up with from the middle of it is silent until then
local function testTheMusicWaitsWhileTheGameIsSilent()
  TrackRecorder.run({}, function(tracks)
    local match = IdleMatchTestingUtils.createIdleMatch(2, nil, nil, true)
    match.soundCoordinator:setMusic(TrackRecorder.createTrack(tracks, "stage"), true)
    GAME.muteSound = true
    runFrames(match, COUNTDOWN_END + 20)
    assertEqual(#tracks.events, 0, "What the music did while the game was silent")
    GAME.muteSound = false
    runFrames(match, 1)
    assertEqual(table.concat(tracks.events, ", "), "start stage", "What the music did")
    match:deinit()
  end)
  logger.trace("passed test testTheMusicWaitsWhileTheGameIsSilent")
end

-- Runs the test with a match whose characters write down the attacks and taunts they are heard with
---@param playerCount integer
---@param localPlayers integer[]?
---@param test fun(match: ClientMatch, sounds: string[])
local function withRecordedCharacters(playerCount, localPlayers, test)
  TrackRecorder.run({}, function()
    local match = IdleMatchTestingUtils.createIdleMatch(playerCount, localPlayers)
    local sounds = {}
    for i, stack in ipairs(match.stacks) do
      stack.character = setmetatable({
        playAttackSfx = function(_, attack) sounds[#sounds + 1] = i .. ":" .. attack.size end,
        playTaunt = function() sounds[#sounds + 1] = i .. ":taunt" end,
        popfx_style = "none",
      }, {__index = stack.character})
    end
    runFrames(match, 10)
    test(match, sounds)
    match:deinit()
  end)
end

---@param match ClientMatch
---@param attackerIndex integer
---@param comboSize integer
local function attackWithCombo(match, attackerIndex, comboSize)
  local engine = match.stacks[attackerIndex].engine
  engine:emitSignal("matched", engine, {row = 1, column = 1}, false, comboSize, 0, 0)
  TeamMatchTestingUtils.sendCombo(engine, comboSize - 1)
end

-- The third player attacks the first one first, the second one the third
local function testAmongManyOnlyAttacksOfOrOnALocalStackAreHeard()
  withRecordedCharacters(3, {1}, function(match, sounds)
    attackWithCombo(match, 3, 5)
    attackWithCombo(match, 2, 6)
    attackWithCombo(match, 1, 7)
    runFrames(match, 5)
    assertEqual(table.concat(sounds, " "), "1:7 3:5", "The attacks heard")
  end)
  logger.trace("passed test testAmongManyOnlyAttacksOfOrOnALocalStackAreHeard")
end

local function testAnAttackIsHeardOnceItIsAimedAtALocalStack()
  withRecordedCharacters(3, {1}, function(match, sounds)
    attackWithCombo(match, 2, 6)
    runFrames(match, 5)
    assertEqual(#sounds, 0, "The attacks heard while aimed at the third player")
    match.stacks[3].engine:setGameOver()
    runFrames(match, 5)
    assertEqual(table.concat(sounds, " "), "2:6", "The attacks heard")
  end)
  logger.trace("passed test testAnAttackIsHeardOnceItIsAimedAtALocalStack")
end

local function testAnAttackHeardAlreadyIsSilentWhenItIsAimedAnew()
  withRecordedCharacters(4, {1, 2}, function(match, sounds)
    attackWithCombo(match, 4, 5)
    runFrames(match, 5)
    match.stacks[1].engine:setGameOver()
    runFrames(match, 5)
    assertEqual(table.concat(sounds, " "), "4:5", "The attacks heard")
  end)
  logger.trace("passed test testAnAttackHeardAlreadyIsSilentWhenItIsAimedAnew")
end

local function testAnAttackIsNotHeardAgainAfterARollback()
  withRecordedCharacters(3, {1}, function(match, sounds)
    attackWithCombo(match, 3, 5)
    runFrames(match, 10)
    assert(match.engine:rollbackToFrame(match.stacks[3].engine, match.stacks[3].engine.clock - 3))
    runFrames(match, 10)
    assertEqual(table.concat(sounds, " "), "3:5", "The attacks heard")
  end)
  logger.trace("passed test testAnAttackIsNotHeardAgainAfterARollback")
end

-- The first player runs ahead of the other, whose combo arrives after the frame it should have landed on
local function testGarbageThatARollbackLandsIsHeardOnce()
  withRecordedCharacters(2, {1}, function(match, sounds)
    local stack, attacker = match.stacks[1], match.stacks[2]
    stack.character = setmetatable({
      playGarbageLandSfx = function() sounds[#sounds + 1] = "landed" end,
    }, {__index = stack.character})
    TeamMatchTestingUtils.sendCombo(attacker.engine, 3)
    for _ = 1, 200 do
      stack.engine:receiveConfirmedInput(KeyDataEncoding.idle)
      match:run()
    end
    assertEqual(#sounds, 0, "The landings heard before the combo arrived")
    while #sounds == 0 and attacker.engine.clock < 200 do
      runFrames(match, 1)
    end
    assert(stack.engine.rollbackCount > 0, "the combo didn't roll the first player back")
    assertEqual(table.concat(sounds, " "), "landed", "The landings heard")
    assert(match.engine:rollbackToFrame(stack.engine, attacker.engine.clock))
    runFrames(match, 5)
    assertEqual(table.concat(sounds, " "), "landed", "The landings heard after another rollback")
  end)
  logger.trace("passed test testGarbageThatARollbackLandsIsHeardOnce")
end

local function testAmongManyOnlyTheLocalStacksOrTheFirstAreHeardInFull()
  for _, case in ipairs({
    {playerCount = 2, heard = "1 2"},
    {playerCount = 3, heard = "1"},
    {playerCount = 6, localPlayers = {2, 4}, heard = "2 4"},
  }) do
    withRecordedCharacters(case.playerCount, case.localPlayers, function(match, sounds)
      local heard, heardInDanger = {}, {}
      for i, stack in ipairs(match.stacks) do
        match.soundCoordinator:playTaunt(stack, "up", 1)
        if match.soundCoordinator:isHeardInFull(stack) then
          heard[#heard + 1] = i
        end
        stack.danger_music = true
        if match.soundCoordinator:shouldPlayDangerMusic() then
          heardInDanger[#heardInDanger + 1] = i
        end
        stack.danger_music = false
      end
      assertEqual(table.concat(heard, " "), case.heard, "The stacks heard in full of " .. case.playerCount)
      assertEqual(table.concat(heardInDanger, " "), case.heard, "The stacks that turn the music to danger of " .. case.playerCount)
      assertEqual(#sounds, #heard, "The taunts heard of " .. case.playerCount)
    end)
  end
  logger.trace("passed test testAmongManyOnlyTheLocalStacksOrTheFirstAreHeardInFull")
end

logger.info("running MatchSoundCoordinatorTests")
testTheCountdownIsHeard()
testEveryStackGoingOutIsHeardOnce()
testAStackGoingOutAgainAfterARewindIsHeardAgain()
testOnlyAWinnerIsHeardAtTheEnd()
testTheMusicFollowsTheMatch()
testTheMusicWaitsWhileTheGameIsSilent()
testAmongManyOnlyAttacksOfOrOnALocalStackAreHeard()
testAnAttackIsHeardOnceItIsAimedAtALocalStack()
testAnAttackHeardAlreadyIsSilentWhenItIsAimedAnew()
testAnAttackIsNotHeardAgainAfterARollback()
testGarbageThatARollbackLandsIsHeardOnce()
testAmongManyOnlyTheLocalStacksOrTheFirstAreHeardInFull()
