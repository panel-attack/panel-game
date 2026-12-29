local class = require("common.lib.class")
local ShapeDrawable = require("client.src.graphics.drawables.ShapeDrawable")

-- A filled ellipse touching the four sides of its size, the drawable of a node with the type "Circle": a circle when its width
-- and height are equal
---@class CircleDrawable : ShapeDrawable
---@overload fun(data: table, parent: Drawable?): CircleDrawable
local CircleDrawable = class(
function()
end,
ShapeDrawable)

CircleDrawable.KIND = "Circle"
-- a circle has no field of its own
CircleDrawable.FIELDS = {}

-- Draws the ellipse over its size, in the color already set
function CircleDrawable:drawShape()
  love.graphics.ellipse("fill", self.width / 2, self.height / 2, self.width / 2, self.height / 2)
end

return CircleDrawable
