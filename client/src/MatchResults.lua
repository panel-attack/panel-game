local BoostRule = require("common.data.BoostRule")
local InputEncoding = require("common.data.InputEncoding")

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

return MatchResults
