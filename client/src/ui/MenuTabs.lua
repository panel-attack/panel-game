local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local TabsMenuItem = require(PATH .. ".TabsMenuItem")
local MenuButtonGroup = require(PATH .. ".MenuButtonGroup")
local MenuButtonGroupChoice = require(PATH .. ".MenuButtonGroupChoice")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local TABS_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local ROW_SIZING = {horizontal = Layout.GROW}

---@class MenuTab
---@field title string the name on the tab
---@field icon string? name of the picture in the theme's menu/icons folder drawn over the name

---@class MenuTabsOptions : UiElementOptions
---@field tabs MenuTab[] the tabs, side by side in their order, the first one picked
---@field translate boolean whether the tabs' names are localization keys
---@field onPick fun(index: integer) called with the index of a newly picked tab

-- The row of tabs over a menu, one of them picked.
---@class MenuTabs : UiElement
---@field buttonGroup MenuButtonGroup a choice per tab
---@field row TabsMenuItem the row holding the choices, framed while the selection is on it
---@overload fun(options: MenuTabsOptions): MenuTabs
local MenuTabs = class(
---@param self MenuTabs
---@param options MenuTabsOptions
function(self, options)
  self:setLayoutRule("sizing", TABS_SIZING)
  local choices, indices = {}, {}
  for i, tab in ipairs(options.tabs) do
    choices[i] = MenuButtonGroupChoice({text = tab.title, translate = options.translate,
                                        image = tab.icon and GAME.theme:loadMenuImage("icons/" .. tab.icon)})
    indices[i] = i
  end
  self.buttonGroup = MenuButtonGroup({buttons = choices, values = indices, onChange = function(_, index)
    options.onPick(index)
  end})
  self.row = TabsMenuItem({buttonGroup = self.buttonGroup, layoutRules = {sizing = ROW_SIZING}})
  self:addChild(self.row)
end, UIElement)

MenuTabs.TYPE = "MenuTabs"

---@return integer
function MenuTabs:getPickedIndex()
  return self.buttonGroup.selectedIndex
end

-- Picks the tab the number of tabs after the picked one, or before it for a negative number, from the last on to the first
---@param step integer
function MenuTabs:pickTabBeside(step)
  self.buttonGroup:choose(wrap(1, self:getPickedIndex() + step, #self.buttonGroup.buttons))
end

-- Frames the tabs while the selection is on them
---@param isSelected boolean
function MenuTabs:setSelected(isSelected)
  self.row:setSelected(isSelected)
end

---@param inputSource InputSource
function MenuTabs:onFocus(inputSource)
  self:focusChild(self.row, inputSource)
end

return MenuTabs
