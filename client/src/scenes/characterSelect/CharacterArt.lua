local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local Layout = require("client.src.ui.Layout")
local CharacterIcon = require("client.src.scenes.characterSelect.CharacterIcon")

local FADE_START_SHARE = 0.5
local FADE_END_SHARE = 0.92
local PORTRAIT_WIDTH_SHARE = 1.12
local PORTRAIT_LEFT_SHARE = -0.14
local PORTRAIT_TOP = 6
local ICON_WIDTH_SHARE = 0.5
local EDGE_WIDTH = 2
local CORNER_RADIUS = Layout.CORNER_RADIUS - EDGE_WIDTH

local FADE_SHADER = love.graphics.newShader([[
  uniform float fadeStart;
  uniform float fadeEnd;
  vec4 effect(vec4 color, Image tex, vec2 textureCoords, vec2 screenCoords)
  {
    vec4 c = Texel(tex, textureCoords) * color;
    c.a *= 1.0 - smoothstep(fadeStart, fadeEnd, textureCoords.x);
    return c;
  }
]])

-- The portrait of the character a player picked in front of the stage they picked, at the left of a card with rounded corners and
-- faded out before the card's texts begin. A pick that is random, or still loading, shows by its icon or thumbnail.
---@class CharacterArt : CharacterIcon
---@overload fun(options: CharacterIconOptions): CharacterArt
local CharacterArt = class(function()
end, CharacterIcon)
CharacterArt.TYPE = "CharacterArt"

---@return boolean # whether the player picked one character, rather than random or a bundle, and its portrait is loaded
function CharacterArt:canShowPortrait()
  local settings = self.player.settings
  return settings.characterId == settings.selectedCharacterId and characters[settings.characterId].fullyLoaded
end

---@return love.Texture
function CharacterArt:getImage()
  if self:canShowPortrait() then
    return characters[self.player.settings.characterId]:portraitImage(1)
  end
  return CharacterIcon.getImage(self)
end

---@return love.Texture? # the picture of the stage the player picked, nil for random or a bundle
function CharacterArt:getStagePicture()
  local settings = self.player.settings
  if settings.stageId ~= settings.selectedStageId then
    return nil
  end
  local stage = stages[settings.stageId]
  if stage.fullyLoaded then
    return stage.images.background
  end
  return stage.images.thumbnail
end

-- The inside of the card's edge, over the art's width, whose right end is past the fade
---@param art CharacterArt
local function drawCardInside(art)
  local width, height = art.layoutRect.width + CORNER_RADIUS, art.layoutRect.height
  love.graphics.rectangle("fill", EDGE_WIDTH, EDGE_WIDTH, width - EDGE_WIDTH, height - 2 * EDGE_WIDTH, CORNER_RADIUS, CORNER_RADIUS)
end

-- Draws the image faded out along the art's width, wherever its own sides are
---@param image love.Texture
---@param x number
---@param y number
---@param scale number
function CharacterArt:drawFaded(image, x, y, scale)
  local width = image:getWidth() * scale
  FADE_SHADER:send("fadeStart", (self.layoutRect.width * FADE_START_SHARE - x) / width)
  FADE_SHADER:send("fadeEnd", (self.layoutRect.width * FADE_END_SHARE - x) / width)
  GraphicsUtil.draw(image, x, y, 0, scale, scale)
end

function CharacterArt:drawSelf()
  local width, height = self.layoutRect.width, self.layoutRect.height
  GraphicsUtil.clipStack:pushShape(drawCardInside, self)
  local shaderBefore = love.graphics.getShader()
  love.graphics.setShader(FADE_SHADER)
  local stagePicture = self:getStagePicture()
  if stagePicture then
    local stageWidth, stageHeight = stagePicture:getDimensions()
    local scale = math.max(width / stageWidth, height / stageHeight)
    self:drawFaded(stagePicture, (width - stageWidth * scale) / 2, (height - stageHeight * scale) / 2, scale)
  end
  local image = self:getImage()
  if self:canShowPortrait() then
    self:drawFaded(image, width * PORTRAIT_LEFT_SHARE, PORTRAIT_TOP, width * PORTRAIT_WIDTH_SHARE / image:getWidth())
  end
  love.graphics.setShader(shaderBefore)
  if not self:canShowPortrait() then
    local size = width * ICON_WIDTH_SHARE
    GraphicsUtil.draw(image, (width * FADE_END_SHARE - size) / 2, (height - size) / 2, 0, size / image:getWidth(),
                      size / image:getHeight())
  end
  GraphicsUtil.clipStack:pop()
end

return CharacterArt
