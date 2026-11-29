local class = require("common.lib.class")
local Drawable = require("client.src.graphics.drawables.Drawable")

-- Returns whether the value is a color as an animation file writes one: its red, green and blue
---@param value any
---@return boolean
local function isColor(value)
  return type(value) == "table" and #value == 3 and type(value[1]) == "number" and type(value[2]) == "number" and
           type(value[3]) == "number"
end

-- A drawable drawn over its size in one color and alpha, what the shapes a node's type names have in common. A class of shape
-- extends it with a drawShape method.
-- A shape whose node gives no size fills its parent, see Drawable.fillParent.
---@class ShapeDrawable : Drawable
---@field color number[] its red, green and blue, each from 0 to 1
---@field drawShape fun(self: ShapeDrawable) draws the shape over its size from its origin, in the color already set
---@overload fun(data: table, parent: Drawable?): ShapeDrawable
local ShapeDrawable = class(
---@param self ShapeDrawable
---@param data table the node as the animation file writes it, with no ref left to resolve
---@param parent Drawable? the drawable it is a child of
function(self, data, parent)
  local name = Drawable.nameOf(self.KIND, self.id)
  self:readDrawingFields(data)
  if data.color ~= nil and not isColor(data.color) then
    error("The " .. name .. " needs a color of three numbers from 0 to 1: its red, green and blue. How opaque it is goes in alpha")
  end
  self.color = data.color or {1, 1, 1}
  local size = data.size
  if not size then
    self:fillParent(parent)
  elseif not (size.width and size.height) then
    error("The " .. name .. " has a size without a " .. (size.width and "height" or "width") .. ", give both or no size to fill its parent")
  end
end,
Drawable)

-- only for the error of a class of shape that gives itself no kind
ShapeDrawable.KIND = "shape"
-- type is what picked the class
ShapeDrawable.FIELDS = {"type", "color", unpack(Drawable.DRAWING_FIELDS)}
ShapeDrawable.DEFAULT_PIVOT = "center"

-- Draws the shape in its color and alpha
function ShapeDrawable:drawSelf()
  love.graphics.setColor(self.color[1], self.color[2], self.color[3], self.alpha)
  self:drawShape()
end

return ShapeDrawable
