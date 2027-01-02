local BoostRule = require("common.data.BoostRule")
local InputEncoding = require("common.data.InputEncoding")
local tableUtils = require("common.lib.tableUtils")

local FRAMES_PER_MINUTE = 60 * 60

-- What a player did in a match that ended
---@class PlayerResult
---@field name string
---@field publicId PublicPlayerID
---@field isOwn boolean if it is the player of this client
---@field place integer
---@field framesSurvived integer
---@field healthLeft integer? nil if they went out
---@field garbageLinesPerMinute number without what the boost added
---@field boostLinesPerMinute number what the boost added to it
---@field boost Boost? the one they played with, nil in a room without boosts

-- Everyone's results in a match that ended
---@class MatchResults
---@field players PlayerResult[] by place
---@field hasBoosts boolean
---@field averageFramesSurvived number? what the boosts are measured against, nil if nobody played to the end
---@field averageLinesPerMinute number? likewise, with what the boosts added

local MatchResults = {}

-- Returns what the boosts are measured by, as the server does, leaving out who gave up or pressed nothing
---@param match ClientMatch
---@return table<integer, PlayerPerformance> # by stack index
function MatchResults.getPerformances(match)
  local performances = {}
  for i, stack in ipairs(match.stacks) do
    local engineStack = stack.engine
    ---@cast engineStack -SimulatedStack
    local performance = match.engine:getPerformance(i)
    if BoostRule.hasPlayedToTheEnd(assert(match.engine:getPlaceOfStack(i)), performance.healthLeft)
      and InputEncoding.hasPressedAnything(engineStack.confirmedInput, engineStack.inputMethod) then
      performances[i] = {
        framesSurvived = performance.framesSurvived,
        shareOfHealthLeft = performance.healthLeft / stack:getMaxHealth(),
        garbageLinesSent = performance.garbageLinesSent,
      }
    end
  end
  return performances
end

-- Returns what the average player the boosts are measured against reached
---@param match ClientMatch
---@return number? framesSurvived nil if nobody played to the end
---@return number? linesPerMinute
local function getAverages(match)
  local performances = MatchResults.getPerformances(match)
  if next(performances) then
    local framesSurvived, linesPerFrame = BoostRule.getAverages(performances)
    return framesSurvived, linesPerFrame * FRAMES_PER_MINUTE
  end
end

---@param match ClientMatch
---@param stack PlayerStack
---@return PlayerResult
local function createPlayerResult(match, stack)
  local player, engineStack = stack.player, stack.engine
  local performance = match.engine:getPerformance(engineStack.which)
  local garbageLinesSent = performance.garbageLinesSent
  local boost = player.boost
  if boost and boost.attackMultiplier > 1 then
    garbageLinesSent = math.min(garbageLinesSent, stack.analytic.data.sent_garbage_lines)
  end
  local healthLeft
  if engineStack.game_over_clock <= 0 then
    healthLeft = math.ceil(performance.healthLeft)
  end
  local minutesSurvived = math.max(performance.framesSurvived, 1) / FRAMES_PER_MINUTE
  return {
    name = player.name,
    publicId = player.publicId,
    isOwn = player.publicId == GAME.localPlayer.publicId,
    place = match.engine:getPlaceOfStack(engineStack.which),
    framesSurvived = performance.framesSurvived,
    healthLeft = healthLeft,
    garbageLinesPerMinute = garbageLinesSent / minutesSurvived,
    boostLinesPerMinute = (performance.garbageLinesSent - garbageLinesSent) / minutesSurvived,
    boost = boost,
  }
end

-- Returns the results of everyone in a match that ended
---@param match ClientMatch
---@return MatchResults
function MatchResults.create(match)
  local players = {}
  for i, stack in ipairs(match.stacks) do
    ---@cast stack -ChallengeModePlayerStack
    players[i] = createPlayerResult(match, stack)
  end
  local results = {
    players = players,
    hasBoosts = tableUtils.trueForAny(players, function(player) return player.boost ~= nil end)
  }
  if results.hasBoosts then
    results.averageFramesSurvived, results.averageLinesPerMinute = getAverages(match)
  end
  table.sort(players, function(a, b)
    if a.place ~= b.place then
      return a.place < b.place
    end
    return a.name < b.name
  end)
  return results
end

return MatchResults
