local PATH = (...):gsub('%.[^%.]+$', '')
local ButtonGroup = require(PATH .. ".ButtonGroup")
local MenuButtonGroupDivider = require(PATH .. ".MenuButtonGroupDivider")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")

local HEIGHT = 28
-- the room between the group's edges and its choices
local PADDING = 2

---@class MenuButtonGroupOptions
---@field buttons MenuButtonGroupChoice[] the choices, side by side in their order
---@field values any[] the value each choice sets, in the choices' order
---@field selectedIndex integer? the picked choice's index, the first when nil
---@field onChange fun(group: MenuButtonGroup, value: any)? called with the newly picked choice's value
---@field height number? the group's height, 28 when nil

-- Sets a value by picking one of a few choices laid out side by side at the right of a menu row.
---@class MenuButtonGroup : ButtonGroup
---@field buttons MenuButtonGroupChoice[]
---@field dividers MenuButtonGroupDivider[] the divider between each two choices side by side, in their order
---@field isRowSelected boolean whether the menu's selection is on the group's row
---@overload fun(options: MenuButtonGroupOptions): MenuButtonGroup
local MenuButtonGroup = class(
---@param self MenuButtonGroup
---@param options MenuButtonGroupOptions
function(self, options)
  self.isRowSelected = false
  self:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.fixed(options.height or HEIGHT)})
  self:setLayoutRule("padding", Layout.padding(PADDING))
  self:setLayoutRule("childGap", 0)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self.dividers = {}
  self:placeDividers()
end, ButtonGroup)

MenuButtonGroup.TYPE = "MenuButtonGroup"
MenuButtonGroup.uiStyle = "MenuButtonGroup"

-- Puts a divider between each two choices side by side, in place of the ones there were
function MenuButtonGroup:placeDividers()
  for _, divider in ipairs(self.dividers) do
    divider:detach()
  end
  self.dividers = {}
  for i = 2, #self.buttons do
    local divider = MenuButtonGroupDivider({choiceBefore = self.buttons[i - 1], choiceAfter = self.buttons[i]})
    self.dividers[i - 1] = divider
    self:addChild(divider)
    self:moveChild(divider, tableUtils.indexOf(self.children, self.buttons[i]))
  end
end

-- Replaces the choices and their values, picking the one at the index without reporting it to onChange, and divides and colors
-- the new choices
---@param buttons MenuButtonGroupChoice[]
---@param values any[]
---@param selectedIndex integer
function MenuButtonGroup:setButtons(buttons, values, selectedIndex)
  ButtonGroup.setButtons(self, buttons, values, selectedIndex)
  self:placeDividers()
  self:colorForRowSelection(self.isRowSelected)
end

-- Removes the choice and its value, and divides the choices left again
---@param button MenuButtonGroupChoice
function MenuButtonGroup:removeButton(button)
  ButtonGroup.removeButton(self, button)
  self:placeDividers()
end

-- Colors each choice's name for whether the menu's selection is on the group's row
---@param isRowSelected boolean
function MenuButtonGroup:colorForRowSelection(isRowSelected)
  self.isRowSelected = isRowSelected
  for _, button in ipairs(self.buttons) do
    button:colorForRowSelection(isRowSelected)
  end
end

return MenuButtonGroup
