local class = require("common.lib.class")
local UiElement = require("client.src.ui.UIElement")

local POP_IN_SECONDS = 0.1
local POP_IN_SCALE = 0.95

-- An element that comes in with a quick pop: it starts a little smaller and grows about its middle to its own size.
---@class PopInElement : UiElement
---@field popScale number how large it is drawn, 1 at its own size
---@overload fun(options: UiElementOptions): PopInElement
local PopInElement = class(
---@param self PopInElement
function(self)
  self.popScale = 1
end, UiElement)
PopInElement.TYPE = "PopInElement"

---@param animator Animator the animator of the scene the element is shown in
function PopInElement:popIn(animator)
  animator:stop(self)
  self.popScale = POP_IN_SCALE
  animator:to(self, POP_IN_SECONDS, {popScale = 1}):ease("quadout")
end

function PopInElement:draw()
  local rect = self.layoutRect
  local middleX, middleY = rect.x + rect.width / 2, rect.y + rect.height / 2
  love.graphics.push("transform")
  love.graphics.translate(middleX, middleY)
  love.graphics.scale(self.popScale, self.popScale)
  love.graphics.translate(-middleX, -middleY)
  UiElement.draw(self)
  love.graphics.pop()
end

return PopInElement
