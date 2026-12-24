local PATH = (...):gsub('%.[^%.]+$', '')
local Button = require(PATH .. ".Button")
local Label = require(PATH .. ".Label")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")

local SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}
local NAME_PADDING = {left = 12, right = 12, top = 6, bottom = 6}
local LEAST_NAME_WIDTH = 56
local NAME_FONT_SIZE = 16
local IMAGE_OVER_NAME_SIZE = 24
local IMAGE_OVER_NAME_GAP = 2
local ICON_SIZE = 28
local ICON_PADDING = {left = 4, right = 4, top = 0, bottom = 0}
local DETAIL_GAP = 8

---@class MenuButtonGroupChoiceOptions : ButtonOptions
---@field text string? localization key of the choice's name, or the name itself when translate is false; nil for a choice drawn
--- as an image alone
---@field translate boolean? whether to translate the text, true when nil
---@field image love.Texture? a white picture the choice tints, drawn over the name, or alone for a choice without one
---@field detail string? already translated text set back beside the name, such as a player's public id; not with an image

-- Draws one choice of a menu button group, or of a popup picker's list, as a button from its theme's UI style file: its name, an
-- image over its name, or an image alone, colored for whether it is picked, with any detail set back beside its name. A name too
-- wide for its choice is written in a smaller font.
---@class MenuButtonGroupChoice : Button
---@field label Label? the choice's name, nil for a choice drawn as an image alone
---@field icon ImageContainer? the choice's image, nil for a choice of a name alone
---@field detailLabel Label? the detail beside the name, nil for a choice without one
---@overload fun(options: MenuButtonGroupChoiceOptions): MenuButtonGroupChoice
local MenuButtonGroupChoice = class(
---@param self MenuButtonGroupChoice
---@param options MenuButtonGroupChoiceOptions
function(self, options)
  assert(options.text ~= nil or options.image ~= nil, "A choice needs a text, an image or both")
  assert(options.detail == nil or (options.text ~= nil and options.image == nil), "A detail goes beside a name without an image")
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("padding", options.text and NAME_PADDING or ICON_PADDING)
  if options.detail then
    self:setLayoutRule("childGap", DETAIL_GAP)
  else
    self:setLayoutRule("layoutDirection", "topToBottom")
    self:setLayoutRule("childGap", IMAGE_OVER_NAME_GAP)
  end
  self:setLayoutRule("childAlignment", Layout.CENTER)
  if options.image then
    local size = ICON_SIZE
    if options.text then
      size = IMAGE_OVER_NAME_SIZE
    end
    self.icon = ImageContainer({image = options.image, layoutRules = {sizing = Layout.fixedSize(size, size)}})
    self:addChild(self.icon)
  end
  if options.text then
    self.label = Label({text = options.text, translate = options.translate, fontSize = NAME_FONT_SIZE, shrinksToFit = true},
                       Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
    self:addChild(self.label)
  end
  if options.detail then
    self.detailLabel = Label({text = options.detail, translate = false, fontSize = NAME_FONT_SIZE},
                             Theme.FONT_NAMES.BODY, Theme.TEXT_COLOR_NAMES.DIMMED)
    self:addChild(self.detailLabel)
  end
  self:colorName()
end, Button)

MenuButtonGroupChoice.TYPE = "MenuButtonGroupChoice"
MenuButtonGroupChoice.uiStyle = "MenuButtonGroupChoice"
MenuButtonGroupChoice.NAME_PADDING = NAME_PADDING

-- Returns the natural and smallest widths of the choice's name and the detail beside it, or of its image for a choice without one
---@return number natural
---@return number smallest
function MenuButtonGroupChoice:measureNameWidth()
  local label = self.label
  if not label then
    return ICON_SIZE, ICON_SIZE
  end
  local natural, smallest = label:measureContentWidth()
  local detailLabel = self.detailLabel
  if detailLabel then
    local detailWidth = detailLabel:measureContentWidth()
    natural = natural + DETAIL_GAP + detailWidth
    smallest = smallest + DETAIL_GAP + detailWidth
  end
  return math.max(natural, LEAST_NAME_WIDTH - NAME_PADDING.left - NAME_PADDING.right), smallest
end

-- Returns the widest natural and smallest widths of the names and images of the choice's group, which the layout fits the
-- choice to so every choice is as wide as the widest, and shrinks as far as the widest name shrinks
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

-- Writes the name, and tints the image, in the picked text color while the choice is picked and in the normal color otherwise; the
-- detail is written in the picked color or the dimmed one
function MenuButtonGroupChoice:colorName()
  local color = Theme.TEXT_COLOR_NAMES.NORMAL
  if self.isPicked then
    color = Theme.TEXT_COLOR_NAMES.PICKED
  end
  local detailLabel = self.detailLabel
  if detailLabel then
    detailLabel:setTextColorName(self.isPicked and Theme.TEXT_COLOR_NAMES.PICKED or Theme.TEXT_COLOR_NAMES.DIMMED)
  end
  local icon = self.icon
  if icon then
    icon.color = Theme.getTextColor(color)
  end
  local label = self.label
  if label then
    label:setTextColorName(color)
  end
end

-- Marks the choice as its group's picked one, or no longer that, and colors its name for it
---@param isPicked boolean
function MenuButtonGroupChoice:setPicked(isPicked)
  Button.setPicked(self, isPicked)
  self:colorName()
end

return MenuButtonGroupChoice
