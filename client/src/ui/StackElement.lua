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
  if self.stack then
    self.stack:deinit()
  end
  
  self.stack = stack
  if self.stack then
    if not self.stack.character.fullyLoaded then
      ModController:loadModFor(self.stack.character, self.stack, true)
    end
    self.stack.gfxScale = self.scale
    self:setFixedSize(self.stack.baseWidth * self.scale, self.stack.baseHeight * self.scale)
    self:refreshPosition()
  end
end

function StackElement:refreshPosition()
  if self.stack then
    self.stack:moveToPosition(0, 0)
  end
end

function StackElement:setScale(scale)
  self.scale = scale
  if self.stack then
    self.stack.gfxScale = self.scale
    self:refreshPosition()
  end
end

-- Draws the stack and its effects at the element's layout rect, telling the stack its screen position
function StackElement:draw()
  if self.stack then
    local x, y = self:getScreenPos()
    love.graphics.push("transform")
    love.graphics.translate(self.layoutRect.x, self.layoutRect.y)
    self.stack:render(false, x, y)
    self.stack:renderEffects()
    love.graphics.pop()
  end
end

return StackElement