local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local PADDING = {left = 20, right = 20, top = 0, bottom = 0}

---@class TabsMenuItemOptions : UiElementOptions
---@field buttonGroup MenuButtonGroup the group whose picked choice is the tab on display, a choice per tab

-- Lays out the tabs of a screen as a row that is only its group of choices, spread across the row's width, drawn with the menu's
-- selection frame around it while the selection is on it.
---@class TabsMenuItem : MenuItem
---@field buttonGroup MenuButtonGroup the group whose picked choice is the tab on display
---@overload fun(options: TabsMenuItemOptions): TabsMenuItem
local TabsMenuItem = class(
---@param self TabsMenuItem
---@param options TabsMenuItemOptions
function(self, options)
  assert(options.buttonGroup ~= nil, "A tabs row needs a button group")
  self.buttonGroup = options.buttonGroup
  local sizing = self.layoutRules.sizing or {}
  self:setLayoutRule("sizing", {horizontal = sizing.horizontal, vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)})
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  local groupSizing = options.buttonGroup.layoutRules.sizing
  options.buttonGroup:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = groupSizing.vertical})
  self:addControl(options.buttonGroup)
end, MenuItem)

TabsMenuItem.TYPE = "TabsMenuItem"
TabsMenuItem.uiStyle = "TabsMenuItem"

return TabsMenuItem
