local utf8 = require("common.lib.utf8Additions")
local util = require("common.lib.util")

local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local inputFieldManager = require(PATH .. ".inputFieldManager")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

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

-- Returns a fixed sizing at least the size, as large as a fixed sizing given; a growing or fitting sizing is kept
---@param sizing LayoutSizing?
---@param size number
---@return LayoutSizing
local function fixedAtLeast(sizing, size)
  if sizing == nil then
    return Layout.fixed(size)
  elseif sizing.type == "fixed" then
    return Layout.fixed(math.max(size, sizing.min))
  end
  return sizing
end

---@class InputField : UiElement
---@field onConfirm function? called when return is pressed while the field is edited
---@field onCancel function? called when escape is pressed while the field is edited
local InputField = class(
  function(self, options)
    local currentFont = love.graphics.getFont()
    self.placeholderText = GraphicsUtil.newText(currentFont, options.placeholder) or GraphicsUtil.newText(currentFont, "Input Field")
    self.value = options.value or ""
    self.charLimit = options.charLimit or NAME_LENGTH_LIMIT
    self.filter = options.filter or InputFieldFilter.ALPHANUMERIC
    self.onConfirm = options.onConfirm
    self.onCancel = options.onCancel

    self.backgroundColor = options.backgroundColor or {.3, .3, .3, .7}
    self.outlineColor = options.outlineColor or {.5, .5, .5, .7}

    self.text = GraphicsUtil.newText(currentFont, self.value)
    -- stretch to fit text, at least as large as a fixed size the caller gave
    local textWidth, textHeight = self.text:getDimensions()
    local sizing = self.layoutRules.sizing or {}
    self:setLayoutRule("sizing", {horizontal = fixedAtLeast(sizing.horizontal, textWidth + 6),
                                  vertical = fixedAtLeast(sizing.vertical, textHeight + 6)})

    self.isEditing = false
    self.offset = 0
    self.textCursorPos = nil

    inputFieldManager.inputFields[self.id] = self.isVisible and self or nil
    self.TYPE = "InputField"
  end,
  UIElement
)

---A click, a tap or a select starts editing the field
---@param inputSource InputSource
function InputField:activate(inputSource)
  self:startEditing()
end

local textOffset = 4
local currentFont = love.graphics.getFont()
local textCursor = GraphicsUtil.newText(currentFont, "|")

function InputField:onVisibilityChanged()
  if self.isVisible then
    inputFieldManager.inputFields[self.id] = self
  else
    inputFieldManager.inputFields[self.id] = nil
  end
end

-- centered on the cursor glyph itself so an empty field without placeholder text doesn't push the cursor down
---@return number x from the field's left
---@return number y from the field's top
function InputField:getCursorPos()
  local y = (self.layoutRect.height - textCursor:getHeight()) / 2
  if self.offset == 0 then
    return textOffset, y
  end

  local byteoffset = utf8.offset(self.value, self.offset)
  local text = string.sub(self.value, 1, byteoffset)
  local font = love.graphics.getFont()
  return textOffset + GraphicsUtil.newText(font, text):getWidth(), y
end

---Stops typed text going into this field
function InputField:stopEditing()
  inputFieldManager.selectedInputField = nil
  love.keyboard.setTextInput(false)
  self.isEditing = false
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
  if self.onConfirm then
    self.onConfirm()
  end
end

-- Runs onCancel, for escape pressed while the field is edited
function InputField:cancel()
  if self.onCancel then
    self.onCancel()
  end
end

function InputField:onBackspace()
  if self.offset == 0 then
    return
  end

  -- get the byte offset to the last UTF-8 character in the string.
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
  self.text:set(self.value)
  self.offset = self.offset - 1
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
    self.text:set(self.value)
    self.offset = self.offset + utf8.len(t)
  end
end

local valueColor = {1, 1, 1, 1}
local placeholderColor = {.5, .5, .5, 1}
function InputField:drawSelf()
  GraphicsUtil.setColor(self.outlineColor)
  GraphicsUtil.drawRectangle("line", 0, 0, self.layoutRect.width, self.layoutRect.height)
  GraphicsUtil.setColor(self.backgroundColor)
  GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height)

  local text = self.value ~= "" and self.text or self.placeholderText
  local textColor = self.value ~= "" and valueColor or placeholderColor
  local textHeight = text:getHeight()

  GraphicsUtil.setColor(textColor)
  GraphicsUtil.draw(text, textOffset, (self.layoutRect.height - textHeight) / 2, 0, 1, 1)

  if self.isEditing then
    local cursorFlashPeriod = .5
    if (math.floor(love.timer.getTime() / cursorFlashPeriod)) % 2 == 0 then
      GraphicsUtil.setColor(1, 1, 1, 1)
      local cursorX, cursorY = self:getCursorPos()
      GraphicsUtil.draw(textCursor, cursorX, cursorY, 0, 1, 1)
    end
  end
  GraphicsUtil.setColor(1, 1, 1, 1)
end

InputField.Filter = InputFieldFilter

return InputField
