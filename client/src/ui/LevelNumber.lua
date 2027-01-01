local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local WIDTH, HEIGHT = 28, 26

---@class LevelNumberOptions : UiElementOptions
---@field stack PlayerStack that is played on a level

-- The level of a stack in the theme's level numbers
---@class LevelNumber : UiElement
---@field stack PlayerStack
---@overload fun(options: LevelNumberOptions): LevelNumber
local LevelNumber = class(
---@param self LevelNumber
---@param options LevelNumberOptions
function(self, options)
  self.stack = options.stack
  local scale = self.stack.theme.level_Scale
  self:setFixedSize(WIDTH * scale, HEIGHT * scale)
end, UiElement)

LevelNumber.TYPE = "LevelNumber"
LevelNumber.WIDTH = WIDTH
LevelNumber.HEIGHT = HEIGHT

function LevelNumber:drawSelf()
  local stack = self.stack
  local atlas = stack.assets.levelAtlas
  local xScale, yScale = self.layoutRect.width / atlas.charWidth, self.layoutRect.height / atlas.charHeight
  GraphicsUtil.drawQuad(atlas.image, atlas.quads[stack.level], 0, 0, 0, xScale, yScale)
end

return LevelNumber
