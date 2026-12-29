local class = require("common.lib.class")
local RectangleDrawable = require("client.src.graphics.drawables.RectangleDrawable")

local CLOCKWISE_EDGE_DX = {1, 0, -1, 0}
local CLOCKWISE_EDGE_DY = {0, 1, 0, -1}
local CORNER_AFTER_EDGE_X = {1, 1, 0, 0}
local CORNER_AFTER_EDGE_Y = {0, 1, 1, 0}
local MOST_DASH_PIECE_LENGTH = 2
local dashPoints = {}

-- Errors unless the node's field is a length above 0
---@param drawable DashedRectangleDrawable
---@param data table the node as the animation file writes it
---@param field string
---@param description string what the length is, written after the field's name in the error
local function validateLength(drawable, data, field, description)
  local length = data[field]
  if type(length) ~= "number" or length <= 0 then
    drawable:refuse("needs a " .. field .. " above 0: " .. description)
  end
end

-- A rectangle's outline drawn in dashes, the drawable of a node with the type "DashedRectangle". The dashes and the gaps between
-- them are stretched a little so they share the outline evenly, and a dash on a rounded corner bends around it.
---@class DashedRectangleDrawable : RectangleDrawable
---@field lineWidth number the width of its dashes, centered on the edges of its size
---@field dashLength number how long each dash is along the outline before it is stretched
---@field gapLength number how long the gap after each dash is before it is stretched
---@overload fun(data: table, parent: Drawable?): DashedRectangleDrawable
local DashedRectangleDrawable = class(
---@param self DashedRectangleDrawable
---@param data table the node as the animation file writes it, with no ref left to resolve
function(self, data)
  if type(data.lineWidth) ~= "number" then
    self:refuse("needs a lineWidth: the width of its dashes")
  end
  validateLength(self, data, "dashLength", "how long each dash is along its outline")
  validateLength(self, data, "gapLength", "how long the gap after each dash is")
  self.dashLength = data.dashLength
  self.gapLength = data.gapLength
end,
RectangleDrawable)

DashedRectangleDrawable.KIND = "DashedRectangle"
DashedRectangleDrawable.FIELDS = {"dashLength", "gapLength"}

-- Returns how far around its corners the outline of the rectangle's size is rounded, no more than half its width or height
---@return number
function DashedRectangleDrawable:getRadius()
  return math.min(self.cornerRadius or 0, self.width / 2, self.height / 2)
end

---@param side integer 1 for the top edge, counting clockwise
---@param width number
---@param height number
---@return number
local function getSideLength(side, width, height)
  if side % 2 == 1 then
    return width
  end
  return height
end

-- Returns the point the distance along the outline, which starts where the top edge leaves the top left corner and runs clockwise,
-- each edge followed by the corner after it
---@param distance number
---@param radius number
---@return number x
---@return number y
function DashedRectangleDrawable:getOutlinePoint(distance, radius)
  local width, height = self.width, self.height
  local cornerLength = radius * math.pi / 2
  for side = 1, 4 do
    local angle = (side - 2) * math.pi / 2
    local edgeLength = getSideLength(side, width, height) - 2 * radius
    local cornerBefore = side - 1
    if side == 1 then
      cornerBefore = 4
    end
    if distance <= edgeLength then
      return radius + CORNER_AFTER_EDGE_X[cornerBefore] * (width - 2 * radius) + radius * math.cos(angle) + distance * CLOCKWISE_EDGE_DX[side],
             radius + CORNER_AFTER_EDGE_Y[cornerBefore] * (height - 2 * radius) + radius * math.sin(angle) + distance * CLOCKWISE_EDGE_DY[side]
    end
    distance = distance - edgeLength
    if distance <= cornerLength then
      if radius > 0 then
        angle = angle + distance / radius
      end
      return radius + CORNER_AFTER_EDGE_X[side] * (width - 2 * radius) + radius * math.cos(angle),
             radius + CORNER_AFTER_EDGE_Y[side] * (height - 2 * radius) + radius * math.sin(angle)
    end
    distance = distance - cornerLength
  end
  return radius, 0
end

-- Returns the distance along the outline where the edge or corner the distance lies on ends
---@param distance number
---@param radius number
---@return number
function DashedRectangleDrawable:getOutlinePieceEnd(distance, radius)
  local cornerLength = radius * math.pi / 2
  local pieceEnd = 0
  for side = 1, 4 do
    pieceEnd = pieceEnd + getSideLength(side, self.width, self.height) - 2 * radius
    if distance < pieceEnd then
      return pieceEnd
    end
    pieceEnd = pieceEnd + cornerLength
    if distance < pieceEnd then
      return pieceEnd
    end
  end
  return pieceEnd
end

-- Draws the dashes over its size, each a line through points along the outline, in the color already set
function DashedRectangleDrawable:drawShape()
  local width, height = self.width, self.height
  if width <= 0 or height <= 0 then
    return
  end
  local radius = self:getRadius()
  local outlineLength = 2 * (width + height) - 8 * radius + 2 * math.pi * radius
  local dashCount = math.max(1, math.floor(outlineLength / (self.dashLength + self.gapLength) + 0.5))
  local period = outlineLength / dashCount
  local dashLength = period * self.dashLength / (self.dashLength + self.gapLength)
  love.graphics.setLineWidth(self.lineWidth)
  for dash = 0, dashCount - 1 do
    local from = dash * period
    local to = from + dashLength
    for i = #dashPoints, 1, -1 do
      dashPoints[i] = nil
    end
    dashPoints[1], dashPoints[2] = self:getOutlinePoint(from, radius)
    local pieceTo = math.min(to, self:getOutlinePieceEnd(from, radius))
    while pieceTo > from do
      local steps = math.ceil((pieceTo - from) / MOST_DASH_PIECE_LENGTH)
      for step = 1, steps do
        local count = #dashPoints
        dashPoints[count + 1], dashPoints[count + 2] = self:getOutlinePoint(from + (pieceTo - from) * step / steps, radius)
      end
      from = pieceTo
      pieceTo = math.min(to, self:getOutlinePieceEnd(from, radius))
    end
    love.graphics.line(dashPoints)
  end
end

return DashedRectangleDrawable
