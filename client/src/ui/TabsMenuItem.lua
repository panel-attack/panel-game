local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local UIElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local FRAME_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}

-- The selection's frame drawn over the whole tabs row, over the picked tab too, from its theme's UI style file.
---@class TabsMenuItemFrame : UiElement
---@overload fun(options: UiElementOptions): TabsMenuItemFrame
local TabsMenuItemFrame = class(
---@param self TabsMenuItemFrame
function(self)
  self:setLayoutRule("sizing", FRAME_SIZING)
  self:setLayoutRule("floating", Layout.floatAt("leftTop"))
end, UIElement)

TabsMenuItemFrame.TYPE = "TabsMenuItemFrame"
TabsMenuItemFrame.uiStyle = "TabsMenuItemFrame"

---@class TabsMenuItemOptions : UiElementOptions
---@field buttonGroup MenuButtonGroup the group whose picked choice is the tab on display, a choice per tab

-- Lays out the tabs of a screen as a row that is only its group of choices, filling the row's width, framed as a selected row is
-- while the selection is on it.
---@class TabsMenuItem : MenuItem
---@field buttonGroup MenuButtonGroup the group whose picked choice is the tab on display
---@field frame TabsMenuItemFrame the selection's frame, shown while the selection is on the row
---@overload fun(options: TabsMenuItemOptions): TabsMenuItem
local TabsMenuItem = class(
---@param self TabsMenuItem
---@param options TabsMenuItemOptions
function(self, options)
  assert(options.buttonGroup ~= nil, "A tabs row needs a button group")
  self.buttonGroup = options.buttonGroup
  local sizing = self.layoutRules.sizing or {}
  self:setLayoutRule("sizing", {horizontal = sizing.horizontal, vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)})
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  local groupSizing = options.buttonGroup.layoutRules.sizing
  options.buttonGroup:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = groupSizing.vertical})
  self:addControl(options.buttonGroup)
  self.frame = TabsMenuItemFrame({})
  self:addChild(self.frame)
  self.frame:setVisibility(false)
end, MenuItem)

TabsMenuItem.TYPE = "TabsMenuItem"

function TabsMenuItem:applySelectionColors()
  self.frame:setVisibility(self.isSelected)
end

return TabsMenuItem
