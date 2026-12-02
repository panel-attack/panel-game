local ReplayGame = require("client.src.scenes.ReplayGame")
local ClientMatch = require("client.src.ClientMatch")
local ReplayV3 = require("common.data.ReplayV3")
local FileUtils = require("client.src.FileUtils")
local logger = require("common.lib.logger")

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
---@param test fun(game: ReplayGame, winner: MatchParticipant, winsBefore: integer)
local function withEndedReplayGame(test)
  local replay = ReplayV3.createFromTable(FileUtils.readJsonFile(replayPath), true)
  local match = ClientMatch.createFromReplay(replay)
  match.supportsPause = true
  match:start()
  local ok, err = pcall(function()
    local game = ReplayGame({match = match})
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

local function testRewindingFromTheEndTakesTheWinBack()
  withEndedReplayGame(function(game, winner, winsBefore)
    assert(winner.wins == winsBefore + 1, "the winner is credited with the win at the end")

    game.playbackSpeedIndex = speedIndex(game, -1)
    game:update(1 / 60)

    assert(not game.match.ended, "the rewound match runs again")
    assert(game.match:getWinners() == nil, "the rewound match has no winners yet")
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

logger.info("running ReplayGameTests")
testRewindingFromTheEndTakesTheWinBack()
testReachingTheEndAgainCreditsTheWinOnce()
testRewindingWhilePausedAtTheEndWaitsForAFrame()
