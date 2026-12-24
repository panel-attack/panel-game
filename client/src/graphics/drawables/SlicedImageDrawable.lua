local class = require("common.lib.class")
local Drawable = require("client.src.graphics.drawables.Drawable")

-- Returns whether the slice is four distances of 0 or more, refusing the drawable if not
---@param drawable SlicedImageDrawable
---@param slice any the slice as the animation file writes it
---@return boolean
local function isSliceValid(drawable, slice)
  if type(slice) ~= "table" or #slice ~= 4 then
    drawable:refuse("needs a slice of four numbers: how far its corners reach in from its image's left, top, right and bottom")
    return false
  end
  for _, distance in ipairs(slice) do
    if type(distance) ~= "number" or distance < 0 then
      drawable:refuse("has " .. tostring(distance) .. " in its slice, which is four distances of 0 or more")
      return false
    end
  end
  return true
end

-- Draws an image over any size by cutting it into nine pieces with its slice, so its corners keep their size while its edges and
-- middle stretch.
---@class SlicedImageDrawable : Drawable
---@field texture love.Texture the image it slices, or its atlas page; never baked, so it always has one
---@field tint number[] the red, green and blue its image is multiplied by
---@field slice number[] how far its image's corners reach in from the image's left, top, right and bottom
---@field pieceQuads love.Quad[] the nine pieces of its image, row by row from the top left
---@field shownWidths number[] how wide its image's three columns are, from the left
---@field shownHeights number[] how tall its image's three rows are, from the top
---@field piecesTexture love.Texture the texture its pieces were cut from, which the atlas can replace after it is made
---@overload fun(data: table, parent: Drawable?, texture: love.Texture?): SlicedImageDrawable
local SlicedImageDrawable = class(
---@param self SlicedImageDrawable
---@param data table the node as the animation file writes it, with no ref left to resolve
---@param parent Drawable? the drawable it is a child of
---@param texture love.Texture? the image the node's filePath names, or the one code gave the node
function(self, data, parent, texture)
  if not texture then
    self:refuse("has no filePath, so it has no image to slice")
    return
  end
  if not isSliceValid(self, data.slice) then
    return
  end
  local imageWidth, imageHeight = texture:getDimensions()
  self:readDrawingFields(data)
  self.texture = texture
  self.tint = data.tint or {1, 1, 1}
  self.slice = data.slice
  self.pieceQuads = {}
  for piece = 1, 9 do
    self.pieceQuads[piece] = love.graphics.newQuad(0, 0, imageWidth, imageHeight, imageWidth, imageHeight)
  end
  local left, top, right, bottom = self.slice[1], self.slice[2], self.slice[3], self.slice[4]
  self.shownWidths = {left, imageWidth - left - right, right}
  self.shownHeights = {top, imageHeight - top - bottom, bottom}
  self:cutPieces()
  self:fillParentUnlessSized(data, parent)
end,
Drawable)

SlicedImageDrawable.KIND = "SlicedImage"
-- type is what picked the class, and texture is an image that's already loaded, which data made in code gives in place of a filePath
SlicedImageDrawable.FIELDS = {"type", "filePath", "texture", "slice", "tint", "inset", unpack(Drawable.DRAWING_FIELDS)}
SlicedImageDrawable.DEFAULT_PIVOT = "center"

-- Points its nine piece quads at the pieces of its image in its texture, where its quad says its image is on an atlas page
function SlicedImageDrawable:cutPieces()
  local texture = self.texture
  local imageX, imageY = 0, 0
  local quad = self.quad
  if quad then
    imageX, imageY = quad:getViewport()
  end
  local textureWidth, textureHeight = texture:getDimensions()
  local shownWidths, shownHeights = self.shownWidths, self.shownHeights
  local pieceY = imageY
  for row = 1, 3 do
    local pieceX = imageX
    for column = 1, 3 do
      -- a slice reaching past the middle of its image leaves an empty middle, which is never drawn
      self.pieceQuads[(row - 1) * 3 + column]:setViewport(pieceX, pieceY, math.max(0, shownWidths[column]),
                                                          math.max(0, shownHeights[row]), textureWidth, textureHeight)
      pieceX = pieceX + shownWidths[column]
    end
    pieceY = pieceY + shownHeights[row]
  end
  self.piecesTexture = texture
end

-- Draws one piece stretched over the width at the place, unless the piece or the width is empty
---@param self SlicedImageDrawable
---@param piece integer
---@param x number
---@param y number
---@param width number
---@param shownWidth number the piece's width in the image
---@param yScale number
local function drawPiece(self, piece, x, y, width, shownWidth, yScale)
  if width > 0 and shownWidth > 0 then
    love.graphics.draw(self.texture, self.pieceQuads[piece], x, y, 0, width / shownWidth, yScale)
  end
end

-- Draws one row of the image's pieces stretched over the height at y, in the columns that start at x1, x2 and x3
---@param self SlicedImageDrawable
---@param row integer
---@param y number
---@param height number
local function drawRow(self, row, y, height, x1, x2, x3, width1, width2, width3)
  local shownHeight = self.shownHeights[row]
  if height <= 0 or shownHeight <= 0 then
    return
  end
  local yScale = height / shownHeight
  local shownWidths, firstPiece = self.shownWidths, (row - 1) * 3 + 1
  drawPiece(self, firstPiece, x1, y, width1, shownWidths[1], yScale)
  drawPiece(self, firstPiece + 1, x2, y, width2, shownWidths[2], yScale)
  drawPiece(self, firstPiece + 2, x3, y, width3, shownWidths[3], yScale)
end

-- Draws the image's nine pieces over the drawable's size from its origin, in its tint and alpha
function SlicedImageDrawable:drawSelf()
  local width, height = self.width, self.height
  if width <= 0 or height <= 0 then
    return
  end
  if self.piecesTexture ~= self.texture then
    self:cutPieces()
  end
  local left, top, right, bottom = self.slice[1], self.slice[2], self.slice[3], self.slice[4]
  -- the corners shrink together, keeping their shape, over a size too small for them
  local cornerScale = math.min(1, width / (left + right), height / (top + bottom))
  local x2, x3 = left * cornerScale, width - right * cornerScale
  local y2, y3 = top * cornerScale, height - bottom * cornerScale

  love.graphics.setColor(self.tint[1], self.tint[2], self.tint[3], self.alpha)
  drawRow(self, 1, 0, y2, 0, x2, x3, x2, x3 - x2, width - x3)
  drawRow(self, 2, y2, y3 - y2, 0, x2, x3, x2, x3 - x2, width - x3)
  drawRow(self, 3, y3, height - y3, 0, x2, x3, x2, x3 - x2, width - x3)
end

return SlicedImageDrawable
