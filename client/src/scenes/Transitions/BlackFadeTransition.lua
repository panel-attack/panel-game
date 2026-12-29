local class = require("common.lib.class")
local Transition = require("client.src.scenes.Transitions.Transition")
local GraphicsUtil = require("client.src.graphics.graphics_util")

-- Fades the old scene out to black over the first half and the new one in from black over the second
---@class BlackFadeTransition : Transition
---@field easing fun(progress: number): number how dark the screen is at each point of a half
---@overload fun(startTime: number, duration: number, easing: fun(progress: number): number): BlackFadeTransition
local BlackFadeTransition = class(
---@param transition BlackFadeTransition
function(transition, startTime, duration, easing)
  transition.easing = easing
end,
Transition)

function BlackFadeTransition:draw()
  local alpha
  if self.progress < 0.5 then
    alpha = self.easing(self.progress * 2)
  else
    alpha = self.easing(self.progress * 2 - (self.progress - 0.5) * 4)
  end
  local scene = self:getDrawnScene()
  if scene then
    scene:draw()
  end
  local width, height = GAME.globalCanvas:getDimensions()
  GraphicsUtil.setColor(0, 0, 0, alpha)
  GraphicsUtil.drawRectangle("fill", 0, 0, width, height)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

-- The old scene fades out over the first half and the new one fades in over the second
---@return Scene?
function BlackFadeTransition:getDrawnScene()
  if self.progress < 0.5 then
    return self.oldScene
  else
    return self.newScene
  end
end

return BlackFadeTransition
