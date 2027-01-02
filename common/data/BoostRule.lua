local util = require("common.lib.util")

-- What a player did in a match
---@class PlayerPerformance
---@field framesSurvived integer
---@field shareOfHealthLeft number of the health they started with, from 0 to 1
---@field garbageLinesSent number

-- What makes up for how strong a player is
---@class Boost
---@field healthMultiplier number how many times the usual health they start with
---@field attackMultiplier number how many times the usual garbage their attacks send
---@field extraHealth integer? the health added to the usual one, in a match whose players get it in place of a multiple

local MOST_CHANGE = 1.4
local MOST_TIMES_SURVIVED_LONGER = 4
local LEAST_GARBAGE_LINES = 0.5

-- How a match changes boosts: whoever did much better or worse than the average player is moved part of the way back to them.
-- A boost only ever adds to the health and attacks the host of the room gives a player, and shrinks back to none.
local BoostRule = {
  MOST_HEALTH_MULTIPLIER = 10,
  MOST_ATTACK_MULTIPLIER = 3,
  LEAST_TIMES_AVERAGE_UNCHANGED = 0.75,
  MOST_TIMES_AVERAGE_UNCHANGED = 1.25,
}

-- Returns if a player went out or won, so how they did can be compared, instead of giving up
---@param place integer
---@param healthLeft number
---@return boolean
function BoostRule.hasPlayedToTheEnd(place, healthLeft)
  return place == 1 or healthLeft <= 0
end

-- Returns how long a player survived. One who was still in would have gone on until their health ran out as fast as before.
---@param performance PlayerPerformance
---@return number frames
function BoostRule.estimateFramesSurvived(performance)
  return performance.framesSurvived / math.max(1 - performance.shareOfHealthLeft, 1 / MOST_TIMES_SURVIVED_LONGER)
end

-- Returns how much garbage a player sent for the time they were in
---@param performance PlayerPerformance
---@return number garbageLinesPerFrame
function BoostRule.getAttackRate(performance)
  return math.max(performance.garbageLinesSent, LEAST_GARBAGE_LINES) / math.max(performance.framesSurvived, 1)
end

-- Returns the average of what the function returns for each player. It is the geometric mean, which is as many times the lowest of
-- two values as the highest is times it.
---@param performances table<any, PlayerPerformance>
---@param getValue fun(performance: PlayerPerformance): number
---@return number # 1 without players
local function getAverage(performances, getValue)
  local sumOfLogarithms, count = 0, 0
  for _, performance in pairs(performances) do
    sumOfLogarithms = sumOfLogarithms + math.log(math.max(getValue(performance), 1e-6))
    count = count + 1
  end
  return math.exp(sumOfLogarithms / math.max(count, 1))
end

-- Returns what the average player of a match reached, which every player is compared with
---@param performances table<any, PlayerPerformance>
---@return number framesSurvived
---@return number garbageLinesPerFrame
function BoostRule.getAverages(performances)
  return getAverage(performances, BoostRule.estimateFramesSurvived), getAverage(performances, BoostRule.getAttackRate)
end

-- Returns how many times the average a player would have reached with the changed multiplier. It is just inside of what changes
-- nothing for a player just outside of it, and the closer to the average the further away they were.
---@param timesAverage number
---@return number
local function getTimesAverageToReach(timesAverage)
  local least, most = BoostRule.LEAST_TIMES_AVERAGE_UNCHANGED, BoostRule.MOST_TIMES_AVERAGE_UNCHANGED
  if timesAverage > most then
    return 1 + (most - 1) * most / timesAverage
  elseif timesAverage < least then
    return 1 - (1 - least) * timesAverage / least
  end
  return timesAverage
end

-- Returns how many times as large a multiplier gets by a match in which the player reached the value
---@param value number
---@param average number
---@return number # 1 near the average
function BoostRule.getChange(value, average)
  local timesAverage = value / average
  local change = getTimesAverageToReach(timesAverage) / timesAverage
  return util.bound(1 / MOST_CHANGE, change, MOST_CHANGE)
end

-- Returns the boost a player has after a match, compared with the average player of it: who went out much earlier gets more
-- health, and who survived much longer loses some of what they were given. Attacks change likewise with the garbage sent.
---@param boost Boost the one they played with
---@param performance PlayerPerformance
---@param averageFrames number
---@param averageAttackRate number
---@return Boost
function BoostRule.adjustBoost(boost, performance, averageFrames, averageAttackRate)
  local health = boost.healthMultiplier * BoostRule.getChange(BoostRule.estimateFramesSurvived(performance), averageFrames)
  local attacks = boost.attackMultiplier * BoostRule.getChange(BoostRule.getAttackRate(performance), averageAttackRate)
  return {
    healthMultiplier = util.bound(1, health, BoostRule.MOST_HEALTH_MULTIPLIER),
    attackMultiplier = util.bound(1, attacks, BoostRule.MOST_ATTACK_MULTIPLIER),
  }
end

return BoostRule
