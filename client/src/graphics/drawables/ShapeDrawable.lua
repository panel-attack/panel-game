local class = require("common.lib.class")
local Drawable = require("client.src.graphics.drawables.Drawable")
local tableUtils = require("common.lib.tableUtils")

-- Draws a shape over its size in one color, what every kind of shape shares; each kind extends it with a drawShape method.
---@class ShapeDrawable : Drawable
---@field width number
---@field height number
---@field color number[] its red, green and blue, each from 0 to 1
---@field drawShape fun(self: ShapeDrawable) draws the shape over its size from its origin, in the color already set
---@overload fun(data: table, parent: Drawable?): ShapeDrawable
local ShapeDrawable = class(
---@param self ShapeDrawable
---@param data table the node as the animation file writes it, with no ref left to resolve
---@param parent Drawable? the drawable it is a child of
function(self, data, parent)
  self:readDrawingFields(data)
  if data.color ~= nil and not tableUtils.isNumbers(data.color, 3) then
    self:refuse("needs a color of three numbers from 0 to 1: its red, green and blue. How opaque it is goes in alpha")
  end
  self.color = data.color or {1, 1, 1}
  self:fillParentUnlessSized(data, parent)
end,
Drawable)

-- only for the error of a class of shape that gives itself no kind
ShapeDrawable.KIND = "shape"
-- type is what picked the class
ShapeDrawable.FIELDS = {"type", "color", "inset", unpack(Drawable.DRAWING_FIELDS)}
ShapeDrawable.DEFAULT_PIVOT = "center"

-- Draws the shape in its color and alpha
function ShapeDrawable:drawSelf()
  love.graphics.setColor(self.color[1], self.color[2], self.color[3], self.alpha)
  self:drawShape()
end

return ShapeDrawable
