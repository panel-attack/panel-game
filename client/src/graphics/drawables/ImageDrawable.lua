local class = require("common.lib.class")
local Drawable = require("client.src.graphics.drawables.Drawable")
local GraphicsUtil = require("client.src.graphics.graphics_util")

-- A drawable that draws an image: stretched to its size through its scale, or with a repeat wrap tiled over its size, where it
-- can scroll. Its texture is its image, or the atlas page its image was packed onto with its quad the image's region there, and
-- is nil once AnimationBaker drew it into a run image. A repeated image keeps its own texture, its quad the area it tiles over.
---@class ImageDrawable : Drawable
---@field tint number[] the red, green and blue its image is multiplied by
---@field isRepeated boolean? whether its image tiles over its size
---@field scrollX number? how far a repeated image's tiles are moved left, in the image's pixels
---@field scrollY number? how far a repeated image's tiles are moved up
---@overload fun(data: table, parent: Drawable?, texture: love.Texture): ImageDrawable
local ImageDrawable = class(
---@param self ImageDrawable
---@param data table the node as the animation file writes it, with no ref left to resolve
---@param parent Drawable? the drawable it is a child of
---@param texture love.Texture the image the node's filePath names, or the one code gave the node
function(self, data, parent, texture)
  self:readDrawingFields(data)
  self.texture = texture
  self.tint = data.tint or {1, 1, 1}
  local textureWidth, textureHeight = texture:getDimensions()
  if data.wrap == "repeat" then
    -- a repeated image tiles over its size instead of stretching to it
    self.width = self.width or textureWidth
    self.height = self.height or textureHeight
    self.isRepeated = true
    self.scrollX = 0
    self.scrollY = 0
    self.quad = love.graphics.newQuad(self.scrollX, self.scrollY, self.width, self.height, textureWidth, textureHeight)
  else
    if self.width then
      self.xScale = self.width / textureWidth
    end
    self.width = textureWidth
    if self.height then
      self.yScale = self.height / textureHeight
    end
    self.height = textureHeight
  end
end,
Drawable)

ImageDrawable.KIND = "image"
-- texture is an image that's already loaded, which data made in code gives in place of a filePath
ImageDrawable.FIELDS = {"filePath", "texture", "wrap", "tint", unpack(Drawable.DRAWING_FIELDS)}
ImageDrawable.DEFAULT_PIVOT = "center"

-- Only an image that draws the same pixels whatever is behind it. A repeated image tiles over its size through its quad, which
-- drawing it into a run image doesn't.
---@return boolean
function ImageDrawable:canBeBaked()
  return not self.isRepeated and not self.stencil and GraphicsUtil.isDefaultBlendMode(self.blendMode, self.alphaMode)
end

-- Draws the image at the origin in its tint and alpha, or nothing once it was drawn into a run image
function ImageDrawable:drawSelf()
  if not self.texture then
    return
  end
  love.graphics.setColor(self.tint[1], self.tint[2], self.tint[3], self.alpha)
  local quad = self.quad
  if quad then
    if self.isRepeated then
      -- whole pixels, so the scrolling image's edges stay sharp
      quad:setViewport(math.floor(self.scrollX), math.floor(self.scrollY), self.width, self.height)
    end
    love.graphics.draw(self.texture, quad, 0, 0)
  else
    love.graphics.draw(self.texture, 0, 0)
  end
end

return ImageDrawable
