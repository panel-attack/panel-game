local PATH = (...):gsub('%.[^%.]+$', '')
local Button = require(PATH .. ".Button")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")

-- the room left and right of a choice's name
local NAME_PADDING = 12
-- the narrowest a choice is, however short the names in its group
local MIN_WIDTH = 56
local NAME_FONT_SIZE = 16

---@class MenuButtonGroupChoiceOptions : ButtonOptions
---@field text string localization key of the choice's name, or the name itself when translate is false
---@field translate boolean? whether to translate the text, true when nil

-- Draws one choice of a menu button group as a button from its theme's UI style file, coloring its name for whether it is picked
-- or its row is selected.
---@class MenuButtonGroupChoice : Button
---@field label Label the choice's name
---@field isRowSelected boolean whether the menu's selection is on the choice's row
---@overload fun(options: MenuButtonGroupChoiceOptions): MenuButtonGroupChoice
local MenuButtonGroupChoice = class(
---@param self MenuButtonGroupChoice
---@param options MenuButtonGroupChoiceOptions
function(self, options)
  assert(options.text ~= nil, "A choice needs a text")
  self.isRowSelected = false
  self:setLayoutRule("sizing", {horizontal = Layout.fit(MIN_WIDTH), vertical = Layout.GROW})
  self:setLayoutRule("padding", {left = NAME_PADDING, right = NAME_PADDING, top = 0, bottom = 0})
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self.label = Label({text = options.text, translate = options.translate, fontName = Theme.FONT_NAMES.STRONG, fontSize = NAME_FONT_SIZE,
                      textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
  self:addChild(self.label)
end, Button)

MenuButtonGroupChoice.TYPE = "MenuButtonGroupChoice"
MenuButtonGroupChoice.uiStyle = "MenuButtonGroupChoice"

-- Returns the widest natural and smallest widths of the names of the choice's group, which the layout fits the choice to so every
-- choice is as wide as the widest
---@return number natural
---@return number smallest
function MenuButtonGroupChoice:measureContentWidth()
  local natural, smallest = 0, 0
  for _, choice in ipairs(self.parent.buttons) do
    local choiceNatural, choiceSmallest = choice.label:measureContentWidth()
    natural = math.max(natural, choiceNatural)
    smallest = math.max(smallest, choiceSmallest)
  end
  return natural, smallest
end

-- Writes the name in the picked text color while the choice is picked, in the normal color while the selection is on its row, and
-- in the subtitle color otherwise
function MenuButtonGroupChoice:colorName()
  local colorName = Theme.TEXT_COLOR_NAMES.SUBTITLE
  if self.isPicked then
    colorName = Theme.TEXT_COLOR_NAMES.PICKED
  elseif self.isRowSelected then
    colorName = Theme.TEXT_COLOR_NAMES.NORMAL
  end
  self.label:setTextColorName(colorName)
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
