local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local FONT_SIZE = 10
local PLAIN_OUTLINE_COLOR = {0.03, 0.04, 0.12, 0.9}
local PICTURE_MIDDLE = {0.5, 0.5}
local SHINE_OVERHANG_IN_TEXT_HEIGHTS = 0.8
---@param position number in points
---@return number # the position on the canvas's pixel grid nearest it, in points
local function snapToPixel(position)
  local scale = GAME.globalCanvas:getDPIScale()
  return math.round(position * scale) / scale
end

local SHIMMER_SHADER = love.graphics.newShader([[
  varying vec2 textPosition;
  #ifdef VERTEX
  vec4 position(mat4 transformProjection, vec4 vertexPosition)
  {
    textPosition = vertexPosition.xy;
    return transformProjection * vertexPosition;
  }
  #endif
  #ifdef PIXEL
  uniform vec3 topColor;
  uniform vec3 bottomColor;
  uniform float textHeight;
  uniform float shineX;
  vec4 effect(vec4 color, Image tex, vec2 texCoord, vec2 screenCoord)
  {
    float down = clamp((textPosition.y - textHeight * 0.25) / (textHeight * 0.55), 0.0, 1.0);
    vec3 shade = mix(topColor, bottomColor, smoothstep(0.1, 0.95, down));
    float slantedX = textPosition.x + (textPosition.y - textHeight * 0.25) * 0.45;
    float shine = exp(-pow((slantedX - shineX) / (textHeight * 0.2), 2.0)) * 0.85;
    return vec4(mix(shade, vec3(1.0), shine), Texel(tex, texCoord).a * color.a);
  }
  #endif
]])

-- The colors of a text that shimmers: metal that shades from its top color down to its bottom color, outlined, with a shine
-- sweeping across it
---@class ShimmerColors
---@field top number[] the red, green and blue, from 0 to 1, of the letters' tops
---@field bottom number[] the red, green and blue of the letters' bottoms
---@field outline number[] the red, green and blue of the line around the letters

---@class LeagueRatingCaptionOptions : UiElementOptions
---@field rating number the player's rating in versus
---@field leagueName string? the name of the rating's league, nil when the server sent no league ladder
---@field fontSize integer? the rating's font size, 10 to fit a picture 32 high when nil

-- A player's rating over the circle of their league's picture, shimmering in the colors the theme gives that picture, or outlined
-- plainly in the middle of the picture's room when they have no league. The middle of its digits' ink sits on the circle's middle
-- to the pixel, wherever the layout's rounding put the label.
---@class LeagueRatingCaption : IconCaption
---@field middle number[] where over its parent, the picture or its room, the rating's middle is, as fractions of its width and
--- height
---@field label Label the rating
---@field colors ShimmerColors? the colors the rating shimmers in, nil without a league
---@field shineSeconds number how far into its sweep the shine is
---@overload fun(options: LeagueRatingCaptionOptions): LeagueRatingCaption
local LeagueRatingCaption = class(
---@param self LeagueRatingCaption
---@param options LeagueRatingCaptionOptions
function(self, options)
  self:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.FIT})
  self:setLayoutRule("floating", Layout.floatAt("centerCenter"))
  self.middle = PICTURE_MIDDLE
  local layout = nil
  if options.leagueName then
    layout = GAME.theme:getLeaguePictureLayout(options.leagueName)
  end
  if layout then
    self.colors = layout.textColors
    self.middle = layout.circleMiddle
  end
  self.shineSeconds = 0
  self.label = Label({text = tostring(options.rating), translate = false, fontSize = options.fontSize or FONT_SIZE},
                     Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL)
  local colors = self.colors
  if colors then
    local outline = colors.outline
    self.label:setOutlineColor({outline[1], outline[2], outline[3], 1})
    self.label:setTextShader(SHIMMER_SHADER)
  else
    self.label:setOutlineColor(PLAIN_OUTLINE_COLOR)
  end
  self:addChild(self.label)
end, UIElement)

LeagueRatingCaption.TYPE = "LeagueRatingCaption"
LeagueRatingCaption.SHINE_SWEEP_SECONDS = 2.6
LeagueRatingCaption.SHIMMER_SHADER = SHIMMER_SHADER

---@param dt number seconds since the last update
function LeagueRatingCaption:updateSelf(dt)
  self.shineSeconds = (self.shineSeconds + dt) % LeagueRatingCaption.SHINE_SWEEP_SECONDS
end

-- Returns how far across the text the middle of the shine is, in the text's own units: it eases from left of the text to right of
-- it, over the text's middle halfway through its sweep
---@return number
function LeagueRatingCaption:getShineX()
  local progress = self.shineSeconds / LeagueRatingCaption.SHINE_SWEEP_SECONDS
  local eased
  if progress < 0.5 then
    eased = 2 * progress * progress
  else
    eased = 1 - (2 - 2 * progress) ^ 2 / 2
  end
  local height = self.label.drawable:getHeight()
  return -SHINE_OVERHANG_IN_TEXT_HEIGHTS * height + eased * (self.label.drawable:getWidth() + 2 * SHINE_OVERHANG_IN_TEXT_HEIGHTS * height)
end

---@return number x
---@return number y # the middle of the rating's ink in points from where its label draws its text
function LeagueRatingCaption:getInkCenter()
  return GraphicsUtil.getTextInkCenter(self.label:getFont(), self.label.shownText)
end

---@return number x
---@return number y # how far the rating is drawn from where its label puts it, so its ink's middle is on the middle the caption
--- names over its parent, both on the pixel grid
function LeagueRatingCaption:getTextShift()
  local parentX, parentY = self.parent:getScreenPos()
  local middleX = parentX + self.middle[1] * self.parent.layoutRect.width
  local middleY = parentY + self.middle[2] * self.parent.layoutRect.height
  local labelX, labelY = self.label:getScreenPos()
  local textX = labelX + math.round(self.label:getTextX())
  local textY = labelY + math.round(self.label.paddingTop)
  local inkX, inkY = self:getInkCenter()
  return snapToPixel(middleX - inkX) - textX, snapToPixel(middleY - inkY) - textY
end

-- Draws the rating shifted onto its middle, see getTextShift
function LeagueRatingCaption:drawChildren()
  love.graphics.push("transform")
  love.graphics.translate(self:getTextShift())
  UIElement.drawChildren(self)
  love.graphics.pop()
end

-- Gives the shimmer shader this text's colors and shine, as its label draws right after
function LeagueRatingCaption:drawSelf()
  local colors = self.colors
  if colors then
    local shader = SHIMMER_SHADER
    shader:send("topColor", colors.top)
    shader:send("bottomColor", colors.bottom)
    shader:send("textHeight", self.label.drawable:getHeight())
    shader:send("shineX", self:getShineX())
  end
end

return LeagueRatingCaption
