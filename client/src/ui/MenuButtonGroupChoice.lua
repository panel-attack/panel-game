local PATH = (...):gsub('%.[^%.]+$', '')
local Button = require(PATH .. ".Button")
local Label = require(PATH .. ".Label")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")

-- the room left and right of a choice's name
local NAME_PADDING = 12
-- the narrowest a choice with a name is, however short the names in its group
local MIN_WIDTH = 56
local NAME_FONT_SIZE = 16
-- the width and height of a choice's icon
local ICON_SIZE = 28
-- the room left and right of a choice's icon, narrower than a name's so a row fits a group of many icons
local ICON_PADDING = 4

---@class MenuButtonGroupChoiceOptions : ButtonOptions
---@field text string? localization key of the choice's name, or the name itself when translate is false; nil for a choice drawn
--- as an icon
---@field translate boolean? whether to translate the text, true when nil
---@field image love.Texture? the icon the choice is drawn as in place of a name, a white picture the choice tints

-- Draws one choice of a menu button group as a button from its theme's UI style file, with its name or icon colored for whether
-- it is picked or its row is selected.
---@class MenuButtonGroupChoice : Button
---@field label Label? the choice's name, nil for a choice drawn as an icon
---@field icon ImageContainer? the choice's icon, nil for a choice with a name
---@field isRowSelected boolean whether the menu's selection is on the choice's row
---@overload fun(options: MenuButtonGroupChoiceOptions): MenuButtonGroupChoice
local MenuButtonGroupChoice = class(
---@param self MenuButtonGroupChoice
---@param options MenuButtonGroupChoiceOptions
function(self, options)
  assert((options.text ~= nil) ~= (options.image ~= nil), "A choice needs either a text or an image")
  self.isRowSelected = false
  local padding = options.image and ICON_PADDING or NAME_PADDING
  self:setLayoutRule("sizing", {horizontal = options.image and Layout.FIT or Layout.fit(MIN_WIDTH), vertical = Layout.GROW})
  self:setLayoutRule("padding", {left = padding, right = padding, top = 0, bottom = 0})
  self:setLayoutRule("childAlignment", Layout.CENTER)
  if options.image then
    self.icon = ImageContainer({image = options.image, layoutRules = {sizing = Layout.fixedSize(ICON_SIZE, ICON_SIZE)}})
    self:addChild(self.icon)
  else
    self.label = Label({text = options.text, translate = options.translate, fontName = Theme.FONT_NAMES.STRONG,
                        fontSize = NAME_FONT_SIZE, textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE, shrinksToFit = true})
    self:addChild(self.label)
  end
  self:colorName()
end, Button)

MenuButtonGroupChoice.TYPE = "MenuButtonGroupChoice"
MenuButtonGroupChoice.uiStyle = "MenuButtonGroupChoice"

-- Returns the natural and smallest widths of the choice's name or icon
---@return number natural
---@return number smallest
function MenuButtonGroupChoice:measureNameWidth()
  if self.icon then
    return ICON_SIZE, ICON_SIZE
  end
  return self.label:measureContentWidth()
end

-- Returns the widest natural and smallest widths of the names and icons of the choice's group, which the layout fits the choice
-- to so every choice is as wide as the widest
---@return number natural
---@return number smallest
function MenuButtonGroupChoice:measureContentWidth()
  local natural, smallest = 0, 0
  for _, choice in ipairs(self.parent.buttons) do
    local choiceNatural, choiceSmallest = choice:measureNameWidth()
    natural = math.max(natural, choiceNatural)
    smallest = math.max(smallest, choiceSmallest)
  end
  return natural, smallest
end

-- Writes the name, or tints the icon, in the picked text color while the choice is picked, in the normal color while the
-- selection is on its row, and in the subtitle color otherwise
function MenuButtonGroupChoice:colorName()
  local colorName = Theme.TEXT_COLOR_NAMES.SUBTITLE
  if self.isPicked then
    colorName = Theme.TEXT_COLOR_NAMES.PICKED
  elseif self.isRowSelected then
    colorName = Theme.TEXT_COLOR_NAMES.NORMAL
  end
  if self.icon then
    self.icon.color = Theme.getTextColor(colorName)
  else
    self.label:setTextColorName(colorName)
  end
end

-- Marks the choice as its group's picked one, or no longer that, and colors its name for it
---@param isPicked boolean
function MenuButtonGroupChoice:setPicked(isPicked)
  Button.setPicked(self, isPicked)
  self:colorName()
end

-- Colors the name for whether the menu's selection is on the choice's row
---@param isRowSelected boolean
function MenuButtonGroupChoice:colorForRowSelection(isRowSelected)
  self.isRowSelected = isRowSelected
  self:colorName()
end

return MenuButtonGroupChoice
