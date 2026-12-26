local GameBaseScene = require("client.src.scenes.GameBaseScene")
local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")

-- Scene for an endless mode instance of the game
local EndlessGameScene = class(
  function (self, sceneParams)
  end,
  GameBaseScene
)

EndlessGameScene.name = "EndlessGameScene"

function EndlessGameScene:customLoad()
  self.match:connectSignal("matchEnded", self, self.onMatchEnded)
end

---@param match ClientMatch
function EndlessGameScene:onMatchEnded(match)
  local stack = match.stacks[1]
  if match:hasLocalPlayer() and stack.difficulty then
    GAME.scores:saveEndlessScoreForLevel(stack.engine.score, stack.difficulty)
  end
end

return EndlessGameScene