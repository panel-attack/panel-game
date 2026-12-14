local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")
local util = require("common.lib.util")

-- The name of one of a choice control's choices
---@class ChoiceName
---@field text string localization key of the name, or the name itself when translate is false
---@field translate boolean? whether text is a localization key, true when nil

---@class ChoiceControlOptions : UiElementOptions
---@field values any[] the value each choice sets, in the choices' order
---@field selectedIndex integer? the selected choice's index, the first when nil
---@field onChange fun(control: ChoiceControl, value: any)? called with the newly selected choice's value

-- Selects one of a list of values, as a popup picker and a button group do; each draws its choices itself.
---@class ChoiceControl : UiElement
---@field values any[] the value each choice sets, in the choices' order
---@field selectedIndex integer the selected choice's index
---@field value any the selected choice's value
---@field onChange fun(control: ChoiceControl, value: any) called with the newly selected choice's value
local ChoiceControl = class(
---@param self ChoiceControl
---@param options ChoiceControlOptions
function(self, options)
  self.values = options.values
  self.selectedIndex = options.selectedIndex or 1
  self.value = self.values[self.selectedIndex]
  self.onChange = options.onChange or function() end
end, UIElement)

ChoiceControl.TYPE = "ChoiceControl"

-- Returns the width of the widest of the names written in the font
---@param names ChoiceName[]
---@param font love.Font
---@return number
function ChoiceControl.measureWidestName(names, font)
  local widest = 0
  for _, name in ipairs(names) do
    local shownText = name.text
    if name.translate ~= false then
      shownText = loc(name.text)
    end
    widest = math.max(widest, font:getWidth(shownText))
  end
  return widest
end

-- Shows the selected choice; each control draws it its own way
function ChoiceControl:showSelectedChoice()
end

-- Selects the choice at the index without reporting it, and shows it
---@param index integer
function ChoiceControl:setSelectedIndex(index)
  self.selectedIndex = index
  self.value = self.values[index]
  self:showSelectedChoice()
end

-- Selects the choice at the index and reports its value to onChange
---@param index integer
function ChoiceControl:selectAndReport(index)
  self:setSelectedIndex(index)
  self:onChange(self.value)
end

-- Selects the choice at the index, or the one at the nearer end of the list for an index past it, reporting it when it changed;
-- a control without choices stays as it is
---@param index integer
function ChoiceControl:choose(index)
  if #self.values == 0 then
    return
  end
  local boundedIndex = util.bound(1, index, #self.values)
  if boundedIndex ~= self.selectedIndex then
    self:selectAndReport(boundedIndex)
  end
end

-- Steps to the choice before or after the selected one and reports it, staying on the first and last
---@param offset integer -1 for the one before, 1 for the one after
function ChoiceControl:step(offset)
  self:choose(self.selectedIndex + offset)
end

return ChoiceControl
