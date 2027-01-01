local GraphicsUtil = require("client.src.graphics.graphics_util")
local StackLayout = require("client.src.graphics.StackLayout")
local util = require("common.lib.util")

local PLATE_COLOR = {0.06, 0.07, 0.2}

---@class HealthColors
---@field remaining number[] of the part of the health a stack still has
---@field lost number[]

---@type HealthColors
local HIGH_HEALTH_COLORS = {remaining = {0.07, 0.48, 0.21}, lost = {0.04, 0.14, 0.09}}
---@type HealthColors
local HALF_HEALTH_COLORS = {remaining = {0.7, 0.36, 0}, lost = {0.18, 0.1, 0.02}}
---@type HealthColors
local LOW_HEALTH_COLORS = {remaining = {0.81, 0.07, 0.13}, lost = {0.21, 0.02, 0.06}}

-- Draws the plates that a match writes on, and how much health is left on them.
---@class MatchPlates
---@field FRAME_EDGE number how wide the frame around a plate is, at a gfxScale of 1
local MatchPlates = {}

MatchPlates.FRAME_EDGE = 3.3

local framePartQuad = love.graphics.newQuad(0, 0, 1, 1, 1, 1)

-- Returns how much of its health a stack has left, from 0 to 1.
---@param stack ClientStack
---@return number
local function getHealthShare(stack)
  return util.bound(0, stack.engine.health / stack:getMaxHealth(), 1)
end

-- Returns the colors that show how close a stack is to running out of health
---@param share number of the health that is left, from 0 to 1
---@return HealthColors
local function getHealthColors(share)
  if share > 0.5 then
    return HIGH_HEALTH_COLORS
  elseif share > 0.25 then
    return HALF_HEALTH_COLORS
  end
  return LOW_HEALTH_COLORS
end

-- Draws the upper end of the stack's frame around an area, turned around for its lower edge and stretched in the middle.
---@param stack ClientStack
---@param x number
---@param y number
---@param width number at least that of the stack
---@param height number
local function drawFrameAround(stack, x, y, width, height)
  local frame = stack.assets.frame
  local imageWidth, imageHeight = frame:getDimensions()
  local halfWidth = StackLayout.BOARD_WIDTH * stack.gfxScale / 2
  local scale = 2 * halfWidth / imageWidth
  local quadHeight = height / 2 / scale
  for _, edge in ipairs({{y = y, yScale = scale}, {y = y + height, yScale = -scale}}) do
    framePartQuad:setViewport(0, 0, imageWidth / 2, quadHeight, imageWidth, imageHeight)
    GraphicsUtil.drawQuad(frame, framePartQuad, x, edge.y, 0, scale, edge.yScale)
    framePartQuad:setViewport(imageWidth / 2, 0, imageWidth / 2, quadHeight, imageWidth, imageHeight)
    GraphicsUtil.drawQuad(frame, framePartQuad, x + width - halfWidth, edge.y, 0, scale, edge.yScale)
    local middleWidth = width - 2 * halfWidth
    if middleWidth > 0 then
      framePartQuad:setViewport(imageWidth / 2 - 1, 0, 2, quadHeight, imageWidth, imageHeight)
      GraphicsUtil.drawQuad(frame, framePartQuad, x + halfWidth, edge.y, 0, middleWidth / 2, edge.yScale)
    end
  end
end

-- Draws a plate with the stack's own frame around it
---@param stack ClientStack whose frame is drawn around it
---@param x number
---@param y number
---@param width number at least that of the stack
---@param height number
function MatchPlates.drawFramedPlate(stack, x, y, width, height)
  local scale = stack.gfxScale
  GraphicsUtil.drawRectangle("fill", x + scale, y + scale, width - 2 * scale, height - 2 * scale, unpack(PLATE_COLOR))
  drawFrameAround(stack, x, y, width, height)
end

-- Draws a framed plate that empties with the stack's health, towards the side of the screen the stack is on.
---@param stack ClientStack
---@param x number
---@param y number
---@param width number
---@param height number
function MatchPlates.drawHealthPlate(stack, x, y, width, height)
  local share = getHealthShare(stack)
  local colors = getHealthColors(share)
  local inset = 2 * stack.gfxScale
  local innerWidth, innerHeight = width - 2 * inset, height - 2 * inset
  local leftX = x + inset
  if stack.mirror_x == -1 then
    leftX = leftX + innerWidth * (1 - share)
  end
  GraphicsUtil.drawRectangle("fill", x + inset, y + inset, innerWidth, innerHeight, unpack(colors.lost))
  GraphicsUtil.drawRectangle("fill", leftX, y + inset, innerWidth * share, innerHeight, unpack(colors.remaining))
  drawFrameAround(stack, x, y, width, height)
end

return MatchPlates
