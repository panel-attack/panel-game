local GameBaseScene = require("client.src.scenes.GameBaseScene")
local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")

-- Scene for an time attack mode instance of the game
local TimeAttackGameScene = class(
  function (self, sceneParams)
  end,
  GameBaseScene
)

TimeAttackGameScene.name = "TimeAttackGameScene"

function TimeAttackGameScene:customLoad()
  self.match:connectSignal("matchEnded", self, self.onMatchEnded)
end

---@param match ClientMatch
function TimeAttackGameScene:onMatchEnded(match)
  local stack = match.stacks[1]
  if match:hasLocalPlayer() and stack.difficulty then
    GAME.scores:saveTimeAttack1PScoreForLevel(stack.engine.score, stack.difficulty)
  end
end

return TimeAttackGameScene