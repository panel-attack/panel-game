local class = require("common.lib.class")
local consts = require("common.engine.consts")
local ImageContainer = require("client.src.ui.ImageContainer")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local SWEEP_SHADER = love.graphics.newShader([[
  uniform float percent;
  vec4 effect(vec4 color, Image tex, vec2 textureCoords, vec2 screenCoords)
  {
    vec4 c = Texel(tex, textureCoords) * color;
    if (textureCoords.x < percent)
    {
      return c;
    }
    float gray = (c.x + c.y + c.z) / 3.0;
    return vec4(gray, gray, gray, c.a);
  }
]])

-- The theme's super picture over a character held to super select them, colored from the left as far as the hold has come and
-- hidden before the hold counts as one.
---@class SuperSelectImage : ImageContainer
---@field progress number how far the hold has come, from 0 to 1
---@overload fun(options: ImageContainerOptions): SuperSelectImage
local SuperSelectImage = class(
---@param self SuperSelectImage
function(self)
  self.progress = 0
  self:setVisibility(false)
end, ImageContainer)
SuperSelectImage.TYPE = "SuperSelectImage"

---@param layoutRules LayoutRules
---@return SuperSelectImage
function SuperSelectImage.create(layoutRules)
  return SuperSelectImage({image = themes[config.theme].images.IMG_super, layoutRules = layoutRules})
end

-- Returns how far a hold of the seconds has come to a super select, from 0 while it can still be a plain select to 1
---@param seconds number
---@return number
function SuperSelectImage.getHoldProgress(seconds)
  local progress = (seconds - consts.SUPER_SELECTION_START) / consts.SUPER_SELECTION_DURATION
  return math.max(0, math.min(1, progress))
end

---@param seconds number how long the character has been held, 0 once it is let go
function SuperSelectImage:showHold(seconds)
  self.progress = SuperSelectImage.getHoldProgress(seconds)
  self:setVisibility(self.progress > 0)
end

function SuperSelectImage:drawSelf()
  local x, y = self:getImageRect()
  SWEEP_SHADER:send("percent", self.progress)
  GraphicsUtil.setShader(SWEEP_SHADER)
  GraphicsUtil.draw(self.image, x, y, 0, self.scale, self.scale)
  GraphicsUtil.setShader()
end

return SuperSelectImage
