local PATH = (...):gsub('%.[^%.]+$', '')
local ButtonGroup = require(PATH .. ".ButtonGroup")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local HEIGHT = 28
-- the room between the group's edges and its choices
local PADDING = 2

---@class MenuButtonGroupOptions
---@field buttons MenuButtonGroupChoice[] the choices, side by side in their order
---@field values any[] the value each choice sets, in the choices' order
---@field selectedIndex integer? the picked choice's index, the first when nil
---@field onChange fun(group: MenuButtonGroup, value: any)? called with the newly picked choice's value

-- Sets a value by picking one of a few choices laid out side by side at the right of a menu row.
---@class MenuButtonGroup : ButtonGroup
---@field buttons MenuButtonGroupChoice[]
---@overload fun(options: MenuButtonGroupOptions): MenuButtonGroup
local MenuButtonGroup = class(
---@param self MenuButtonGroup
---@param options MenuButtonGroupOptions
function(self, options)
  self:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.fixed(HEIGHT)})
  self:setLayoutRule("padding", Layout.padding(PADDING))
  self:setLayoutRule("childGap", 0)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
end, ButtonGroup)

MenuButtonGroup.TYPE = "MenuButtonGroup"
MenuButtonGroup.uiStyle = "MenuButtonGroup"

-- Colors each choice's name for whether the menu's selection is on the group's row
---@param isRowSelected boolean
function MenuButtonGroup:colorForRowSelection(isRowSelected)
  for _, button in ipairs(self.buttons) do
    button:colorForRowSelection(isRowSelected)
  end
end

return MenuButtonGroup
