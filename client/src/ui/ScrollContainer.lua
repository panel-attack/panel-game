local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")

local VERTICAL_CLIP = {vertical = true}
local HORIZONTAL_CLIP = {horizontal = true}

---@class ScrollContainerOptions : UiElementOptions
---@field scrollOrientation ("vertical" | "horizontal" | nil)

-- A container that lays its children out along its orientation and scrolls them along it when they don't fit, as every
-- element that clips does (see UIElement:setScroll), with a cue on each side the content continues past
---@class ScrollContainer : UiElement
---@field scrollOrientation string "vertical" or "horizontal"

---@class ScrollContainer
---@overload fun(options: ScrollContainerOptions): ScrollContainer
local ScrollContainer = class(
---@param self ScrollContainer
function(self, options)
  self.scrollOrientation = options.scrollOrientation or "vertical"
  local vertical = self.scrollOrientation == "vertical"
  self:setLayoutRule("layoutDirection", vertical and "topToBottom" or "leftToRight")
  self:setLayoutRule("clip", vertical and VERTICAL_CLIP or HORIZONTAL_CLIP)
end,
UiElement)
ScrollContainer.TYPE = "ScrollContainer"
-- Replaces the children with the element; the next layout keeps the scroll within the new content
---@param uiElement UiElement
function ScrollContainer:setContent(uiElement)
  while #self.children > 0 do
    self.children[1]:detach()
  end
  self:addChild(uiElement)
end

return ScrollContainer
