local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local BOX_SIZING = {horizontal = Layout.FIT, vertical = Layout.GROW}
local BOX_PADDING = {left = 12, right = 12, top = 0, bottom = 0}
local BOX_LEAST_WIDTH = 64
local PILL_SIZING = {horizontal = Layout.FIT, vertical = Layout.FIT}
local PILL_PADDING = {left = 12, right = 12, top = 4, bottom = 4}
local ACTION_PADDING = {left = 12, right = 12, top = 10, bottom = 10}
local ACTION_LEAST_WIDTH = 116
local CAPTION_FONT_SIZE = 13
local BOX_VALUE_FONT_SIZE = 17
local PILL_VALUE_FONT_SIZE = 15
local DRAW_STATES = {"default", "dashed", "highlighted"}

---@class MenuItemBadgeOptions : UiElementOptions
---@field value string the already translated value
---@field caption string? the already translated line over the value naming it, such as Best; nil for a badge of one line
---@field valueFontSize integer? 17 by default, or 15 for a pill
---@field isDashed boolean? whether it is drawn dashed, as a note on what its row is for rather than a value the row shows
---@field isHighlighted boolean? whether it is drawn filled with the picked color, as for something the player is asked to answer
---@field isAction boolean? whether it names what running its row does, such as Challenge: a pill as wide as every action's

-- A short value at a menu row's right, drawn from its theme's UI style file: a box as high as the row for a value the row shows,
-- such as a best score under the caption Best, or a pill as high as its text for a note on the row, such as Request sent.
---@class MenuItemBadge : UiElement
---@field captionLabel Label? the line over the value naming it, nil for a badge of one line
---@field label Label the value
---@field isDashed boolean whether it is drawn in its dashed state, its value in the subtitle color
---@field isHighlighted boolean whether it is drawn in its highlighted state, its value in the picked color
---@field isAction boolean whether it names what running its row does, a pill 116 wide where its row has room and 40 high
---@field isPill boolean whether it is a pill as high as its value, as a dashed or highlighted badge is, rather than a box as high as
--- its row
---@overload fun(options: MenuItemBadgeOptions): MenuItemBadge
local MenuItemBadge = class(
---@param self MenuItemBadge
---@param options MenuItemBadgeOptions
function(self, options)
  self.isDashed = options.isDashed == true
  self.isHighlighted = options.isHighlighted == true
  self.isAction = options.isAction == true
  local isNote = self.isDashed or self.isHighlighted
  self.isPill = isNote or self.isAction
  self:setLayoutRule("sizing", self.isPill and PILL_SIZING or BOX_SIZING)
  local padding = BOX_PADDING
  if self.isAction then
    padding = ACTION_PADDING
  elseif self.isPill then
    padding = PILL_PADDING
  end
  self:setLayoutRule("padding", padding)
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", Layout.CENTER)
  if options.caption then
    self.captionLabel = Label({text = options.caption, translate = false, fontName = Theme.FONT_NAMES.STRONG,
                               fontSize = CAPTION_FONT_SIZE, textColorName = self:getCaptionColorName(false)})
    self:addChild(self.captionLabel)
  end
  local defaultFontSize = BOX_VALUE_FONT_SIZE
  if self.isPill then
    defaultFontSize = PILL_VALUE_FONT_SIZE
  end
  self.label = Label({text = options.value, translate = false, fontName = Theme.FONT_NAMES.STRONG,
                      fontSize = options.valueFontSize or defaultFontSize,
                      textColorName = self:getValueColorName(false)})
  self:addChild(self.label)
end, UIElement)

MenuItemBadge.TYPE = "MenuItemBadge"
MenuItemBadge.uiStyle = "MenuItemBadge"

-- Returns the width the texts take at least, which keeps a box of short texts 64 wide with its padding, an action 116 unless its
-- row is too narrow for that, and any other pill no wider than its value
---@return number natural
---@return number smallest
function MenuItemBadge:measureContentWidth()
  if self.isAction then
    return ACTION_LEAST_WIDTH - ACTION_PADDING.left - ACTION_PADDING.right, 0
  end
  local width = 0
  if not self.isPill then
    width = BOX_LEAST_WIDTH - BOX_PADDING.left - BOX_PADDING.right
  end
  return width, width
end

---@param isDimmed boolean
---@return ThemeTextColorName # the dimmed color while its row is set back, else the subtitle color
function MenuItemBadge:getCaptionColorName(isDimmed)
  return isDimmed and Theme.TEXT_COLOR_NAMES.DIMMED or Theme.TEXT_COLOR_NAMES.SUBTITLE
end

---@param isDimmed boolean
---@return ThemeTextColorName # the dimmed color while its row is set back, else the picked color while it is highlighted, else
--- the subtitle color while it is dashed, else the normal color
function MenuItemBadge:getValueColorName(isDimmed)
  if isDimmed then
    return Theme.TEXT_COLOR_NAMES.DIMMED
  elseif self.isHighlighted then
    return Theme.TEXT_COLOR_NAMES.PICKED
  end
  return self.isDashed and Theme.TEXT_COLOR_NAMES.SUBTITLE or Theme.TEXT_COLOR_NAMES.NORMAL
end

-- Writes the texts in the dimmed color, as for a row set back, or in their own colors again
---@param isDimmed boolean
function MenuItemBadge:setDimmed(isDimmed)
  if self.captionLabel then
    self.captionLabel:setTextColorName(self:getCaptionColorName(isDimmed))
  end
  self.label:setTextColorName(self:getValueColorName(isDimmed))
end

---@return string[]
function MenuItemBadge:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the highlighted state for a highlighted badge, the dashed state for a dashed one
---@return string
function MenuItemBadge:getCurrentDrawState()
  if self.isHighlighted then
    return "highlighted"
  end
  return self.isDashed and "dashed" or "default"
end

return MenuItemBadge
