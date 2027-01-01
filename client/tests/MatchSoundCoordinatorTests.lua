local IdleMatchTestingUtils = require("client.tests.IdleMatchTestingUtils")
local TrackRecorder = require("client.tests.TrackRecorder")
local SoundController = require("client.src.music.SoundController")
local TestUtils = require("common.tests.TestUtils")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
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
    local match = IdleMatchTestingUtils.createIdleMatch(playerCount, true)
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
  withRecordedSounds(2, function(match, sounds)
    runFrames(match, COUNTDOWN_END)
    local soundCount = #sounds
    match.stacks[1].engine:setGameOver()
    match.stacks[2].engine:setGameOver()
    runFrames(match, 5)
    assertEqual(table.concat(sounds, ", ", soundCount + 1), "188 game over, 188 game over", "The sounds of both going out")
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
    local match = IdleMatchTestingUtils.createIdleMatch(2, true)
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
    assertEqual(table.concat(tracks.events, ", "), "start stage, danger stage, pause stage, start stage, normal stage",
                "What the music did")
    match:deinit()
  end)
  logger.trace("passed test testTheMusicFollowsTheMatch")
end

-- A match caught up with from the middle of it is silent until then
local function testTheMusicWaitsWhileTheGameIsSilent()
  TrackRecorder.run({}, function(tracks)
    local match = IdleMatchTestingUtils.createIdleMatch(2, true)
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

logger.info("running MatchSoundCoordinatorTests")
testTheCountdownIsHeard()
testEveryStackGoingOutIsHeardOnce()
testAStackGoingOutAgainAfterARewindIsHeardAgain()
testOnlyAWinnerIsHeardAtTheEnd()
testTheMusicFollowsTheMatch()
testTheMusicWaitsWhileTheGameIsSilent()
