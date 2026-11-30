local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local TextButton = require(PATH .. ".TextButton")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local system = require("client.src.system")
local DebugSettings = require("client.src.debug.DebugSettings")

---@class MenuItem : UiElement
---@field TYPE string type identifier for this class
---@field textButton TextButton? optional reference to a text button if this item contains one
---@field control UiElement? the item's part that its presses go to
---@field onSelectedFunction function? callback function to execute when the item is selected
---@field isSelected boolean whether the menu's selection is on this item

---@class MenuItemOptions : UiElementOptions

---@class MenuItem
---@overload fun(options: MenuItemOptions): MenuItem
local MenuItem = class(
  function(self, options)
  self.TYPE = "MenuItem"
  self.isSelected = false
end,
UiElement)

MenuItem.PADDING = 2
local DRAW_STATES = {"default", "selected"}
-- from the item's left edge to the element after the label is the label's width and this
local SPACE_BETWEEN = 16
-- the height a touch screen gives every part, a finger's
local TOUCH_HEIGHT = 30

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

-- Raises the element's height to a finger's, keeping its width rule
---@param element UiElement
local function raiseToTouchHeight(element)
  local sizing = element.layoutRules.sizing or {}
  element:setLayoutRule("sizing", {horizontal = sizing.horizontal, vertical = atLeast(sizing.vertical, TOUCH_HEIGHT)})
end

---Takes a label and an optional extra element and makes and combines them into a menu item which is suitable for inserting into a menu
---@param label UiElement the label or left element to display
---@param item UiElement? optional right element to display
---@return MenuItem
function MenuItem.createMenuItem(label, item)
  assert(label ~= nil)

  local mobile = system.isMobileOS() or DebugSettings.simulateMobileOS()
  -- a touch screen gives every part a finger's height instead of the padding
  local verticalPadding = mobile and 0 or MenuItem.PADDING
  local menuItem = MenuItem({
    layoutRules = {
      padding = {left = MenuItem.PADDING, right = MenuItem.PADDING, top = verticalPadding, bottom = verticalPadding},
      childGap = SPACE_BETWEEN - MenuItem.PADDING,
      childAlignment = Layout.CENTER_VERTICALLY,
    }
  })

  if mobile then
    raiseToTouchHeight(label)
  end
  menuItem.control = item or label
  menuItem:addChild(label)
  if item ~= nil then
    if mobile then
      raiseToTouchHeight(item)
    end
    menuItem:addChild(item)
  end

  return menuItem
end

---Creates a menu item with just a button, using a pre-created Label
---@param label Label the label to use for the button
---@param onClick function callback function when the button is clicked
---@param width number? optional width for the button (defaults to 140)
---@return MenuItem
function MenuItem.createButtonMenuItemWithLabel(label, onClick, width)
  assert(label ~= nil)
  local BUTTON_WIDTH = width or 140

  local textButton = TextButton({
    label = label,
    onClick = onClick,
    layoutRules = {sizing = {horizontal = Layout.fixed(BUTTON_WIDTH)}}
  })

  local menuItem = MenuItem.createMenuItem(textButton)
  menuItem.textButton = textButton

  return menuItem
end

---Creates a menu item with just a button
---@param text string the text to display on the button
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param onClick function callback function when the button is clicked
---@param width number? optional width for the button (defaults to 140)
---@return MenuItem
function MenuItem.createButtonMenuItem(text, replacements, translate, onClick, width)
  assert(text ~= nil)
  if translate == nil then
    translate = true
  end

  local label = Label({
    text = text,
    replacements = replacements,
    translate = translate
  })

  return MenuItem.createButtonMenuItemWithLabel(label, onClick, width)
end

---Creates a menu item with a label followed by a button
---@param labelText string the text for the left label
---@param labelTextReplacements table<string, string>? optional text replacements for label localization
---@param labelTextTranslate boolean? whether to translate the label text (defaults to true)
---@param buttonText string the text for the button
---@param buttonTextReplacements table<string, string>? optional text replacements for button localization
---@param buttonTextTranslate boolean? whether to translate the button text (defaults to true)
---@param buttonOnClick function callback function when the button is clicked
---@param width number? optional width for the button (defaults to 140)
---@return MenuItem
function MenuItem.createLabeledButtonMenuItem(labelText, labelTextReplacements, labelTextTranslate, buttonText, buttonTextReplacements, buttonTextTranslate, buttonOnClick, width)
  assert(labelText ~= nil)
  assert(buttonText ~= nil)
  assert(buttonOnClick ~= nil)
  local BUTTON_WIDTH = width or 140
  if labelTextTranslate == nil then
    labelTextTranslate = true
  end
  if buttonTextTranslate == nil then
    buttonTextTranslate = true
  end

  local label = Label({text = labelText, replacements = labelTextReplacements, translate = labelTextTranslate})
  local textButton = TextButton({
    label = Label({text = buttonText, replacements = buttonTextReplacements, translate = buttonTextTranslate}),
    onClick = buttonOnClick,
    layoutRules = {sizing = {horizontal = Layout.fixed(BUTTON_WIDTH)}}
  })

  local menuItem = MenuItem.createMenuItem(label, textButton)
  menuItem.textButton = textButton

  return menuItem
