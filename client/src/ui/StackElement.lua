local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local ModController = require("client.src.mods.ModController")

-- StackElement is an element that draws a player stack
-- Useful for previewing stacks or other effects on the player board
---@class StackElement : UiElement
---@field stack PlayerStack?
---@field scale number
local StackElement = class(
function(self, options)
  self.scale = options.scale or 3
  self:setStack(options.stack)
end,
UiElement)

-- Shows the stack, loading its character at once if it is still loading: the stack only queued that load, and the element
-- may draw it this frame
---@param stack PlayerStack?
function StackElement:setStack(stack)
  local previousStack = self.stack
  if previousStack then
    previousStack:deinit()
  end
  
  self.stack = stack
  if stack then
    if not stack.character.fullyLoaded then
      ModController:loadModFor(stack.character, stack, true)
    end
    stack.gfxScale = self.scale
    self:setFixedSize(stack.baseWidth * self.scale, stack.baseHeight * self.scale)
    self:refreshPosition()
  end
end

function StackElement:refreshPosition()
  local stack = self.stack
  if stack then
    stack:moveToPosition(0, 0)
  end
end

function StackElement:setScale(scale)
  self.scale = scale
  local stack = self.stack
  if stack then
    stack.gfxScale = self.scale
    self:refreshPosition()
  end
end

-- Draws the stack and its effects at the element's layout rect, telling the stack its screen position
function StackElement:draw()
  local stack = self.stack
  if stack then
    local x, y = self:getScreenPos()
    love.graphics.push("transform")
    love.graphics.translate(self.layoutRect.x, self.layoutRect.y)
    stack:render(false, x, y)
    stack:renderEffects()
    love.graphics.pop()
  end
end

return StackElement