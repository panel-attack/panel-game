local PATH = (...):gsub('%.[^%.]+$', '')
local ChoiceControl = require(PATH .. ".ChoiceControl")
local class = require("common.lib.class")
local util = require("common.lib.util")
local tableUtils = require("common.lib.tableUtils")
local UIKeyPress = require("client.src.input.UIKeyPress")

local BUTTON_PADDING = 5

-- forced override for each of the button's onClick function
-- this allows buttons to have individual custom behaviour while also triggering the global state change
local function genButtonGroupFn(self, button)
  local onClick = button.onClick
  return function(b, inputSource, holdTime)
    self:setSelectedIndex(tableUtils.indexOf(self.buttons, b))
    onClick(b, inputSource, holdTime)
    self:onChange(self.value)
  end
end

-- setup the buttons for use within the button group
local function setButtons(self, buttons, values, selectedIndex)
  if self.buttons then
    for i, button in ipairs(self.buttons) do
      button:detach()
    end
  end

  self.values = values
  self.buttons = buttons

  for _, button in ipairs(buttons) do
    button.onClick = genButtonGroupFn(self, button)
    self:addChild(button)
  end
  self:setSelectedIndex(selectedIndex)
end

---@class ButtonGroupOptions : ChoiceControlOptions
---@field buttons Button[] the choices, in the order of their values
---@field onChange fun(group: ButtonGroup, value: any)? called with the newly picked button's value

-- A set of buttons of which one is picked at a time, as radio buttons are.
---@class ButtonGroup : ChoiceControl
---@field buttons Button[]
---@field onChange fun(group: ButtonGroup, value: any) called with the newly picked button's value
---@overload fun(options: ButtonGroupOptions): ButtonGroup
local ButtonGroup = class(
---@param self ButtonGroup
---@param options ButtonGroupOptions
function(self, options)
  self:setLayoutRule("childGap", BUTTON_PADDING)
  setButtons(self, options.buttons, options.values, self.selectedIndex)
end, ChoiceControl)
ButtonGroup.TYPE = "ButtonGroup"

-- Marks the selected button as picked and the others as not
function ButtonGroup:showSelectedChoice()
  for i, button in ipairs(self.buttons) do
    button:setPicked(i == self.selectedIndex)
  end
end

-- Clicks the button at the index, which selects it and reports its value
---@param index integer
function ButtonGroup:selectAndReport(index)
  self.buttons[index]:onClick(nil, 0)
end

-- Left and right choose the neighboring button
---@param inputSource InputSource
---@param dt number
---@return boolean
function ButtonGroup:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.LEFT) then
    self:step(-1)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.RIGHT) then
    self:step(1)
  else
    return false
  end
  return true
end

-- Removes the button; when it was the selected one, the button taking its place is selected and onChange reports it
function ButtonGroup:removeButton(button)
  local index = tableUtils.indexOf(self.buttons, button)
  local wasSelected = index == self.selectedIndex
  table.remove(self.buttons, index)
  table.remove(self.values, index)
  button:detach()
  if index < self.selectedIndex then
    self.selectedIndex = self.selectedIndex - 1
  end
  if #self.buttons > 0 then
    self:setSelectedIndex(util.bound(1, self.selectedIndex, #self.buttons))
    if wasSelected then
      self:onChange(self.value)
    end
  end
end

function ButtonGroup:removeButtonByValue(value)
  local index = tableUtils.indexOf(self.values, value)
  self:removeButton(self.buttons[index])
end

ButtonGroup.setButtons = setButtons

return ButtonGroup
