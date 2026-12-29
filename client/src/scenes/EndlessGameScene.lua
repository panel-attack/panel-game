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
  if match.players[1].stack.difficulty then
    GAME.scores:saveEndlessScoreForLevel(match.players[1].stack.engine.score, match.players[1].stack.difficulty)
  end
end

return EndlessGameScene