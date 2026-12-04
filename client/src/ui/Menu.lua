local table = table

local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local LayoutSolver = require(PATH .. ".LayoutSolver")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local UIKeyPress = require("client.src.input.UIKeyPress")

local NAVIGATION_BUTTON_WIDTH = 30
local BUTTON_VERTICAL_PADDING = 8
local VERTICAL_CLIP = {vertical = true}

-- Menu is a collection of buttons that stack vertically and supports scrolling and keyboard navigation.
-- It requires the passed in menu items to have valid widths and puts its layoutRules' childGap between each, 8 when that
-- isn't given. Its height is its layoutRules' sizing.vertical, fitting all items when that isn't fixed, and its width is its
-- sizing.horizontal, the maximum of all buttons when that isn't given.
-- When its items don't all fit it scrolls them, drawing those cut off by its edges clipped with the theme's scroll cue on
-- each side more continues (see UIElement), and scrolls a selected item wholly into view. Other elements, such as section
-- headings, can sit between the items; the selection skips them.
---@class Menu : UiElement
---@field scrollToSelected boolean true from a selection made while the layout was out of date until the next layout
--- scrolls the selected item into view
---@field centerOffset number how far the items shown are drawn down to center them vertically
---@field wrapsAround boolean whether up on the first item selects the last and down on the last the first; when false
--- those presses go on up the focus chain, to what is above or below the menu
local Menu = class(
  function(self, options)
    ---@class Menu
    self = self
    self.TYPE = "VerticalScrollingButtonMenu"

    self.selectedIndex = 1
    local widthSizing = self.layoutRules.sizing and self.layoutRules.sizing.horizontal
    local heightSizing = self.layoutRules.sizing and self.layoutRules.sizing.vertical
    self.wrapsAround = options.wrapsAround ~= false
    self.supportsBackButton = true
    if options.supportsBackButton ~= nil and options.supportsBackButton == false then
      self.supportsBackButton = false
    end

    self:setLayoutRule("layoutDirection", "topToBottom")
    self:setLayoutRule("childGap", self.layoutRules.childGap or BUTTON_VERTICAL_PADDING)
    self:setLayoutRule("sizing", {horizontal = widthSizing or Layout.FIT, vertical = heightSizing or Layout.FIT})

    self.centerOffset = 0
    self.scrollToSelected = false
    self:setMenuItems(options.menuItems)
  end,
  UIElement
)

Menu.NAVIGATION_BUTTON_WIDTH = NAVIGATION_BUTTON_WIDTH
Menu.BUTTON_HORIZONTAL_PADDING = 0
Menu.BUTTON_VERTICAL_PADDING = BUTTON_VERTICAL_PADDING

-- Returns the height rule of a menu that has the screen to itself: the whole height of what it floats on, its items centered
-- while they fit and scrolling to its top and bottom edges when they don't. A theme that doesn't center menus keeps its menu
-- height instead.
---@return LayoutSizing
function Menu.screenHeightSizing()
  local theme = themes[config.theme]
  if theme.centerMenusVertically then
    return Layout.GROW
  end
  return Layout.fixed(theme.main_menu_max_height)
end

-- Creates a menu centered in its parent unless options.layoutRules float it elsewhere
---@param items MenuItem[]
---@param height number? the menu's height: the screen's (see screenHeightSizing) if nil, fitting the items if 0
---@param options table? the Menu's options
---@return Menu
function Menu.createCenteredMenu(items, height, options)
  options = options or {}
  local layoutRules = options.layoutRules and shallowcpy(options.layoutRules) or {}
  local heightSizing = nil
  if height == nil then
    heightSizing = Menu.screenHeightSizing()
  elseif height ~= 0 then
    heightSizing = Layout.fixed(height)
  end
  layoutRules.sizing = {vertical = heightSizing}
  layoutRules.floating = layoutRules.floating or Layout.floatAt("centerCenter")
  options.layoutRules = layoutRules
  options.menuItems = items

  local menu = Menu(options)
  return menu
end

