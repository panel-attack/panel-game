local class = require("common.lib.class")
local Transition = require("client.src.scenes.Transitions.Transition")

-- The transition of a scene change that names none: it is done as soon as it starts, so the navigation stack ends it in the
-- call that changed scenes and never draws it
---@class DirectTransition : Transition
local DirectTransition = class(function(transition)
  transition.progress = 1
end,
Transition)

function DirectTransition:draw()
  local scene = self:getDrawnScene()
  if scene then
    scene:draw()
  end
end

function DirectTransition:getDrawnScene()
  return self.newScene
end

return DirectTransition
