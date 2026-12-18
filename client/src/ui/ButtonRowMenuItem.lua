local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local ButtonMenuItem = require(PATH .. ".ButtonMenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local util = require("common.lib.util")
local UIKeyPress = require("client.src.input.UIKeyPress")

-- the room between two buttons side by side
local BUTTON_GAP = 8
local ANSWER_GAP = 24
local ANSWER_LEAST_HEIGHT = 60
local ANSWER_PADDING = {left = 20, right = 20, top = 8, bottom = 8}
---@type MenuItemTextSizes
local ANSWER_TEXT_SIZES = {title = 22, subtitle = 16, icon = 28}
local WRAPPING_PADDING = {left = 0, right = 0, top = 8, bottom = 8}

---@class ButtonRowMenuItemOptions : UiElementOptions
---@field buttons ButtonMenuItem[] the buttons, side by side in their order, best made with ButtonMenuItem.createForButtonRow
---@field wraps boolean? whether each button is as wide as its title, in lines that wrap at the row's width, rather than all side
--- by side and as wide as each other; the buttons of a row that wraps are as high as each other, see createWrapping
---@field onButtonSelected fun(index: integer)? called with the index of the button the row's selection moves to

-- Lays out a row of a menu as a few buttons side by side, as wide as each other, with a selection of its own among them that
-- left and right move. The selected button is drawn selected while the menu's selection is on the row, and takes its presses.
-- A title too long for its button is written smaller.
---@class ButtonRowMenuItem : MenuItem
---@field buttons ButtonMenuItem[] the buttons, side by side in their order
---@field selectedButtonIndex integer the index of the button the row's selection is on
---@field cancel fun()? what a back on a question's cancel answer does, see createForQuestion
---@field wraps boolean whether the buttons are in lines that wrap
---@field onButtonSelected fun(index: integer)?
---@overload fun(options: ButtonRowMenuItemOptions): ButtonRowMenuItem
local ButtonRowMenuItem = class(
---@param self ButtonRowMenuItem
---@param options ButtonRowMenuItemOptions
function(self, options)
  assert(options.buttons and #options.buttons > 0, "A button row needs buttons")
  self.buttons = options.buttons
  self.selectedButtonIndex = 1
  self.wraps = options.wraps == true
  self.onButtonSelected = options.onButtonSelected
  self:setLayoutRule("childGap", BUTTON_GAP)
  if self.wraps then
    self:setLayoutRule("padding", WRAPPING_PADDING)
    for _, button in ipairs(self.buttons) do
      button:setLayoutRule("floating", Layout.floatAt("leftTop"))
      self:addChild(button)
    end
    return
  end
  for _, button in ipairs(self.buttons) do
    button:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = button.layoutRules.sizing.vertical})
    -- every button measures as the widest title, so the layout starts them alike and grows or shrinks them alike
    button.measureContentWidth = function()
      return self:measureWidestTitle()
    end
    self:addChild(button)
  end
end, MenuItem)

ButtonRowMenuItem.TYPE = "ButtonRowMenuItem"

-- Returns the answers to a question under the card asking it: buttons sharing its width 24 apart, at least 60 high with titles
-- at 22, the cancel answer first, on the left, and the default answer last, on the right, selected. Given what cancelling does,
-- a back moves to the cancel answer and a back there cancels, each with the cancel sound.
---@param answers ButtonMenuItemOptions[] the options of each answer's button, in order
---@param cancel fun()? what a back on the cancel answer does, which is what that answer does but for its sound; nil leaves backs
--- to the elements the row is in
---@return ButtonRowMenuItem
function ButtonRowMenuItem.createForQuestion(answers, cancel)
  local buttons = {}
  for i, options in ipairs(answers) do
    options.textSizes = ANSWER_TEXT_SIZES
    local button = ButtonMenuItem.createForButtonRow(options)
    button:setLayoutRule("sizing", {horizontal = button.layoutRules.sizing.horizontal, vertical = Layout.fit(ANSWER_LEAST_HEIGHT)})
    button:setLayoutRule("padding", ANSWER_PADDING)
    buttons[i] = button
  end
  local row = ButtonRowMenuItem({buttons = buttons})
  row:setLayoutRule("sizing", {horizontal = Layout.GROW})
  row:setLayoutRule("childGap", ANSWER_GAP)
  row:selectButton(#buttons)
  if cancel then
    row.cancel = cancel
    row.back = ButtonRowMenuItem.goBackToCancelAnswer
  end
  return row
end

-- Returns a row of the buttons, each as wide as its title, in lines that wrap at the row's width, with the selection on the button
-- at the index
---@param buttons ButtonMenuItem[] as high as each other, as pills are (see PillMenuItem)
---@param selectedIndex integer
---@param onButtonSelected fun(index: integer)? called with the index of the button the row's selection moves to
---@return ButtonRowMenuItem
function ButtonRowMenuItem.createWrapping(buttons, selectedIndex, onButtonSelected)
  local row = ButtonRowMenuItem({buttons = buttons, wraps = true})
  row:selectButton(util.bound(1, selectedIndex, #buttons))
  row.onButtonSelected = onButtonSelected
  return row
end

-- Returns the widest button of a row that wraps, the narrowest the row is
---@return number natural
---@return number smallest
function ButtonRowMenuItem:measureContentWidth()
  if not self.wraps then
    return 0, 0
  end
  local widest = 0
  for _, button in ipairs(self.buttons) do
    widest = math.max(widest, button.layoutRect.width)
  end
  return widest, widest
end

-- Places the buttons of a row that wraps in lines as wide as the row, starting a line where the next button doesn't fit, and
-- returns how high the lines are; the layout reads the buttons' offsets only after this pass
---@param width number the row's width inside its padding
---@return number? # nil for a row that doesn't wrap
function ButtonRowMenuItem:measureContentHeight(width)
  if not self.wraps then
    return nil
  end
  local padding = self.layoutRules.padding
  local gap = self.layoutRules.childGap
  local lineHeight = self.buttons[1].layoutRules.sizing.vertical.min
  local x, y = 0, 0
  for _, button in ipairs(self.buttons) do
    local buttonWidth = button.layoutRect.width
    if x > 0 and x + buttonWidth > width then
      x, y = 0, y + lineHeight + gap
    end
    local offset = button.layoutRules.floating.offset
    offset.x, offset.y = padding.left + x, padding.top + y
    x = x + buttonWidth + gap
  end
  return y + lineHeight
end

-- Moves a question's answers to the cancel answer, the first, and cancels when the selection is already there
function ButtonRowMenuItem:goBackToCancelAnswer()
  self:playCancelSfx()
  if self.selectedButtonIndex ~= 1 then
    self:selectButton(1)
  else
    self.cancel()
  end
end

-- Returns the natural and smallest widths of the widest title among the row's buttons, the narrowest it shrinks to
---@return number natural
---@return number smallest
function ButtonRowMenuItem:measureWidestTitle()
  local natural, smallest = 0, 0
  for _, button in ipairs(self.buttons) do
    local titleNatural, titleSmallest = button.title:measureContentWidth()
    natural = math.max(natural, titleNatural)
    smallest = math.max(smallest, titleSmallest)
  end
  return natural, smallest
end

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
  if self.onButtonSelected then
    self.onButtonSelected(index)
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
  local index = util.bound(1, self.selectedButtonIndex + step, #self.buttons)
  if index ~= self.selectedButtonIndex then
    self:selectButton(index)
    self:playMoveSfx()
  end
  return true
end

return ButtonRowMenuItem