-- Sets the menu items for this menu
-- menuItems: a list of UIElement tuples of the form:
--   {{Label/Button, ButtonGroup/Stepper/Slider}, ...}
-- the actual self.menuItems list is formated slightly differently, consisting of a list of Labels or Buttons
-- each of which may have a ButtonGroup, Stepper, or Slider child element which controls the action for that item
-- Sets the layout rule; a height that isn't fit, or fits up to a most height, scrolls the items in it rather than growing with
-- them, centered when the theme asks for it
---@param key string
---@param value any
function Menu:setLayoutRule(key, value)
  UIElement.setLayoutRule(self, key, value)
  if key == "sizing" then
    -- a fit with a most height scrolls the items past it
    self.sizeToFit = value.vertical == nil or value.vertical.type == "fit" and value.vertical.max == nil
    -- keeps the items at their size when they don't all fit
    UIElement.setLayoutRule(self, "clip", not self.sizeToFit and VERTICAL_CLIP or nil)
    self.centerVertically = themes[config.theme].centerMenusVertically and not self.sizeToFit
  end
end

function Menu:setMenuItems(menuItems)
  if self.menuItems then
    -- an item the new ones keep would otherwise stay drawn selected
    if self.menuItems[self.selectedIndex] then
      self.menuItems[self.selectedIndex]:setSelected(false)
    end
    for i, menuItem in ipairs(self.menuItems) do
      menuItem:detach()
    end
  end

  self.menuItems = {}

  for i, menuItem in ipairs(menuItems) do
    self:addItemChild(menuItem)
    self.menuItems[#self.menuItems + 1] = menuItem
  end
  self:setSelectedIndex(1)
end

-- Adds the item to the menu's flow, stretched to the menu's width
---@param menuItem MenuItem
function Menu:addItemChild(menuItem)
  menuItem:fillMenuWidth()
  self:addChild(menuItem)
end

-- Puts the element, such as a section heading, in the menu's flow right above the item; the selection skips it, and selecting
-- the item scrolls it into view with the item
---@param element UiElement
---@param menuItem MenuItem
function Menu:addElementAbove(element, menuItem)
  self:addChild(element)
  self:moveChild(element, tableUtils.indexOf(self.children, menuItem))
end

-- Returns the top of the elements in the flow right above the item that aren't items, such as its section heading, or the
-- item's own top when there are none
---@param menuItem MenuItem
---@return number
function Menu:getTopAbove(menuItem)
  local top = menuItem.layoutRect.y
  local index = tableUtils.indexOf(self.children, menuItem)
  for i = index - 1, 1, -1 do
    local child = self.children[i]
    if child.layoutRules.floating ~= nil or tableUtils.indexOf(self.menuItems, child) then
      break
    end
    top = child.layoutRect.y
  end
  return top
end

-- Scrolls just far enough that the selected item, and the elements right above it that aren't items, are wholly in view
function Menu:scrollSelectedIntoView()
  local item = self.menuItems[self.selectedIndex]
  if not item then
    return
  end
  local top = self:getTopAbove(item)
  local rect = item.layoutRect
  self:scrollAreaIntoView(rect.x, top, rect.width, rect.y + rect.height - top)
end

-- Centers the items once the layout placed them, when they all fit and the theme asks for it, then scrolls to an item
-- selected since the last layout
---@param width number
---@param height number
function Menu:onLayoutSized(width, height)
  UIElement.onLayoutSized(self, width, height)
  local _, maxY = self:getMaxScroll()
  local lastItem = self.menuItems[#self.menuItems]
  local contentHeight = lastItem and lastItem.layoutRect.y + lastItem.layoutRect.height or 0
  self.centerOffset = self.centerVertically and maxY == 0 and LayoutSolver.toEvenPoints((height - contentHeight) / 2) or 0
  if self.scrollToSelected then
    self.scrollToSelected = false
    self:scrollSelectedIntoView()
  end
end

-- The items are drawn and touched where the menu is scrolled to, moved down when they are centered
---@return number x
---@return number y
function Menu:getFlowOffset()
  return 0, self.centerOffset + self.scrollY
end

function Menu:addMenuItem(index, menuItem)
  local needsIncreasedIndex = false
  if index <= self.selectedIndex and #self.menuItems > 0 then
    needsIncreasedIndex = true
  end
  table.insert(self.menuItems, index, menuItem)
  self:addItemChild(menuItem)
  local nextItem = self.menuItems[index + 1]
  if nextItem then
    self:moveChild(menuItem, tableUtils.indexOf(self.children, nextItem))
  end
  if needsIncreasedIndex then
    self:setSelectedIndex(self.selectedIndex + 1)
  else
    self:focusSelectedItem()
  end
end

function Menu:removeMenuItemAtIndex(index)
  return self:removeMenuItem(self.menuItems[index].id)
end

function Menu:indexOfMenuItemID(menuItemId)
  local menuItemIndex = nil
  for i, menuItem in ipairs(self.menuItems) do
    if menuItemId == menuItem.id then
      menuItemIndex = i
      break
    end
  end
  return menuItemIndex
end

function Menu:containsMenuItemID(menuItemId)
  return self:indexOfMenuItemID(menuItemId) ~= nil
end

function Menu:removeMenuItem(menuItemId)
  local menuItemIndex = self:indexOfMenuItemID(menuItemId)

  if menuItemIndex == nil then
    return
  end

  local needsDecreasedIndex = false
  if menuItemIndex <= self.selectedIndex then
    needsDecreasedIndex = true
  end

  local menuItem = table.remove(self.menuItems, menuItemIndex)
  menuItem:detach()

  if needsDecreasedIndex then
    self:setSelectedIndex(self.selectedIndex - 1)
  else
    self:focusSelectedItem()
  end

  return menuItem
end

-- Updates the selected index of the menu
-- Also scrolls to show the button if off screen, in the next layout when the layout is out of date
function Menu:setSelectedIndex(index)
  if index <= 0 then
    index = 1
  end

  if #self.menuItems >= self.selectedIndex then
    self.menuItems[self.selectedIndex]:setSelected(false)
  end
  self.selectedIndex = index
  if #self.menuItems > 0 then
    self.menuItems[self.selectedIndex]:setSelected(true)
  end
  if self:hasCurrentLayout() then
    self:scrollSelectedIntoView()
  else
    self.scrollToSelected = true
  end
  self:focusSelectedItem()
end

-- Focuses the selected item for every input source that has the menu on its focus chain
function Menu:focusSelectedItem()
  local item = self.menuItems[self.selectedIndex]
  for inputSource in pairs(self.focusedFrom) do
    local focused = self.focusedChild[inputSource]
    if item and focused ~= item then
      self:focusChild(item, inputSource)
    elseif not item and focused then
      focused:resignFocus(inputSource)
    end
  end
end

-- Focuses the selected item
---@param inputSource InputSource
function Menu:onFocus(inputSource)
  local item = self.menuItems[self.selectedIndex]
  if item then
    self:focusChild(item, inputSource)
  end
end

-- Moves the selection up an item, from the first to the last when the menu wraps around
---@return boolean # false on the first item of a menu that doesn't wrap around, where the selection stays
function Menu:selectPreviousItem()
  if not self.wrapsAround and self.selectedIndex <= 1 then
    return false
  end
  self:setSelectedIndex(wrap(1, self.selectedIndex - 1, #self.menuItems))
  self:playMoveSfx()
  return true
end

-- Moves the selection down an item, from the last to the first when the menu wraps around
---@return boolean # false on the last item of a menu that doesn't wrap around, where the selection stays
function Menu:selectNextItem()
  if not self.wrapsAround and self.selectedIndex >= #self.menuItems then
    return false
  end
  self:setSelectedIndex(wrap(1, self.selectedIndex + 1, #self.menuItems))
  self:playMoveSfx()
  return true
end

-- Selects the item a touch landed in, scrolling it wholly into view when the menu's edge cut it off
---@param child UiElement
function Menu:selectChild(child)
  local index = tableUtils.indexOf(self.menuItems, child)
  if index and index ~= self.selectedIndex then
    self:setSelectedIndex(index)
  end
end

---Up and down move the selection, but not past the ends of a menu that doesn't wrap around. With a back button as its last
---item, a back goes to that item and then activates it
---@param inputSource InputSource
---@param dt number
---@return boolean
function Menu:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.UP) then
    return self:selectPreviousItem()
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN) then
    return self:selectNextItem()
  elseif self.supportsBackButton and inputSource:isPressed(UIKeyPress.BACK) then
    if self.selectedIndex ~= #self.menuItems then
      self:setSelectedIndex(#self.menuItems)
      self:playCancelSfx()
    else
      local selected = self.menuItems[self.selectedIndex]
      local control = selected and (selected:getControl() or selected)
      if control and control.activate then
        control:activate(inputSource)
      end
    end
  else
    return false
  end
  return true
end

function Menu:drawSelf()

end

-- Moves the selection one item per wheel step, stopping at either end
---@param dx number sideways wheel movement, which a menu ignores
---@param dy number wheel movement, positive away from the player
function Menu:onScroll(dx, dy)
  local step = dy > 0 and -1 or 1
  local index = math.max(1, math.min(#self.menuItems, self.selectedIndex + step))
  if dy ~= 0 and index ~= self.selectedIndex then
    self:setSelectedIndex(index)
    self:playMoveSfx()
  end
end

return Menu
