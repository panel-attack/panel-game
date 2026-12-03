local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local UIKeyPress = require("client.src.input.UIKeyPress")

-- the room between two buttons side by side
local BUTTON_GAP = 8

---@class ButtonRowMenuItemOptions : UiElementOptions
---@field buttons ButtonMenuItem[] the buttons, side by side in their order, best made with ButtonMenuItem.createForButtonRow

-- Lays out a row of a menu as a few buttons side by side, as wide as each other, with a selection of its own among them that
-- left and right move. The selected button is drawn selected while the menu's selection is on the row, and takes its presses.
---@class ButtonRowMenuItem : MenuItem
---@field buttons ButtonMenuItem[] the buttons, side by side in their order
---@field selectedButtonIndex integer the index of the button the row's selection is on
---@overload fun(options: ButtonRowMenuItemOptions): ButtonRowMenuItem
local ButtonRowMenuItem = class(
---@param self ButtonRowMenuItem
---@param options ButtonRowMenuItemOptions
function(self, options)
  assert(options.buttons and #options.buttons > 0, "A button row needs buttons")
  self.buttons = options.buttons
  self.selectedButtonIndex = 1
  self:setLayoutRule("childGap", BUTTON_GAP)
  for _, button in ipairs(self.buttons) do
    -- every button starts from no width, so the room the row has is shared out evenly among them
    button:setLayoutRule("sizing", {horizontal = Layout.grow(0), vertical = button.layoutRules.sizing.vertical})
    self:addChild(button)
  end
end, MenuItem)

ButtonRowMenuItem.TYPE = "ButtonRowMenuItem"

---@return ButtonMenuItem # the button the row's selection is on, which takes the row's presses
function ButtonRowMenuItem:getControl()
  return self.buttons[self.selectedButtonIndex]
end

-- Sets whether the menu's selection is on the row, which the button the row's selection is on shows
---@param selected boolean
function ButtonRowMenuItem:setSelected(selected)
  MenuItem.setSelected(self, selected)
  self:getControl():setSelected(selected)
end

-- Moves the row's selection to the button at the index, showing it selected while the row is, and focuses it for every input
-- source that has the row on its focus chain
---@param index integer
function ButtonRowMenuItem:selectButton(index)
  self:getControl():setSelected(false)
  self.selectedButtonIndex = index
  local button = self:getControl()
  button:setSelected(self.isSelected)
  for inputSource in pairs(self.focusedFrom) do
    self:focusChild(button, inputSource)
  end
end

-- Moves the row's selection to the button a touch landed in
---@param child UiElement
function ButtonRowMenuItem:selectChild(child)
  local index = tableUtils.indexOf(self.buttons, child)
  if index and index ~= self.selectedButtonIndex then
    self:selectButton(index)
  end
end

---Left and right move the row's selection to the button beside, stopping at the row's ends
---@param inputSource InputSource
---@param dt number
---@return boolean
function ButtonRowMenuItem:handlePress(inputSource, dt)
  local step
  if inputSource:isPressedOrRepeating(UIKeyPress.LEFT) then
    step = -1
  elseif inputSource:isPressedOrRepeating(UIKeyPress.RIGHT) then
    step = 1
  else
    return false
  end
  local index = math.max(1, math.min(#self.buttons, self.selectedButtonIndex + step))
  if index ~= self.selectedButtonIndex then
    self:selectButton(index)
    self:playMoveSfx()
  end
  return true
end

return ButtonRowMenuItem
