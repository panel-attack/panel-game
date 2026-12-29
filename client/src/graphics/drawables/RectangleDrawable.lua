local class = require("common.lib.class")
local ShapeDrawable = require("client.src.graphics.drawables.ShapeDrawable")

-- A rectangle over its size, the drawable of a node with the type "Rectangle": filled, or with a line width only its outline
---@class RectangleDrawable : ShapeDrawable
---@field lineWidth number? the width of its outline, centered on the edges of its size; nil for a filled rectangle
---@field cornerRadius number? the radius its corners are rounded by, nil for square corners
---@overload fun(data: table, parent: Drawable?): RectangleDrawable
local RectangleDrawable = class(
---@param self RectangleDrawable
---@param data table the node as the animation file writes it, with no ref left to resolve
function(self, data)
  self.lineWidth = data.lineWidth
  self.cornerRadius = data.cornerRadius
end,
ShapeDrawable)

RectangleDrawable.KIND = "Rectangle"
RectangleDrawable.FIELDS = {"lineWidth", "cornerRadius"}

-- Draws the rectangle's outline or fill over its size, in the color already set
function RectangleDrawable:drawShape()
  if self.lineWidth then
    love.graphics.setLineWidth(self.lineWidth)
    love.graphics.rectangle("line", 0, 0, self.width, self.height, self.cornerRadius, self.cornerRadius)
  else
    love.graphics.rectangle("fill", 0, 0, self.width, self.height, self.cornerRadius, self.cornerRadius)
  end
end

return RectangleDrawable
