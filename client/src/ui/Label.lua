local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local Theme = require("client.src.mods.Theme")
local utf8 = require("common.lib.utf8Additions")

local NO_SIZING = {}

-- Returns how many lines LÖVE writes the text on without wrapping it: one per line break, and one for what follows the last
---@param text string
---@return integer
local function countLines(text)
  local _, breaks = text:gsub("\n", "")
  if text == "" or text:sub(-1) == "\n" then
    return breaks
  end
  return breaks + 1
end

-- Returns the width of the text's widest character but its spaces in the font, the narrowest the text wraps to, as LÖVE breaks a
-- word too wide for its line at the character that fits
---@param font love.Font
---@param text string
---@return number
local function getWidestCharacterWidth(font, text)
  local widest = 0
  for _, codepoint in utf8.codes(text) do
    local character = utf8.char(codepoint)
    if not character:find("%s") then
      widest = math.max(widest, font:getWidth(character))
    end
  end
  return widest
end

-- Returns the text's parts that a line may break after, each ending in one of the characters, the last ending the text
---@param text string
---@param characters string
---@return string[]
local function splitAfter(text, characters)
  local set = characters:gsub("%p", "%%%0")
  local parts = {}
  for part in text:gmatch("[^" .. set .. "]*[" .. set .. "]?") do
    if part ~= "" then
      parts[#parts + 1] = part
    end
  end
  return parts
end

-- Returns the text with a line break after each of the characters where the line would otherwise grow wider than the width,
-- putting as many of its parts on a line as fit; a part wider than the width alone is left to break at its spaces, or at the
-- character that fits
---@param font love.Font
---@param text string
---@param characters string
---@param width number
---@return string
local function breakAfter(font, text, characters, width)
  local lines = {}
  local line = ""
  for _, part in ipairs(splitAfter(text, characters)) do
    if line ~= "" and font:getWidth(line .. part) > width then
      lines[#lines + 1] = line
      line = part
    else
      line = line .. part
    end
  end
  lines[#lines + 1] = line
  return table.concat(lines, "\n")
end

---@class LabelOptions : UiElementOptions
---@field text string The raw text or localization key
---@field translate boolean? Whether the game looks for a localization for text or not
---@field replacements string[]? Additional strings to perform string format on a localized key with parts marked for replacement
---@field fontSize integer? The size of the font
---@field wraps boolean? wraps the text at the width the layout gives the label
---@field wrapWidth number? wraps the text, the label being at most this wide with its padding: its sizing.horizontal.max
---@field textAlign ("left" | "center" | "right")? how the text's lines are aligned within the label, left if not given
---@field breaksAfter string? characters a wrapping line may also break after, such as the slashes of a path, which has no spaces
---@field padding number? Uniform padding on all sides in pixels
---@field paddingTop number? Top padding in pixels
---@field paddingRight number? Right padding in pixels
---@field paddingBottom number? Bottom padding in pixels
---@field paddingLeft number? Left padding in pixels
---@field shrinksToFit boolean? fits the text to the width the layout gives the label by shrinking its font, cutting its end
--- where even the smallest size doesn't fit

-- Text, sized by the layout to fit it unless its sizing is fixed. Text that wraps or fits its width is laid out again at
-- the width the layout gives it.
---@class Label : UiElement
---@field text string The raw text or localization key
---@field translate boolean Whether the game looks for a localization for text or not
---@field replacementTable string[]? Additional strings to perform string format on a localized key with parts marked for replacement
---@field shownText string the text shown, translated when the label translates
---@field shorterTexts string[]? what may stand in for the shown text where it doesn't fit, longest first
---@field fittedText string? the one of the shown text and the shorter ones that shrinking text was last laid out with
---@field fontSize integer The size of the font
---@field fontName ThemeFontName The theme's font the text is written in
---@field wraps boolean true for text that wraps at the label's width
---@field shrinksToFit boolean true for text whose font shrinks until it fits the label's width
---@field textAlign ("left" | "center" | "right") how the text's lines are aligned within the label
---@field breaksAfter string? characters a wrapping line may also break after, besides its spaces
---@field fillColors table? List of red, green, blue, and alpha color for fill, no fill if nil
---@field strokeColors table? List of red, green, blue, and alpha color for stroke, no stroke if nil
---@field textColor number[] the theme's color of the text, its red, green and blue from 0 to 1, see Theme.getTextColor
---@field opacity number how opaque the text is drawn, from 0 to 1, 1 unless an animation fades it
---@field outlineColor number[]? the red, green, blue and alpha of the line around the text's letters, nil for none
---@field textShader love.Shader? the shader the text's letters are drawn with, not their outline, nil for none
---@field drawable love.TextBatch Cached love.TextBatch for redrawing
---@field contentWidth number the width of the text on one line, wrapped or fitted at its width cap, with the padding
---@field smallestWidth number the narrowest the label gets with the padding: its whole text, its widest character when it wraps,
--- or Label.SHRINKING_TEXT_SMALLEST_WIDTH when it shrinks
---@field contentHeight number the height of the laid out text with the padding
---@field formattedWidth number? the label's width the text was last laid out at, nil for text that doesn't depend on it
---@field lineCount integer how many lines the text was last laid out on
---@field shownFontSize integer the size the text was last laid out in: its font size, or the size shrinking text fitted at
---@field isCut boolean whether shrinking text is too wide for the label even at the smallest size, so its end isn't drawn
---@field paddingTop number Top padding in pixels
---@field paddingRight number Right padding in pixels
---@field paddingBottom number Bottom padding in pixels
---@field paddingLeft number Left padding in pixels
---@overload fun(options: LabelOptions, fontName: ThemeFontName, textColorName: ThemeTextColorName): Label
local Label = class(
  ---@param self Label
  ---@param options LabelOptions
  ---@param fontName ThemeFontName the theme's font the text is written in, one of Theme.FONT_NAMES
  ---@param textColorName ThemeTextColorName the theme's color the text is written in, one of Theme.TEXT_COLOR_NAMES
  function(self, options, fontName, textColorName)
    if not fontName then
      error("A label needs a fontName, one of Theme.FONT_NAMES, or to be made by Label.createBody or Label.createDimmed")
    end
    if not textColorName then
      error("A label needs a textColorName, one of Theme.TEXT_COLOR_NAMES, or to be made by Label.createBody or Label.createDimmed")
    end
    self.textAlign = options.textAlign or "left"
    self.wraps = options.wraps or options.wrapWidth ~= nil
    self.breaksAfter = options.breaksAfter
    self.shrinksToFit = options.shrinksToFit or false
    self.fontSize = options.fontSize or GraphicsUtil.fontSize
    self.fontName = fontName
    local padding = options.padding or 0
    self.paddingTop = options.paddingTop or padding
    self.paddingRight = options.paddingRight or padding
    self.paddingBottom = options.paddingBottom or padding
    self.paddingLeft = options.paddingLeft or padding
    self.textColor = Theme.getTextColor(textColorName)
    self.opacity = 1
    self.isCut = false
    if options.wrapWidth then
      self:limitWidth(options.wrapWidth)
    end

    self:setText(options.text, options.replacements, options.translate)
  end,
  UIElement
)
Label.TYPE = "Label"
Label.SMALLEST_FONT_SIZE = 8
Label.SHRINKING_TEXT_SMALLEST_WIDTH = 16
Label.SMALLEST_FONT_SIZE_BEFORE_SHORTER_TEXT = 11

-- Returns a label of running text, written in the theme's body font and normal text color
---@param options LabelOptions
---@return Label
function Label.createBody(options)
  return Label(options, Theme.FONT_NAMES.BODY, Theme.TEXT_COLOR_NAMES.NORMAL)
end

-- Returns a label of running text set back from the rest, written in the theme's body font and dimmed text color
---@param options LabelOptions
---@return Label
function Label.createDimmed(options)
  return Label(options, Theme.FONT_NAMES.BODY, Theme.TEXT_COLOR_NAMES.DIMMED)
end

function Label:getEffectiveDimensions()
  return self.drawable:getDimensions()
end

-- Shows the text, doing nothing when it shows it already
---@param text string? the text, or its localization key when it is translated; nil for none
---@param replacementTable table? the values its placeholders are replaced with, nil to keep the ones it has
---@param translate boolean? whether the text is a localization key, nil to keep what it was
function Label:setText(text, replacementTable, translate)
  local keepsReplacements = replacementTable == nil or replacementTable == self.replacementTable
  local keepsTranslate = translate == nil or translate == self.translate
  if text == self.text and keepsReplacements and keepsTranslate then
    return
  end

  if translate ~= nil then
    self.translate = translate
  elseif self.translate == nil then
    self.translate = true
  end

  if replacementTable then
    -- list of parameters for translating the label (e.g. numbers/names to replace placeholders with)
    self.replacementTable = replacementTable
  elseif not self.replacementTable then
    self.replacementTable = {}
  end

  if text then
    self.text = text
  else
    self.text = ""
  end
  self.shorterTexts = nil

  if self.translate then
    -- always need a new text cause the font might have changed
    self.drawable = GraphicsUtil.newText(self:getFont(), loc(self.text, unpack(self.replacementTable)))
  else
    if not self.drawable then
      self.drawable = GraphicsUtil.newText(self:getFont(), self.text)
    end
  end

  self:refreshFormatting()
end

-- Shows the text, already translated, in a label that shrinks to fit, or the longest of the shorter ones where the text would
-- shrink too much to be read
---@param text string
---@param shorterTexts string[] longest first
function Label:setTextOrShorter(text, shorterTexts)
  self:setText(text, nil, false)
  self.shorterTexts = shorterTexts
  self:refreshFormatting()
end

-- Caps the label's width, its padding included, through its width sizing; a fixed width is left as it is
---@param most number?
function Label:limitWidth(most)
  local sizing = self.layoutRules.sizing or NO_SIZING
  local width = sizing.horizontal or Layout.FIT
  if width.type ~= "fixed" and width.max ~= most then
    self:setHorizontalSizing({type = width.type, min = width.min, max = most})
  end
end

-- Wraps the text at the label's width, which is at most the wrap width
---@param wrapWidth number the widest the label is with its padding
---@param textAlign ("left" | "center" | "right")? how the wrapped lines are aligned, unchanged if not given
function Label:setWrap(wrapWidth, textAlign)
  self.wraps = true
  self.textAlign = textAlign or self.textAlign
  self:limitWidth(wrapWidth)
  self:refreshFormatting()
end

function Label:setPadding(padding, paddingTop, paddingRight, paddingBottom, paddingLeft)
  if padding then
    self.paddingTop = paddingTop or padding
    self.paddingRight = paddingRight or padding
    self.paddingBottom = paddingBottom or padding
    self.paddingLeft = paddingLeft or padding
  else
    self.paddingTop = paddingTop or self.paddingTop
    self.paddingRight = paddingRight or self.paddingRight
    self.paddingBottom = paddingBottom or self.paddingBottom
    self.paddingLeft = paddingLeft or self.paddingLeft
  end
  self:refreshFormatting()
end

function Label:setFillColors(red, green, blue, alpha)
  self.fillColors = {red, green, blue, alpha}
  self:refreshFormatting()
end

function Label:setStrokeColors(red, green, blue, alpha)
  self.strokeColors = {red, green, blue, alpha}
  self:refreshFormatting()
end

-- Draws a line of the color around the text's letters from now on, its red, green, blue and alpha from 0 to 1, so the text reads
-- over a busy picture
---@param color number[]
function Label:setOutlineColor(color)
  self.outlineColor = color
end

-- Draws the text's letters, not their outline, with the shader from now on, which colors them in place of the text color
---@param shader love.Shader
function Label:setTextShader(shader)
  self.textShader = shader
end

-- Writes the text in the theme's color of the name from now on
---@param textColorName ThemeTextColorName one of Theme.TEXT_COLOR_NAMES
function Label:setTextColorName(textColorName)
  self.textColor = Theme.getTextColor(textColorName)
end

-- Lays the text out at the label's current width and measures it, marking the layout dirty if its measure changed
function Label:refreshFormatting()
  if self.translate then
    self.shownText = loc(self.text, unpack(self.replacementTable))
  else
    self.shownText = self.text
  end
  self:formatAt(self:getCurrentWidth())
  self:measureText()
end

---@return number? # the width text that wraps or fits is laid out at now, with the padding: the last layout's, or its
--- width cap before its first layout; nil for text that doesn't depend on the width
function Label:getCurrentWidth()
  if not (self.wraps or self.shrinksToFit) then
    return nil
  end
  if self.sizedWidth then
    return self:getInnerWidth(self.sizedWidth)
  end
  return self:getWidthCap()
end

---@return number? # the widest the label's width sizing lets it be with its padding, nil without a cap
function Label:getWidthCap()
  local sizing = self.layoutRules.sizing
  local horizontal = sizing and sizing.horizontal
  return horizontal and horizontal.max
end

-- The width the layout leaves the text and its padding inside the label's layout padding, which a label rarely has
---@param width number the label's width
---@return number
function Label:getInnerWidth(width)
  local padding = self.layoutRules.padding
  if padding then
    return width - (padding.left or 0) - (padding.right or 0)
  end
  return width
end

-- Returns the shown text with a line break after each of the characters it breaks after where a line at the width ends, or as
-- it is for a label that breaks only at spaces
---@param width number the width of the text, without the padding
---@return string
function Label:breakShownText(width)
  if not self.breaksAfter then
    return self.shownText
  end
  return breakAfter(self.drawable:getFont(), self.shownText, self.breaksAfter, width)
end

-- Lays the text out at the width, its padding included: wrapped, fitted, or on one line without a width
---@param width number?
function Label:formatAt(width)
  local textWidth = width and math.max(0, width - self.paddingLeft - self.paddingRight)
  self.isCut = false
  if self.wraps and textWidth then
    local text = self:breakShownText(textWidth)
    self.drawable:setf(text, textWidth, self.textAlign)
    local _, lines = self.drawable:getFont():getWrap(text, textWidth)
    self.lineCount = #lines
    self.shownFontSize = self.fontSize
  elseif self.shrinksToFit then
    self.fittedText = self:getTextFor(textWidth or math.huge)
    self:setFittedText(self.fittedText, textWidth or math.huge)
    self.lineCount = countLines(self.fittedText)
  else
    self.drawable:set(self.shownText)
    self.lineCount = countLines(self.shownText)
    self.shownFontSize = self.fontSize
  end
  self.formattedWidth = width
end

-- Returns the height of the laid out text with the padding: a line of its font for each of its lines. LÖVE's text is as high
-- as its lines in pixels, which at a canvas scale above 1 can be a fraction of a point off its font's height.
---@return number
function Label:measureTextHeight()
  return self.lineCount * self.drawable:getFont():getHeight() + self.paddingTop + self.paddingBottom
end

-- Measures the text with the padding, marking the layout dirty if the measure changed. Text with a width cap is as wide
-- as it is laid out at the cap: wrapped text as its widest line there, and shrinking text as it is at the size it fits the
-- cap at. The narrowest it can be laid out at is its smallestWidth.
function Label:measureText()
  local paddingX = self.paddingLeft + self.paddingRight
  local cap = self:getWidthCap()
  local textCap = cap and math.max(0, cap - paddingX)
  local width, smallest
  if self.wraps then
    local font = self.drawable:getFont()
    if textCap then
      width = font:getWrap(self:breakShownText(textCap), textCap) + paddingX
    else
      width = font:getWidth(self.shownText) + paddingX
    end
    smallest = math.min(width, getWidestCharacterWidth(font, self.shownText) + paddingX)
  elseif self.shrinksToFit then
    local text = self:getTextFor(textCap or math.huge)
    width = self:fitFont(text, textCap or math.huge):getWidth(text) + paddingX
    smallest = math.min(width, Label.SHRINKING_TEXT_SMALLEST_WIDTH + paddingX)
  else
    width = self.drawable:getWidth() + paddingX
    smallest = width
  end
  local height = self:measureTextHeight()
  if width ~= self.contentWidth or smallest ~= self.smallestWidth or height ~= self.contentHeight then
    self.contentWidth, self.smallestWidth, self.contentHeight = width, smallest, height
    self:markLayoutDirty()
  end
end

---@return integer # the smallest size the text shrinks to: Label.SMALLEST_FONT_SIZE, or the label's size if that is smaller
function Label:getSmallestFontSize()
  return math.min(self.fontSize, Label.SMALLEST_FONT_SIZE)
end

-- Returns the longest of the shown text and the shorter ones that fits the limit in a size that can be read, the shortest if
-- none does
---@param limit number
---@return string
function Label:getTextFor(limit)
  local font = self:getFont(math.min(self.fontSize, Label.SMALLEST_FONT_SIZE_BEFORE_SHORTER_TEXT))
  local text = self.shownText
  for _, shorterText in ipairs(self.shorterTexts or {}) do
    if font:getWidth(text) <= limit then
      break
    end
    text = shorterText
  end
  return text
end

-- Returns the font of the largest size, from the label's down to the smallest, that the text fits the limit in, the smallest
-- if it fits in none
---@param text string
---@param limit number
---@return love.Font
---@return integer size the font's size
function Label:fitFont(text, limit)
  local size = self.fontSize
  local font = self:getFont(size)
  while font:getWidth(text) > limit and size > self:getSmallestFontSize() do
    size = size - 1
    font = self:getFont(size)
  end
  return font, size
end

-- Writes the whole text in the largest size that fits the limit, the smallest if none does, marking it cut then
---@param text string
---@param limit number
function Label:setFittedText(text, limit)
  local font
  font, self.shownFontSize = self:fitFont(text, limit)
  self.isCut = font:getWidth(text) > limit
  if self.drawable:getFont() ~= font then
    self.drawable = GraphicsUtil.newText(font, text)
  else
    self.drawable:set(text)
  end
end

-- Sets the layout rule, measuring the text again for a new width sizing, whose cap text that wraps or shrinks is measured at
---@param key string
---@param value any
function Label:setLayoutRule(key, value)
  UIElement.setLayoutRule(self, key, value)
  if key == "sizing" and self.shownText then
    self:measureText()
  end
end

---@return number # the width of the text with the padding, which the layout fits the label to
---@return number # the narrowest the text wraps or shrinks to with the padding, which a flow may shrink the label to
function Label:measureContentWidth()
  return self.contentWidth, self.smallestWidth
end

-- Lays text that wraps or shrinks out at the width
---@param width number
---@return number # the height of the text with the padding at the width
function Label:measureContentHeight(width)
  if self.wraps or self.shrinksToFit then
    if width ~= self.formattedWidth then
      self:formatAt(width)
    end
    self.contentHeight = self:measureTextHeight()
  end
  return self.contentHeight
end

-- Lays text that wraps or fits out again at the label's new width
function Label:onResize()
  local width = self:getCurrentWidth()
  if width and width ~= self.formattedWidth then
    self:formatAt(width)
  end
end

-- Returns the theme's font of the label's font name in the size
---@param size integer? the size, the label's font size by default
---@return love.Font
function Label:getFont(size)
  return GAME.theme:getFont(self.fontName, size or self.fontSize)
end

-- Writes the text again in the current language and its font, which is another font file in a language with its own script
function Label:refreshLocalization()
  self.drawable = GraphicsUtil.newText(self:getFont(), self.shownText)
  self:refreshFormatting()
end

local ROOM_SHARE_LEFT_OF_TEXT_BY_ALIGNMENT = {left = 0, center = 0.5, right = 1}
local OUTLINE_WIDTH = 2
local OUTLINE_RING_OFFSETS = {}
for radius = 1, OUTLINE_WIDTH do
  for i = 0, 11 do
    local angle = i * math.pi / 6
    OUTLINE_RING_OFFSETS[#OUTLINE_RING_OFFSETS + 1] = {math.cos(angle) * radius, math.sin(angle) * radius}
  end
end

-- Returns the left of the text in the label: wrapped text is aligned line by line as it is laid out, and other text is placed
-- by its alignment in the room the label leaves beside it
---@return number
function Label:getTextX()
  if self.wraps then
    return self.paddingLeft
  end
  local room = self.layoutRect.width - self.paddingLeft - self.paddingRight - self.drawable:getWidth()
  return self.paddingLeft + math.max(0, room) * ROOM_SHARE_LEFT_OF_TEXT_BY_ALIGNMENT[self.textAlign]
end

function Label:drawSelf()
  local width, height = self.layoutRect.width, self.layoutRect.height
  local fill = self.fillColors
  if fill then
    GraphicsUtil.drawRectangle("fill", 0, 0, width, height, fill[1], fill[2], fill[3], fill[4])
  end
  local stroke = self.strokeColors
  if stroke then
    GraphicsUtil.drawRectangle("line", 0, 0, width, height, stroke[1], stroke[2], stroke[3], stroke[4])
  end

  local textX = math.round(self:getTextX())
  local textY = math.round(self.paddingTop)
  if self.isCut then
    GraphicsUtil.clipStack:pushRectangle(0, 0, width, height)
  end
  local outline = self.outlineColor
  if outline then
    GraphicsUtil.setColor(outline[1], outline[2], outline[3], outline[4] * self.opacity)
    for _, offset in ipairs(OUTLINE_RING_OFFSETS) do
      GraphicsUtil.draw(self.drawable, textX + offset[1], textY + offset[2])
    end
  end
  local textColor = self.textColor
  GraphicsUtil.setColor(textColor[1], textColor[2], textColor[3], self.opacity)
  local shaderBefore = love.graphics.getShader()
  if self.textShader then
    love.graphics.setShader(self.textShader)
  end
  GraphicsUtil.draw(self.drawable, textX, textY)
  love.graphics.setShader(shaderBefore)
  if self.isCut then
    GraphicsUtil.clipStack:pop()
  end
  GraphicsUtil.setColor(1, 1, 1, 1)
end

return Label
