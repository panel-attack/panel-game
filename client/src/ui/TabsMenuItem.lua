local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

---@class TabsMenuItemOptions : UiElementOptions
---@field buttonGroup MenuButtonGroup the group whose picked choice is the tab on display

-- Lays out the tabs of a screen as a row that is only its group of choices, drawn with the menu's selection frame around it
-- while the selection is on it.
---@class TabsMenuItem : MenuItem
---@field buttonGroup MenuButtonGroup the group whose picked choice is the tab on display
---@overload fun(options: TabsMenuItemOptions): TabsMenuItem
local TabsMenuItem = class(
---@param self TabsMenuItem
---@param options TabsMenuItemOptions
function(self, options)
  assert(options.buttonGroup ~= nil, "A tabs row needs a button group")
  self.buttonGroup = options.buttonGroup
  self:setLayoutRule("sizing", {vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)})
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:addControl(options.buttonGroup)
end, MenuItem)

TabsMenuItem.TYPE = "TabsMenuItem"
TabsMenuItem.uiStyle = "TabsMenuItem"

-- Colors the tabs' names for whether the selection is on the row, as the row has no title of its own
function TabsMenuItem:colorForSelection()
  self.buttonGroup:colorForRowSelection(self.isSelected)
end

return TabsMenuItem
