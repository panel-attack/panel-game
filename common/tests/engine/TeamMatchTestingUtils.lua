local GameModes = require("common.data.GameModes")
local MatchRules = require("common.data.MatchRules")

-- Creates and runs matches of more than two stacks
local TeamMatchTestingUtils = {}

---@param teams integer[][]?
---@return MatchRules
function TeamMatchTestingUtils.createTeamRules(teams)
  local rules = deepcpy(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS).matchRules)
  rules.matchEndConditions = {[MatchRules.MatchEndConditions.TEAMS_ACTIVE] = 1}
  rules.teams = teams
  rules.doCountdown = false
  return rules
end

---@param match Match
---@param frameCount integer
function TeamMatchTestingUtils.runFrames(match, frameCount)
  for _ = 1, frameCount do
    match:run()
  end
end

return TeamMatchTestingUtils