end

---Creates a menu item with a label and a stepper control
---@param text string the text for the label
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param stepper UiElement the stepper control element
---@return MenuItem
function MenuItem.createStepperMenuItem(text, replacements, translate, stepper)
  assert(text ~= nil)
  assert(stepper ~= nil)
  if translate == nil then
    translate = true
  end
  local label = Label({text = text, replacements = replacements, translate = translate})
  local menuItem = MenuItem.createMenuItem(label, stepper)
  
  return menuItem
end

---Creates a menu item with a label and a toggle button group
---@param text string the text for the label
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param toggleButtonGroup UiElement the toggle button group element
---@return MenuItem
function MenuItem.createToggleButtonGroupMenuItem(text, replacements, translate, toggleButtonGroup)
  assert(text ~= nil)
  assert(toggleButtonGroup ~= nil)
  if translate == nil then
    translate = true
  end
  local label = Label({text = text, replacements = replacements, translate = translate})
  local menuItem = MenuItem.createMenuItem(label, toggleButtonGroup)
  
  return menuItem
end

---Creates a menu item with a label and a slider control
---@param text string the text for the label
---@param replacements table<string, string>? optional text replacements for localization
---@param translate boolean? whether to translate the text (defaults to true)
---@param slider UiElement the slider control element
---@return MenuItem
function MenuItem.createSliderMenuItem(text, replacements, translate, slider)
  assert(text ~= nil)
  assert(slider ~= nil)
  if translate == nil then
    translate = true
  end
  local label = Label({text = text, replacements = replacements, translate = translate})
  local menuItem = MenuItem.createMenuItem(label, slider)

  return menuItem
end

function MenuItem.createBoolSelectorMenuItem(text, replacements, translate, boolSelector)
  assert(text ~= nil)
  assert(boolSelector ~= nil)
  if translate == nil then
    translate = true
  end
  local label = Label({text = text, replacements = replacements, translate = translate})
  local menuItem = MenuItem.createMenuItem(label, boolSelector)

  return menuItem
end

---Widens the menu item to the menu's width, stretching its button with it so the label stays centered
function MenuItem:fillMenuWidth()
  local sizing = self.layoutRules.sizing or {}
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = sizing.vertical})
  if self.textButton then
    local buttonSizing = self.textButton.layoutRules.sizing or {}
    local buttonWidth = buttonSizing.horizontal
    self.textButton:setLayoutRule("sizing", {horizontal = Layout.grow(buttonWidth and buttonWidth.min), vertical = buttonSizing.vertical})
  end
end

---Sets whether the menu's selection is on this item, which its selected draw state shows
---@param selected boolean whether the item should be selected
function MenuItem:setSelected(selected)
  self.isSelected = selected
  if selected and self.onSelectedFunction then
    self.onSelectedFunction()
  end
end

-- Returns the default and selected states
---@return string[]
function MenuItem:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the selected state while the menu's selection is on the item
---@return string
function MenuItem:getCurrentDrawState()
  return self.isSelected and "selected" or "default"
end

---Draws the menu item background and selection highlight
function MenuItem:drawSelf()
  local baseOpacity = 0.15
  if self.isSelected then
    local selectedAdditionalOpacity = 0.5
    local fillOpacity = (math.cos(6 * love.timer.getTime()) + 1) / 16 + baseOpacity + selectedAdditionalOpacity
    local borderOpacity = (math.cos(6 * love.timer.getTime()) + 1) / 4 + baseOpacity + selectedAdditionalOpacity
    local bgColor = GAME.theme.colors.menuSelectedBackgroundColor
    local borderColor = GAME.theme.colors.menuSelectedBorderColor
    GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height, bgColor[1], bgColor[2], bgColor[3], fillOpacity)
    GraphicsUtil.drawRectangle("line", 0, 0, self.layoutRect.width, self.layoutRect.height, borderColor[1], borderColor[2], borderColor[3], borderOpacity)
  else
    local bgColor = GAME.theme.colors.menuDefaultBackgroundColor
    local borderColor = GAME.theme.colors.menuDefaultBorderColor
    GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height, bgColor[1], bgColor[2], bgColor[3], baseOpacity)
    GraphicsUtil.drawRectangle("line", 0, 0, self.layoutRect.width, self.layoutRect.height, borderColor[1], borderColor[2], borderColor[3], baseOpacity)
  end
end

---@return UiElement? # the item's part that it focuses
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
