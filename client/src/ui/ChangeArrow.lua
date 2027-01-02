local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local UiElement = require("client.src.ui.UIElement")

local SIZE = 10

---@class ChangeArrowOptions : UiElementOptions
---@field pointsUp boolean
---@field color number[]

-- An arrow up or down beside a figure that rose or fell
---@class ChangeArrow : UiElement
---@field pointsUp boolean
---@field color number[]
---@overload fun(options: ChangeArrowOptions): ChangeArrow
local ChangeArrow = class(
---@param self ChangeArrow
---@param options ChangeArrowOptions
function(self, options)
  self.pointsUp = options.pointsUp
  self.color = options.color
  self:setFixedSize(SIZE, SIZE)
end, UiElement)

ChangeArrow.TYPE = "ChangeArrow"

function ChangeArrow:drawSelf()
  local tipY, baseY = SIZE, 0
  if self.pointsUp then
    tipY, baseY = baseY, tipY
  end
  GraphicsUtil.setColor(self.color[1], self.color[2], self.color[3], 1)
  love.graphics.polygon("fill", 0, baseY, SIZE, baseY, SIZE / 2, tipY)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

return ChangeArrow
