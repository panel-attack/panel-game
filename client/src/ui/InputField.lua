local utf8 = require("common.lib.utf8Additions")
local util = require("common.lib.util")
local tableUtils = require("common.lib.tableUtils")

local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local inputFieldManager = require(PATH .. ".inputFieldManager")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local Theme = require("client.src.mods.Theme")

-- Restricts which characters can be typed into an InputField
---@enum InputFieldFilter
local InputFieldFilter = {
  NONE = "none",
  NUMERIC = "numeric",
  -- unlike the name, this also allows underscores
  ALPHANUMERIC = "alphanumeric",
}

local FILTER_PATTERNS = {
  [InputFieldFilter.NUMERIC] = "%D",
  [InputFieldFilter.ALPHANUMERIC] = "[^_%w]",
}

local FONT_SIZE = 18
local PADDING = {left = 12, right = 12, top = 8, bottom = 8}
local SIZING = {horizontal = Layout.GROW, vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)}
local WRAPPING_LABEL_SIZING = {horizontal = Layout.GROW}
local CURSOR_WIDTH = 1
local CURSOR_ROOM_OUTSIDE_TEXT = 1
local CURSOR_BLINK_SECONDS = 0.5
local DRAW_STATES = {"default", "editing"}

---@class InputFieldOptions : UiElementOptions
---@field value string? the text the field starts with, none when nil
---@field charLimit integer? the most characters it takes, NAME_LENGTH_LIMIT when nil
---@field filter InputFieldFilter? which characters it takes, letters, digits and underscores when nil
---@field onConfirm function? called when return is pressed while the field is edited
---@field onCancel function? called when escape is pressed while the field is edited
---@field onValueChange fun(value: string)? called after typing changed the value
---@field wrapsText boolean? whether text too long for the field goes on on the next line, from the field's top, rather than shrinking

