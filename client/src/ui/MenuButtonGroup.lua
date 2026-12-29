local PATH = (...):gsub('%.[^%.]+$', '')
local ButtonGroup = require(PATH .. ".ButtonGroup")
local MenuButtonGroupDivider = require(PATH .. ".MenuButtonGroupDivider")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")

-- the room between the group's edges and its choices
local PADDING = 2

---@class MenuButtonGroupOptions
---@field buttons MenuButtonGroupChoice[] the choices, side by side in their order
---@field values any[] the value each choice sets, in the choices' order
---@field selectedIndex integer? the picked choice's index, the first when nil
---@field onChange fun(group: MenuButtonGroup, value: any)? called with the newly picked choice's value
---@field height number? the group's height, as high as its choices when nil

-- Sets a value by picking one of a few equally wide choices laid out side by side, at the right of a menu row or across it.
---@class MenuButtonGroup : ButtonGroup
---@field buttons MenuButtonGroupChoice[]
---@field dividers MenuButtonGroupDivider[] the divider between each two choices side by side, in their order
---@overload fun(options: MenuButtonGroupOptions): MenuButtonGroup
local MenuButtonGroup = class(
---@param self MenuButtonGroup
---@param options MenuButtonGroupOptions
function(self, options)
  local verticalSizing = Layout.FIT
  if options.height then
    verticalSizing = Layout.fixed(options.height)
  end
  self:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = verticalSizing})
  self:setLayoutRule("padding", Layout.padding(PADDING))
  self:setLayoutRule("childGap", 0)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self.dividers = {}
  self:placeDividers()
end, ButtonGroup)

MenuButtonGroup.TYPE = "MenuButtonGroup"
MenuButtonGroup.PADDING = PADDING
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

-- Replaces the choices and their values, picking the one at the index without reporting it to onChange, and divides the new
-- choices
---@param buttons MenuButtonGroupChoice[]
---@param values any[]
---@param selectedIndex integer
function MenuButtonGroup:setButtons(buttons, values, selectedIndex)
  ButtonGroup.setButtons(self, buttons, values, selectedIndex)
  self:placeDividers()
end

-- Removes the choice and its value, and divides the choices left again
---@param button MenuButtonGroupChoice
function MenuButtonGroup:removeButton(button)
  ButtonGroup.removeButton(self, button)
  self:placeDividers()
end

return MenuButtonGroup
