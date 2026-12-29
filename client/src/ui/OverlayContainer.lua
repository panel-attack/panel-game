local class = require("common.lib.class")
local UiElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local InputSource = require("client.src.input.InputSource")
local HintBar = require("client.src.ui.HintBar")

local SCREEN_EDGE_ROOM = 12

-- Semi-transparent overlay covering its parent, the screen it is put on, that holds a centered UI element
-- Closes on click outside content area
---@class OverlayContainer : UiElement
---@field content UiElement? The centered content element
---@field onClose fun()? Callback invoked when overlay closes
---@field active boolean True when overlay is open and processing input
local OverlayContainer = class(
  function(self, options)
    options = options or {}
    local content = options.content
    self.content = content
    self.onClose = options.onClose
    self.active = false

    self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.GROW})
    self:setLayoutRule("childAlignment", Layout.CENTER)
    self:setVisibility(false)

    if content then
      self:addChild(content)
      self:centerContent(content)
    end
  end,
  UiElement, "OverlayContainer"
)

OverlayContainer.CONTENT_ROOM = {left = SCREEN_EDGE_ROOM, right = SCREEN_EDGE_ROOM, top = SCREEN_EDGE_ROOM,
                                 bottom = SCREEN_EDGE_ROOM + HintBar.HEIGHT}

-- Opens the overlay
function OverlayContainer:open()
  self.active = true
  self:setVisibility(true)
end

-- Closes the overlay
function OverlayContainer:close()
  if not self.active then
    return
  end

  self.active = false
  self:setVisibility(false)

  local onClose = self.onClose
  if onClose then
    onClose()
  end
end

-- Puts the overlay over the screen, open, with the presses on the element in it
---@param screen UiElement the root of the scene it shows over
---@param focusedElement UiElement the element of the overlay that takes the presses
function OverlayContainer:showOver(screen, focusedElement)
  screen:addChild(self)
  self:open()
  self:takePressesOver(screen)
  self:focusChild(focusedElement, InputSource.anyPlayer)
end

-- Takes the overlay off its screen without telling onClose, giving the presses back
function OverlayContainer:dismiss()
  self:givePressesBack()
  self.active = false
  self:detach()
end

-- Checks if the overlay is currently active
---@return boolean
function OverlayContainer:isActive()
  return self.active
end

-- Sets the content element for the overlay
---@param content UiElement The content to display in the center
function OverlayContainer:setContent(content)
  local previousContent = self.content
  if previousContent then
    previousContent:detach()
  end

  self.content = content
  if content then
    self:addChild(content)
    self:centerContent(content)
  end
end

-- Places the content at the overlay's center: the overlay's flow centers it, and content that floats is pinned there,
-- keeping the offset its own floating rule gave it
---@param content UiElement
function OverlayContainer:centerContent(content)
  local floating = content.layoutRules.floating
  if floating then
    local offset = floating.offset
    content:setLayoutRule("floating", Layout.floatAt("centerCenter", offset and offset.x, offset and offset.y))
  end
end

-- Draws the semi-transparent background
function OverlayContainer:drawSelf()
  if not self.active then
    return
  end

  local dimColor = GAME.theme.colors.darkTransparentBackgroundColor
  GraphicsUtil.setColor(dimColor[1], dimColor[2], dimColor[3], dimColor[4])
  GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

-- Touch handler - closes overlay if clicking outside content
---@return boolean? True to block touch event propagation
function OverlayContainer:onTouch(x, y)
  if not self.active then
    return false
  end

  local content = self.content
  if content then
    local contentX, contentY = content:getScreenPos()
    local contentRect = content.layoutRect
    local inContentBounds = x >= contentX and x < contentX + contentRect.width and
                           y >= contentY and y < contentY + contentRect.height

    if not inContentBounds then
      self:close()
      return true
    end
  end

  return true
end

-- Release handler - blocks event propagation
---@return boolean? True to block release event propagation
function OverlayContainer:onRelease()
  if self.active then
    return true
  end
end

return OverlayContainer
