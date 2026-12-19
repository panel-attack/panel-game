local PATH = (...):gsub('%.[^%.]+$', '')
local Button = require(PATH .. ".Button")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

---@class ImageButtonOptions : ButtonOptions
---@field image love.Texture shown on the button; a fixed width and height size the button and image, else the image's size

-- A button that shows an image fitted inside its padding, as large as the image unless given a fixed width and height.
---@class ImageButton : Button
---@field imageContainer ImageContainer The container holding the image
local ImageButton = class(function(self, options)
  assert(options.image, "ImageButton requires an image")

  local imageWidth = Layout.fixedLength(self.layoutRules, "horizontal") or options.image:getWidth()
  local imageHeight = Layout.fixedLength(self.layoutRules, "vertical") or options.image:getHeight()

  self.imageContainer = ImageContainer({
    image = options.image,
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, childAlignment = Layout.CENTER},
  })

  self:setLayoutRule("sizing", Layout.fixedSize(imageWidth, imageHeight))
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self:addChild(self.imageContainer)
end, Button)

ImageButton.TYPE = "ImageButton"
ImageButton.uiStyle = "ImageButton"

return ImageButton