-- A box text is typed into while it is edited, its value in the theme's strong font and a blinking cursor where typing goes,
-- drawn from its theme's UI style file. Only the edited field takes typed text (see inputFieldManager).
---@class InputField : UiElement
---@field value string the text typed
---@field charLimit integer the most characters it takes
---@field filter InputFieldFilter which characters it takes
---@field onConfirm function? called when return is pressed while the field is edited
---@field onCancel function? called when escape is pressed while the field is edited
---@field onValueChange fun(value: string)? called after typing changed the value
---@field wrapsText boolean whether text too long for the field goes on on the next line, from the field's top, rather than shrinking
---@field valueLabel Label the value
---@field isEditing boolean whether typed text goes into the field
---@field offset integer the characters before the cursor
---@field typingAreas UiElement[] where a touch goes on typing, besides the field itself: its row and what its text could be
---@field cursorCenterX number? the cursor's middle right of the value's left, measured for cursorValue, cursorOffset, cursorFont and
--- cursorTextWidth
---@field cursorLine integer? the line of the value the cursor is on, measured with cursorCenterX, always 1 for text that doesn't wrap
---@field cursorValue string? the value cursorCenterX was measured in
---@field cursorOffset integer? the offset cursorCenterX was measured at
---@field cursorFont love.Font? the font cursorCenterX was measured in
---@field cursorTextWidth number? the width of the value's label cursorCenterX was measured at
---@overload fun(options: InputFieldOptions): InputField
local InputField = class(
---@param self InputField
---@param options InputFieldOptions
function(self, options)
  self.value = options.value or ""
  self.charLimit = options.charLimit or NAME_LENGTH_LIMIT
  self.filter = options.filter or InputFieldFilter.ALPHANUMERIC
  self.onConfirm = options.onConfirm
  self.onCancel = options.onCancel
  self.onValueChange = options.onValueChange
  if not self.layoutRules.sizing then
    self:setLayoutRule("sizing", SIZING)
  end
  self:setLayoutRule("padding", PADDING)
  self.wrapsText = options.wrapsText == true
  local labelLayoutRules
  if self.wrapsText then
    labelLayoutRules = {sizing = WRAPPING_LABEL_SIZING}
  else
    self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  end
  self.valueLabel = Label({text = self.value, translate = false, fontSize = FONT_SIZE, wraps = self.wrapsText,
                           shrinksToFit = not self.wrapsText, layoutRules = labelLayoutRules},
                          Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  self:addChild(self.valueLabel)

  self.isEditing = false
  self.offset = 0
  self.typingAreas = {}

  if self.isVisible then
    inputFieldManager.inputFields[self.id] = self
  end
end,
UIElement)

InputField.TYPE = "InputField"
InputField.CURSOR_WIDTH = CURSOR_WIDTH

InputField.uiStyle = "InputField"

---A click, a tap or a select starts editing the field
---@param inputSource InputSource
function InputField:activate(inputSource)
  self:startEditing()
end

function InputField:onVisibilityChanged()
  if self.isVisible then
    inputFieldManager.inputFields[self.id] = self
  else
    inputFieldManager.inputFields[self.id] = nil
  end
end

-- Returns how far right of the value's left the cursor's middle is: in the middle of the gap between the ink of the characters
-- either side of it, as kerning places them, or just clear of the ink of the first or last character
---@param font love.Font the font the value is written in
---@param value string
---@param offset integer the characters before the cursor
---@return number
local function measureCursorCenterX(font, value, offset)
  local length = utf8.len(value)
  if length == 0 then
    return CURSOR_WIDTH / 2
  end
  local widthBefore = font:getWidth(value:sub(1, utf8.offset(value, offset + 1) - 1))
  local before = offset > 0 and value:sub(utf8.offset(value, offset), utf8.offset(value, offset + 1) - 1)
  local after = offset < length and value:sub(utf8.offset(value, offset + 1), utf8.offset(value, offset + 2) - 1)
  local inkRightBefore, inkLeftAfter
  if before then
    local _, right = GraphicsUtil.getGlyphInk(font, before)
    inkRightBefore = widthBefore - font:getWidth(before) + right
  end
  if after then
    local left = GraphicsUtil.getGlyphInk(font, after)
    inkLeftAfter = widthBefore + left
    if before then
      inkLeftAfter = inkLeftAfter + font:getKerning(before, after)
    end
  end
  if not after then
    return inkRightBefore + CURSOR_ROOM_OUTSIDE_TEXT + CURSOR_WIDTH / 2
  elseif not before then
    return inkLeftAfter - CURSOR_ROOM_OUTSIDE_TEXT - CURSOR_WIDTH / 2
  end
  return (inkRightBefore + inkLeftAfter) / 2
end

-- Returns the line of wrapped text the cursor is on. Wrapping drops the spaces it breaks at, so each line is looked for from where
-- the one before it ended, and a cursor among those spaces stays on the line before them.
---@param font love.Font the font the value is written in
---@param value string
---@param offset integer the characters before the cursor
---@param width number the width the value wraps at
---@return integer lineIndex
---@return string line the line, with the dropped spaces before the cursor
---@return integer offsetInLine the characters of the line before the cursor
local function findCursorLine(font, value, offset, width)
  local cursorByte = utf8.offset(value, offset + 1) - 1
  local _, lines = font:getWrap(value, width)
  local lineIndex, lineStart, lineEnd = 1, 1, 0
  local searchFrom = 1
  for i, line in ipairs(lines) do
    local start = value:find(line, searchFrom, true) or searchFrom
    if i > 1 and start > cursorByte then
      break
    end
    lineIndex, lineStart, lineEnd = i, start, start + #line - 1
    searchFrom = start + #line
  end
  return lineIndex, value:sub(lineStart, math.max(lineEnd, cursorByte)), utf8.len(value:sub(lineStart, cursorByte))
end

-- Measures cursorLine and cursorCenterX again if the value, the cursor's place in it, its font or its width changed
---@param font love.Font the font the value is written in
function InputField:measureCursor(font)
  local textWidth = self.valueLabel.layoutRect.width
  if self.cursorValue == self.value and self.cursorOffset == self.offset and self.cursorFont == font
     and self.cursorTextWidth == textWidth then
    return
  end
  self.cursorValue, self.cursorOffset, self.cursorFont, self.cursorTextWidth = self.value, self.offset, font, textWidth
  if self.wrapsText then
    local line, offsetInLine
    self.cursorLine, line, offsetInLine = findCursorLine(font, self.value, self.offset, textWidth)
    self.cursorCenterX = math.min(measureCursorCenterX(font, line, offsetInLine), textWidth)
  else
    self.cursorLine = 1
    self.cursorCenterX = measureCursorCenterX(font, self.value, self.offset)
  end
end

-- Returns where the cursor's top left is: centered between the characters either side of it in the font the value is written
-- in, and on its line of a value that wraps, or else centered in the field's height by the font's height rather than the value's,
-- so an empty field doesn't move it
---@return number x from the field's left
---@return number y from the field's top
function InputField:getCursorPos()
  local label = self.valueLabel
  local font = label.drawable:getFont()
  self:measureCursor(font)
  local x = label.layoutRect.x + label:getTextX() + self.cursorCenterX - CURSOR_WIDTH / 2
  if self.wrapsText then
    return x, label.layoutRect.y + (self.cursorLine - 1) * font:getHeight()
  end
  return x, (self.layoutRect.height - font:getHeight()) / 2
end

---Stops typed text going into this field
function InputField:stopEditing()
  inputFieldManager.selectedInputField = nil
  love.keyboard.setTextInput(false)
  self.isEditing = false
end

-- Returns whether a touch on the element goes on typing: it is in the field or one of its typing areas
---@param element UiElement?
---@return boolean
function InputField:isTypedIntoTouching(element)
  while element do
    if element == self or tableUtils.contains(self.typingAreas, element) then
      return true
    end
    element = element.parent
  end
  return false
end

---Sends typed text into this field, with the text cursor at the end of its value
function InputField:startEditing()
  inputFieldManager.selectedInputField = self
  love.keyboard.setTextInput(true)
  self.isEditing = true
  self.offset = utf8.len(self.value)
end

-- Runs onConfirm, for return pressed while the field is edited
function InputField:confirm()
  local onConfirm = self.onConfirm
  if onConfirm then
    onConfirm()
  end
end

-- Runs onCancel, for escape pressed while the field is edited
function InputField:cancel()
  local onCancel = self.onCancel
  if onCancel then
    onCancel()
  end
end

function InputField:onBackspace()
  if self.offset == 0 then
    return
  end

  local strByteLength = utf8.offset(self.value, -1) or 0
  local byteoffset = utf8.offset(self.value, self.offset - 1) or 0
  local byteoffset2 = utf8.offset(self.value, self.offset) or 0

  if self.offset == 1 then
    self.value = string.sub(self.value, byteoffset2 + 1, strByteLength)
  elseif self.offset == utf8.len(self.value) then
    self.value = string.sub(self.value, 1, byteoffset)
  else
    self.value = string.sub(self.value, 1, byteoffset) .. string.sub(self.value, byteoffset2 + 1, strByteLength)
  end
  self.valueLabel:setText(self.value)
  self.offset = self.offset - 1
  self:tellValueChanged()
end

function InputField:onMoveCursor(dir)
  self.offset = util.bound(0, self.offset + dir, utf8.len(self.value))
end

function InputField:textInput(t)
  local filterPattern = FILTER_PATTERNS[self.filter]
  if filterPattern and string.find(t, filterPattern) then
    return
  end
  if utf8.len(self.value) + utf8.len(t) <= self.charLimit then
    local strByteLength = utf8.offset(self.value, -1) or 0
    local byteoffset = utf8.offset(self.value, self.offset) or 0
    if self.offset == 0 then
      self.value = t .. string.sub(self.value, 1, strByteLength)
    elseif self.offset == utf8.len(self.value) then
      self.value = string.sub(self.value, 1, strByteLength) .. t
    else
      self.value = string.sub(self.value, 1, byteoffset) .. t .. string.sub(self.value, byteoffset + 1, strByteLength)
    end
    self.valueLabel:setText(self.value)
    self.offset = self.offset + utf8.len(t)
    self:tellValueChanged()
  end
end

-- Sets the value, as typing it would, with the cursor at its end
---@param value string
function InputField:setValue(value)
  self.value = value
  self.valueLabel:setText(value)
  self.offset = utf8.len(value)
  self:tellValueChanged()
end

function InputField:tellValueChanged()
  local onValueChange = self.onValueChange
  if onValueChange then
    onValueChange(self.value)
  end
end

---@return string[]
function InputField:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the editing state while typed text goes into the field
---@return string
function InputField:getCurrentDrawState()
  return self.isEditing and "editing" or "default"
end

-- Draws the field's UI style and, while it is edited, the cursor in the value's color on the blink phase it shows in
function InputField:drawSelf()
  self:drawUIStyle()
  if self.isEditing and math.floor(love.timer.getTime() / CURSOR_BLINK_SECONDS) % 2 == 0 then
    local x, y = self:getCursorPos()
    local color = self.valueLabel.textColor
    GraphicsUtil.drawRectangle("fill", x, y, CURSOR_WIDTH, self.valueLabel.drawable:getFont():getHeight(), color[1], color[2],
                               color[3], 1)
  end
end

InputField.Filter = InputFieldFilter

return InputField
