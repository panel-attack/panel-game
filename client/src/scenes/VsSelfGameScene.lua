local GameBaseScene = require("client.src.scenes.GameBaseScene")
local class = require("common.lib.class")

-- Scene for an endless mode instance of the game
local VsSelfGameScene = class(
  function (self, sceneParams)
  end,
  GameBaseScene
)

VsSelfGameScene.name = "VsSelfGameScene"

function VsSelfGameScene:customLoad()
  self.match:connectSignal("matchEnded", self, self.onMatchEnded)
end

---@param match ClientMatch
function VsSelfGameScene:onMatchEnded(match)
  local P1 = match.stacks[1]
  if match:hasLocalPlayer() and P1.level then
    GAME.scores:saveVsSelfScoreForLevel(P1.analytic.data.sent_garbage_lines, P1.level)
  end
end

return VsSelfGameScene