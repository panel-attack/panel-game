local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local system = require("client.src.system")
local DebugSettings = require("client.src.debug.DebugSettings")

---@class MenuItemOptions : UiElementOptions

-- Lays out a row of a menu and tracks whether the menu's selection is on it, with a subclass and UI style file for each kind of row.
---@class MenuItem : UiElement
---@field TYPE string type identifier for this class
---@field control UiElement? the item's part that its presses go to, nil for a row that takes them itself
---@field onSelectedFunction function? callback function to execute when the item is selected
---@field isSelected boolean whether the menu's selection is on this item
---@overload fun(options: MenuItemOptions): MenuItem
local MenuItem = class(
  function(self, options)
  self.isSelected = false
end,
UiElement)

MenuItem.TYPE = "MenuItem"
MenuItem.PADDING = 2
local DRAW_STATES = {"default", "selected", "pressed"}
-- from the item's left edge to the element after the label is the label's width and this
local SPACE_BETWEEN = 16
-- the height a touch screen gives every part, a finger's
local TOUCH_HEIGHT = 30

-- Returns whether the game runs on a touch screen, where every part of a row is a finger high
---@return boolean
local function isOnTouchScreen()
  return system.isMobileOS() or DebugSettings.simulateMobileOS()
end

-- Returns the sizing raised to at least the size, of the same type
---@param sizing LayoutSizing?
---@param size number
---@return LayoutSizing
local function atLeast(sizing, size)
  sizing = sizing or Layout.FIT
  local min = math.max(sizing.min or 0, size)
  if sizing.type == "fixed" then
    return Layout.fixed(min)
  end
  return {type = sizing.type, min = min, max = sizing.max and math.max(sizing.max, min)}
end

-- Raises the element's height to a finger's on a touch screen, keeping its width rule, and leaves it as it is elsewhere
---@param element UiElement
function MenuItem.raiseToTouchHeight(element)
  if isOnTouchScreen() then
    local sizing = element.layoutRules.sizing or {}
    element:setLayoutRule("sizing", {horizontal = sizing.horizontal, vertical = atLeast(sizing.vertical, TOUCH_HEIGHT)})
  end
end

-- Returns the padding a row keeps inside its edges, PADDING on every side and the extra on top of it. A touch screen gives every
-- part of a row a finger's height instead of the padding above and below.
---@param extra number
---@return LayoutPadding
function MenuItem.rowPadding(extra)
  local verticalPadding = (isOnTouchScreen() and 0 or MenuItem.PADDING) + extra
  return {left = MenuItem.PADDING + extra, right = MenuItem.PADDING + extra, top = verticalPadding, bottom = verticalPadding}
end

-- Returns a label of the text for a row
---@param text string
---@param replacements table<string, string>? text replacements for localization
---@param translate boolean? whether to translate the text, true when nil
---@return Label
function MenuItem.createLabel(text, replacements, translate)
  assert(text ~= nil)
  if translate == nil then
    translate = true
  end
  return Label.createBody({
    text = text,
    replacements = replacements,
    translate = translate
  })
end

-- Lays the item out as a row of the label and the control after it, centered on each other, and gives the control the item's
-- presses
---@param label UiElement the label or left element to display
---@param control UiElement? the element after the label that sets what the row is for
function MenuItem:setLabelAndControl(label, control)
  assert(label ~= nil)
  self:setLayoutRule("padding", MenuItem.rowPadding(0))
  self:setLayoutRule("childGap", SPACE_BETWEEN - MenuItem.PADDING)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  MenuItem.raiseToTouchHeight(label)
  self.control = control or label
  self:addChild(label)
  if control ~= nil then
    MenuItem.raiseToTouchHeight(control)
    self:addChild(control)
  end
end

---Takes a label and an optional extra element and makes and combines them into a menu item of no particular kind, which draws
---nothing of its own
---@param label UiElement the label or left element to display
---@param item UiElement? optional right element to display
---@return MenuItem
function MenuItem.createMenuItem(label, item)
  local menuItem = MenuItem({})
  menuItem:setLabelAndControl(label, item)
  return menuItem
end

---Widens the menu item to the menu's width, at least as wide as it was
function MenuItem:fillMenuWidth()
  local sizing = self.layoutRules.sizing or {}
  local width = sizing.horizontal
  self:setLayoutRule("sizing", {horizontal = Layout.grow(width and width.min), vertical = sizing.vertical})
end

---Sets whether the menu's selection is on this item, which its selected draw state shows
---@param selected boolean whether the item should be selected
function MenuItem:setSelected(selected)
  self.isSelected = selected
  if selected and self.onSelectedFunction then
    self.onSelectedFunction()
  end
end

-- Returns the default, selected and pressed states
---@return string[]
function MenuItem:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the pressed state while a touch holds the row down, else the selected state while the menu's selection is on it. Only a
-- row that takes touches itself, rather than giving them to a control, is ever pressed.
---@return string
function MenuItem:getCurrentDrawState()
  if self.isPressed then
    return "pressed"
  end
  return self.isSelected and "selected" or "default"
end

---@return UiElement? # the item's part that it focuses, nil for a row that takes its presses itself
function MenuItem:getControl()
  return self.control
end

-- Focuses the item's control
---@param inputSource InputSource
function MenuItem:onFocus(inputSource)
  local control = self:getControl()
  if control then
    self:focusChild(control, inputSource)
  end
end

return MenuItem
