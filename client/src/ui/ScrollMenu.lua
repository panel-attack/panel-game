local import = require("common.lib.import")
local ScrollContainer = import("./ScrollContainer")
local class = require("common.lib.class")
local util = require("common.lib.util")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local tableUtils = require("common.lib.tableUtils")
local UIKeyPress = require("client.src.input.UIKeyPress")

---@class ScrollMenu : ScrollContainer
local ScrollMenu = class(
  ---@param self ScrollMenu
  ---@param options ScrollContainerOptions
function(self, options)
  self.selectedIndex = nil
  self.scrollOrientation = "vertical"
  self:setLayoutRule("childGap", options.childGap or 8)
  self:setLayoutRule("padding", {top = options.padding or 32})
end,
ScrollContainer)

ScrollMenu.TYPE = "ScrollMenu"

-- Selects the child at the index
---@param index integer?
function ScrollMenu:setSelectedIndex(index)
  self.selectedIndex = index
  local child = index and self.children[index]
  for inputSource in pairs(self.focusedFrom) do
    local focused = self.focusedChild[inputSource]
    if child and focused ~= child then
      self:focusChild(child, inputSource)
    elseif not child and focused then
      focused:resignFocus(inputSource)
    end
  end
end

-- Focuses the selected child
---@param inputSource InputSource
function ScrollMenu:onFocus(inputSource)
  local child = self.selectedIndex and self.children[self.selectedIndex]
  if child then
    self:focusChild(child, inputSource)
  end
end

-- Selects the child a touch landed in. The menu stays scrolled where it is, so the child stays under the touch until
-- the release.
---@param child UiElement
function ScrollMenu:selectChild(child)
  self:setSelectedIndex(self:selectableIndexOf(child) or self.selectedIndex)
end

-- Returns whether the child can be selected: it can be activated, and is enabled and visible
---@param child UiElement
---@return boolean
local function isSelectable(child)
  return child.activate ~= nil and child.isEnabled and child.isVisible
end

-- Selects the next selectable child in the direction, wrapping around, and scrolls it into view
---@param direction integer 1 for the next child, -1 for the previous one
function ScrollMenu:selectInDirection(direction)
  if not self.selectedIndex then
    return
  end

  for step = 1, #self.children do
    local index = wrap(1, self.selectedIndex + step * direction, #self.children)
    if isSelectable(self.children[index]) then
      self:setSelectedIndex(index)
      break
    end
  end
  self:scrollChildIntoView(self.children[self.selectedIndex])
  self:playMoveSfx()
end

function ScrollMenu:selectPrevious()
  self:selectInDirection(-1)
end

function ScrollMenu:selectNext()
  self:selectInDirection(1)
end

function ScrollMenu:selectLast()
  self:setSelectedIndex(self:getLastIndex())
  local child = self.children[self.selectedIndex]
  self:scrollChildIntoView(child)
end

function ScrollMenu:getLastIndex()
  for i = #self.children, 1, -1 do
    if isSelectable(self.children[i]) then
      return i
    end
  end
end

-- Returns the element's place among the children if it is one that can be selected
---@param uiElement UiElement
---@return integer?
function ScrollMenu:selectableIndexOf(uiElement)
  for i, child in ipairs(self.children) do
    if child == uiElement and isSelectable(child) then
      return i
    end
  end
end

-- Selects the element and scrolls it into view
---@param uiElement UiElement
---@return boolean # if the selection was successful
function ScrollMenu:select(uiElement)
  local index = self:selectableIndexOf(uiElement)
  if not index then
    return false
  end
  self:setSelectedIndex(index)
  self:scrollChildIntoView(uiElement)
  return true
end

---Up and down move the selection, and a back goes to the last child and then activates it.
---@param inputSource InputSource
---@param dt number
---@return boolean
function ScrollMenu:handlePress(inputSource, dt)
  local selected = self.selectedIndex and self.children[self.selectedIndex]
  if not selected then
    return false
  end
  if inputSource:isPressedOrRepeating(UIKeyPress.UP) then
    self:selectPrevious()
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN) then
    self:selectNext()
  elseif inputSource:isPressed(UIKeyPress.BACK) then
    if self:getLastIndex() ~= self.selectedIndex then
      self:selectLast()
      self:playCancelSfx()
    elseif selected.activate then
      selected:activate(inputSource)
    end
  else
    return false
  end
  return true
end

function ScrollMenu:drawChildren()
  local selected = self.selectedIndex and self.children[self.selectedIndex]
  if selected and selected.isVisible then
    local rect = selected.layoutRect
    GraphicsUtil.clipStack:pushRectangle(0, 0, self.layoutRect.width, self.layoutRect.height)
    love.graphics.push("transform")
    love.graphics.translate(self:getFlowOffset())
    GraphicsUtil.setColor(0.6, 0.6, 1, 0.5)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.width, rect.height)
    love.graphics.rectangle("line", rect.x, rect.y, rect.width, rect.height)
    love.graphics.pop()
    GraphicsUtil.clipStack:pop()
  end
  ScrollContainer.drawChildren(self)
end

return ScrollMenu