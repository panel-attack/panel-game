local CustomRun = require("client.src.CustomRun")
local logger = require("common.lib.logger")

local FRAME_RATE = CustomRun.FRAME_RATE

-- Runs five minutes of frames on a clock of the test's own, whose events take a different time each frame
---@param longestEventSeconds number
---@param lateSeconds number how late every 20th frame starts
---@return number framesAhead of real time, negative if behind
local function runUnevenFrames(longestEventSeconds, lateSeconds)
  local frameCount = 60 * 60 * 5
  local now = 0
  local getTime, sleep = love.timer.getTime, love.timer.sleep
  local leftoverTime, previousSleepEnd = leftover_time, CustomRun.runMetrics.previousSleepEnd
  love.timer.getTime = function()
    now = now + 0.00001
    return now
  end
  love.timer.sleep = function(seconds) now = now + seconds end
  leftover_time = FRAME_RATE / 4
  CustomRun.runMetrics.previousSleepEnd = 0

  local random = love.math.newRandomGenerator(1)
  local lastStep = 0
  for i = 1, frameCount do
    now = now + random:random() * longestEventSeconds
    if i % 20 == 0 then
      now = now + lateSeconds
    end
    CustomRun.updateLeftoverTime(now - lastStep)
    lastStep = now
    CustomRun.sleep()
  end

  love.timer.getTime, love.timer.sleep = getTime, sleep
  leftover_time, CustomRun.runMetrics.previousSleepEnd = leftoverTime, previousSleepEnd
  return frameCount - now / FRAME_RATE
end

-- The server takes a client that is too far ahead of or behind the match's clock out of an online match
local function testUnevenFramesKeepToRealTime()
  for _, longestEventSeconds in ipairs({0, 0.002, 0.005, 0.008}) do
    for _, lateSeconds in ipairs({0, 0.008, 0.014}) do
      local framesAhead = runUnevenFrames(longestEventSeconds, lateSeconds)
      assert(math.abs(framesAhead) < 2, string.format("events of up to %.3f s and frames %.3f s late put the game %.1f frames ahead",
        longestEventSeconds, lateSeconds, framesAhead))
    end
  end
  logger.trace("passed test testUnevenFramesKeepToRealTime")
end

-- Catching up with all of a long freeze would run many frames without a wait after it
local function testOnlyOneFrameOfALongDelayIsCaughtUp()
  local secondLongDelays = 60 * 60 * 5 / 20
  local framesBehind = -runUnevenFrames(0, 1)
  local expected = secondLongDelays * (60 - 1)
  assert(math.abs(framesBehind - expected) < 2, string.format("expected to be %d frames behind, got %.1f", expected, framesBehind))
  logger.trace("passed test testOnlyOneFrameOfALongDelayIsCaughtUp")
end

logger.info("running CustomRunTests")
testUnevenFramesKeepToRealTime()
testOnlyOneFrameOfALongDelayIsCaughtUp()
