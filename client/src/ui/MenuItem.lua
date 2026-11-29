local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

-- How big a row's title, subtitle and icon are
---@class MenuItemTextSizes
---@field title integer the title's font size
---@field subtitle integer the subtitle's font size
---@field icon number the icon's width and height

---@class MenuItemOptions : UiElementOptions
---@field title string? localization key of the row's title, or the text itself when translate is false
---@field replacements string[]? the texts the title's marked parts are replaced with
---@field translate boolean? whether the title and subtitle are localization keys, true when nil
---@field subtitle string? localization key of the line under the title
---@field icon string? name of the picture in the theme's menu/icons folder drawn left of the title
---@field textSizes MenuItemTextSizes? how big the title, subtitle and icon are, MenuItem.TEXT_SIZES when nil
---@field centersTexts boolean? whether the texts are centered in the row with little room at its sides, as for one of a few
--- buttons side by side, rather than at its left; such a row is as wide as its texts unless widened
---@field leastWidth number? how wide the row is at least: MenuItem.WIDTH when nil, or none for a row that centers its texts

-- Lays out a row of a menu and tracks whether the menu's selection is on it, with a subclass and UI style file for each kind of row.
---@class MenuItem : UiElement
---@field TYPE string type identifier for this class
---@field control UiElement? the item's part that its presses go to, nil for a row that takes them itself
---@field onSelectedFunction function? callback function to execute when the item is selected
---@field isSelected boolean whether the menu's selection is on this item
---@field icon ImageContainer? the picture left of the title, nil for a row without one
---@field title Label? the row's title, nil for a row not made with addIconAndTexts
---@field subtitle Label? the line under the title, nil for a row without one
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

-- how wide a row made with addIconAndTexts is at least, the width of the new menu's list
MenuItem.WIDTH = 470

-- the sizes of the title, subtitle and icon of a row that names none
---@type MenuItemTextSizes
MenuItem.TEXT_SIZES = {title = 20, subtitle = 14, icon = 26}
-- the sizes of the title, subtitle and icon of a main menu row, larger as the main menu has few rows
---@type MenuItemTextSizes
MenuItem.MAIN_MENU_TEXT_SIZES = {title = 24, subtitle = 16, icon = 32}
-- the room left of the icon and right of the row's last part
local ICON_AND_TEXTS_PADDING_LEFT = 22
local ICON_AND_TEXTS_PADDING_RIGHT = 18
-- the room left and right of the texts of a row that centers them
local CENTERED_TEXTS_PADDING = 8
-- the room above and below a row's texts
local TEXTS_PADDING_VERTICAL = 8
-- the room a switch leaves right of itself on top of the row's right padding, which puts its right edge as far in from the
-- row's right as the icon's left edge is from the row's left
MenuItem.CONTROL_INSET_RIGHT = ICON_AND_TEXTS_PADDING_LEFT - ICON_AND_TEXTS_PADDING_RIGHT
-- the room between the icon, the texts and the parts after them
local ICON_AND_TEXTS_GAP = 20
-- the room between the title and the subtitle
local TITLE_GAP = 2

-- Returns the padding a row keeps inside its edges, PADDING on every side and the extra on top of it
---@param extra number
---@return LayoutPadding
function MenuItem.rowPadding(extra)
  local padding = MenuItem.PADDING + extra
  return {left = padding, right = padding, top = padding, bottom = padding}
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

-- Lays the row out as an optional icon, the title and an optional subtitle under it, as high as they are and their padding but
-- never lower than a touch target, and at least as wide as its least width. The parts added after them go at the row's right.
---@param options MenuItemOptions
function MenuItem:addIconAndTexts(options)
  assert(options.title ~= nil, "A row needs a title")
  local textSizes = options.textSizes or MenuItem.TEXT_SIZES
  local translate = options.translate ~= false
  local paddingLeft = options.centersTexts and CENTERED_TEXTS_PADDING or ICON_AND_TEXTS_PADDING_LEFT
  local paddingRight = options.centersTexts and CENTERED_TEXTS_PADDING or ICON_AND_TEXTS_PADDING_RIGHT
  self:setLayoutRule("padding", {left = paddingLeft, right = paddingRight, top = 0, bottom = 0})
  self:setLayoutRule("childGap", ICON_AND_TEXTS_GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  local leastWidth = options.leastWidth or (options.centersTexts and 0 or MenuItem.WIDTH)
  self:setLayoutRule("sizing", {horizontal = Layout.fit(leastWidth), vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)})

  if options.icon then
    self.icon = ImageContainer({
      image = GAME.theme:loadMenuImage("icons/" .. options.icon),
      color = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL),
      layoutRules = {sizing = Layout.fixedSize(textSizes.icon, textSizes.icon)}
    })
    self:addChild(self.icon)
  end
  local texts = UiElement({layoutRules = {
    sizing = {horizontal = Layout.grow(0)},
    padding = {left = 0, right = 0, top = TEXTS_PADDING_VERTICAL, bottom = TEXTS_PADDING_VERTICAL},
    layoutDirection = "topToBottom",
    childGap = TITLE_GAP,
    childAlignment = {x = options.centersTexts and "center" or "left"}
  }})
  self.title = Label({text = options.title, replacements = options.replacements, translate = translate, fontName = "strong",
                      fontSize = textSizes.title, textColorName = Theme.TEXT_COLOR_NAMES.NORMAL})
  texts:addChild(self.title)
  if options.subtitle then
    self.subtitle = Label({text = options.subtitle, translate = translate, fontName = "strong", fontSize = textSizes.subtitle,
                           textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
    texts:addChild(self.subtitle)
  end
  self:addChild(texts)
end

-- Adds the control that sets what the row is for after the row's texts, at its right, and gives it the row's presses and the
-- touches across the row's whole height
---@param control UiElement
---@param insetRight number? room the control leaves right of itself on top of the row's right padding, none when nil
function MenuItem:addControl(control, insetRight)
  self.control = control
  control.spansParentHeightForTouch = true
  if insetRight then
    local padding = self.layoutRules.padding
    self:setLayoutRule("padding", {left = padding.left, right = padding.right + insetRight, top = padding.top, bottom = padding.bottom})
  end
  self:addChild(control)
end

-- Writes the title, and tints the icon, in the theme's selected color while the selection is on the row and in its normal text
-- color otherwise, and has a control that colors itself for the row's selection do so
function MenuItem:colorForSelection()
  if not self.title then
    return
  end
  local colorName = self.isSelected and Theme.TEXT_COLOR_NAMES.SELECTED or Theme.TEXT_COLOR_NAMES.NORMAL
  self.title:setTextColorName(colorName)
  if self.icon then
    self.icon.color = Theme.getTextColor(colorName)
  end
  if self.control and self.control.colorForRowSelection then
    self.control:colorForRowSelection(self.isSelected)
  end
end

-- Lays the item out as a row of the label and the control after it, centered on each other, and gives the control the item's
-- presses and the touches across the row's whole height
---@param label UiElement the label or left element to display
---@param control UiElement? the element after the label that sets what the row is for
function MenuItem:setLabelAndControl(label, control)
  assert(label ~= nil)
  self:setLayoutRule("padding", MenuItem.rowPadding(0))
  self:setLayoutRule("childGap", SPACE_BETWEEN - MenuItem.PADDING)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self.control = control or label
  self:addChild(label)
  if control ~= nil then
    control.spansParentHeightForTouch = true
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

---Sets whether the menu's selection is on this item, which its selected draw state and the color of its title and icon show
---@param selected boolean whether the item should be selected
function MenuItem:setSelected(selected)
  self.isSelected = selected
  self:colorForSelection()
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
