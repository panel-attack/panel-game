local InputField = require("client.src.ui.InputField")
local UiElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local inputFieldManager = require("client.src.ui.inputFieldManager")
local input = require("client.src.inputManager")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

local function typeEach(field, characters)
  for _, character in ipairs(characters) do
    field:textInput(character)
  end
end

local function testDefaultFilterIsAlphanumeric()
  local field = InputField({charLimit = 20})
  assert(field.filter == InputField.Filter.ALPHANUMERIC, "Default filter should be alphanumeric")
  typeEach(field, {"a", "1", "_", " ", "-", "!"})
  assert(field.value == "a1_", "Alphanumeric filter should keep letters, digits and underscores but got " .. field.value)
  logger.trace("passed test testDefaultFilterIsAlphanumeric")
end

local function testNumericFilter()
  local field = InputField({charLimit = 20, filter = InputField.Filter.NUMERIC})
  typeEach(field, {"1", "a", "2", "_", " ", "3"})
  assert(field.value == "123", "Numeric filter should keep only digits but got " .. field.value)
  logger.trace("passed test testNumericFilter")
end

local function testNoFilter()
  local field = InputField({charLimit = 20, filter = InputField.Filter.NONE})
  typeEach(field, {"a", "1", "_", " ", "-", "!"})
  assert(field.value == "a1_ -!", "No filter should keep every character but got " .. field.value)
  logger.trace("passed test testNoFilter")
end

-- The value is a label in the theme's strong font, which shrinks rather than running past the field
local function testTheValueIsWrittenInTheStrongFontAndShrinksToFit()
  local field = InputField({value = "12"})
  assertEqual(field.valueLabel.text, "12", "The value shown")
  assertEqual(field.valueLabel.fontName, Theme.FONT_NAMES.STRONG, "The value's font")
  assertEqual(field.valueLabel.fontSize, 18, "The value's size")
  assert(field.valueLabel.shrinksToFit, "the value shrinks to fit the field")
  field:startEditing()
  field:textInput("3")
  assertEqual(field.valueLabel.text, "123", "The value shown after typing")
  field:onBackspace()
  assertEqual(field.valueLabel.text, "12", "The value shown after a backspace")
  field:stopEditing()
  logger.trace("passed test testTheValueIsWrittenInTheStrongFontAndShrinksToFit")
end

-- The cursor of an empty field stands at the value's left, and the cursor is centered in the field's height by the font's height
local function testTheCursorOfAnEmptyFieldStandsAtTheValuesLeft()
  local field = InputField({value = "", layoutRules = {sizing = Layout.fixedSize(200, 44)}})
  field:layOut()
  field:startEditing()
  local font = field.valueLabel.drawable:getFont()
  local x, y = field:getCursorPos()
  assertEqual(x, 12, "The cursor's x in an empty field, after the field's padding")
  assertEqual(y, (44 - font:getHeight()) / 2, "The cursor's y, the font's line centered in the field")
  field:stopEditing()
  logger.trace("passed test testTheCursorOfAnEmptyFieldStandsAtTheValuesLeft")
end

local INK_CANVAS_MARGIN = 10

-- Returns the pixel columns that text's ink covers when drawn on a canvas INK_CANVAS_MARGIN in from its left, and where that
-- ink starts and ends in the font's units right of where the text starts
---@param font love.Font
---@param text string
---@return table<integer, true> columns
---@return number? left where the ink starts, nil without ink
---@return number? right where the ink ends
local function measureDrawnInk(font, text)
  local dpiScale = font:getDPIScale()
  local canvas = love.graphics.newCanvas(math.ceil(font:getWidth(text)) + 2 * INK_CANVAS_MARGIN, math.ceil(font:getHeight()),
                                         {dpiscale = dpiScale})
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.setFont(font)
  love.graphics.print(text, INK_CANVAS_MARGIN, 0)
  love.graphics.pop()
  local image = canvas:newImageData()
  local columns = {}
  local first, last
  for column = 0, image:getWidth() - 1 do
    for row = 0, image:getHeight() - 1 do
      local _, _, _, alpha = image:getPixel(column, row)
      if alpha > 0.2 then
        columns[column] = true
        first = first or column
        last = column
        break
      end
    end
  end
  canvas:release()
  local function toUnits(column)
    return column / dpiScale - INK_CANVAS_MARGIN
  end
  return columns, first and toUnits(first), last and toUnits(last + 1)
end

-- At every place in a value, in the fonts of the languages with fonts of their own other than Japanese, the cursor is
-- centered in the gap between the ink of the characters either side of it as they are drawn, and clear of the ink before
-- the first character and after the last
local function testTheCursorIsCenteredBetweenTheCharactersAroundIt()
  if not love.graphics.isActive() then
    return
  end
  local language = Localization:get_language()
  local dpiScale = GraphicsUtil.fontDpiScale
  local ok, err = pcall(function()
    for _, languageCode in ipairs({"EN", "TH"}) do
      GAME:setLanguage(languageCode)
      GraphicsUtil.fontDpiScale = 2
      for _, value in ipairs({"Panel_Attack9", "AVAWAY_LTyf", "il1_jt0"}) do
        local field = InputField({value = value, layoutRules = {sizing = Layout.fixedSize(400, 44)}})
        field:layOut()
        local font = field.valueLabel.drawable:getFont()
        local textX = field.valueLabel.layoutRect.x + field.valueLabel:getTextX()
        for offset = 0, #value do
          field.offset = offset
          local cursorLeft = field:getCursorPos() - textX
          local cursorRight = cursorLeft + InputField.CURSOR_WIDTH
          local place = languageCode .. " " .. value:sub(1, offset) .. "|" .. value:sub(offset + 1)
          local columnsBefore, _, inkRightBefore = measureDrawnInk(font, value:sub(1, offset))
          if offset < #value then
            local columnsThrough = measureDrawnInk(font, value:sub(1, offset + 1))
            local inkLeftAfter
            for column = 0, math.huge do
              if columnsThrough[column] and not columnsBefore[column] then
                inkLeftAfter = column / font:getDPIScale() - INK_CANVAS_MARGIN
                break
              end
            end
            if inkRightBefore then
              local offCenter = (cursorLeft + cursorRight) / 2 - (inkRightBefore + inkLeftAfter) / 2
              assert(math.abs(offCenter) <= 1, place .. ": the cursor is " .. offCenter .. " off the gap's middle")
            else
              local room = inkLeftAfter - cursorRight
              assert(room > 0 and room <= 2.5, place .. ": " .. room .. " between the cursor and the first character")
            end
          else
            local room = cursorLeft - inkRightBefore
            assert(room > 0 and room <= 2.5, place .. ": " .. room .. " between the last character and the cursor")
          end
        end
      end
    end
  end)
  GAME:setLanguage(language)
  GraphicsUtil.fontDpiScale = dpiScale
  assert(ok, err)
  logger.trace("passed test testTheCursorIsCenteredBetweenTheCharactersAroundIt")
end

-- The field is drawn in its editing state while typed text goes into it, with the cursor where getCursorPos says on the blink
-- phase it shows in
local function testAnEditedFieldIsDrawnEditingWithItsCursor()
  local field = InputField({value = "12", layoutRules = {sizing = Layout.fixedSize(200, 44)}})
  field:layOut()
  assertEqual(field:getCurrentDrawState(), "default", "The state of a field not typed into")
  field:startEditing()
  assertEqual(field:getCurrentDrawState(), "editing", "The state of a field typed into")
  field:update(0)
  local expectedX, expectedY = field:getCursorPos()

  local drawRectangle, getTime = GraphicsUtil.drawRectangle, love.timer.getTime
  local rectangles = {}
  ---@diagnostic disable-next-line: duplicate-set-field
  GraphicsUtil.drawRectangle = function(mode, x, y, width, height)
    rectangles[#rectangles + 1] = {mode = mode, x = x, y = y}
  end
  ---@diagnostic disable-next-line: duplicate-set-field
  love.timer.getTime = function()
    return 0
  end
  local ok, err = pcall(field.drawSelf, field)
  GraphicsUtil.drawRectangle, love.timer.getTime = drawRectangle, getTime
  field:stopEditing()
  assert(ok, err)
  local cursor = rectangles[#rectangles]
  assert(cursor and cursor.mode == "fill" and cursor.x == expectedX and cursor.y == expectedY,
         "the cursor is drawn last at " .. expectedX .. ", " .. expectedY)
  logger.trace("passed test testAnEditedFieldIsDrawnEditingWithItsCursor")
end

-- Edits a field whose confirm and cancel are counted, holds the key for one update of the fields and stops editing
---@param key string
---@return integer confirmed
---@return integer cancelled
local function pressWhileEditing(key)
  local confirmed, cancelled = 0, 0
  local field = InputField({
    onConfirm = function()
      confirmed = confirmed + 1
    end,
    onCancel = function()
      cancelled = cancelled + 1
    end,
  })
  local keysDown = input.allKeys.isDown
  input.allKeys.isDown = {[key] = true}
  field:startEditing()
  local ok, err = pcall(inputFieldManager.update)
  field:stopEditing()
  input.allKeys.isDown = keysDown
  assert(ok, err)
  return confirmed, cancelled
end

local function testReturnConfirmsTheEditedField()
  local confirmed, cancelled = pressWhileEditing("return")
  assert(confirmed == 1 and cancelled == 0, "return confirmed " .. confirmed .. " times and cancelled " .. cancelled .. " times")
  logger.trace("passed test testReturnConfirmsTheEditedField")
end

local function testEscapeCancelsTheEditedField()
  local confirmed, cancelled = pressWhileEditing("escape")
  assert(confirmed == 0 and cancelled == 1, "escape confirmed " .. confirmed .. " times and cancelled " .. cancelled .. " times")
  logger.trace("passed test testEscapeCancelsTheEditedField")
end

-- Returns a field that wraps, wide enough for "aaaa b" but not for "aaaa bbbb", typed into with the value, and the height of a line
---@param value string
---@return InputField
---@return number lineHeight
local function createWrappingFieldWith(value)
  local font = InputField({}).valueLabel.drawable:getFont()
  local field = InputField({charLimit = 100, filter = InputField.Filter.NONE, wrapsText = true,
                            layoutRules = {sizing = Layout.fixedSize(font:getWidth("aaaa bb") + 24, 200)}})
  field:layOut()
  field:startEditing()
  field:textInput(value)
  field:layOut()
  return field, font:getHeight()
end

-- Returns where the cursor is in a field that wraps with the cursor at the end of the value
---@param value string
---@return number x
---@return number y
local function getCursorPosAtEndOf(value)
  local field = createWrappingFieldWith(value)
  local x, y = field:getCursorPos()
  field:stopEditing()
  return x, y
end

-- A word too long for the line moves to the next one, and the cursor at its end goes with it
local function testWrappedCursorFollowsTheWordToTheNextLine()
  local field, lineHeight = createWrappingFieldWith("aaaa bbbb")
  local x, y = field:getCursorPos()
  field:stopEditing()
  local xAlone, firstLineY = getCursorPosAtEndOf("bbbb")

  assertEqual(field.valueLabel.fontSize, field.valueLabel.shownFontSize, "The size of text that wraps, which doesn't shrink")
  assertEqual(firstLineY, 8, "The cursor's y on the first line, after the field's padding")
  assertEqual(y, firstLineY + lineHeight, "The cursor's y after the wrapped word, a line down")
  assertEqual(x, xAlone, "The cursor's x after the wrapped word, as after the word alone")
  logger.trace("passed test testWrappedCursorFollowsTheWordToTheNextLine")
end

-- Moving the cursor into the wrapped word keeps it on the word's line, and to the start of the value goes back to the first
local function testWrappedCursorMovesBetweenTheLines()
  local field, lineHeight = createWrappingFieldWith("éééé bbbb")
  field:onMoveCursor(-2)
  local _, y = field:getCursorPos()
  assertEqual(y, 8 + lineHeight, "The cursor's y inside the wrapped word")
  field:onMoveCursor(-5)
  local _, yInFirstWord = field:getCursorPos()
  assertEqual(yInFirstWord, 8, "The cursor's y inside the first word")
  field:stopEditing()
  logger.trace("passed test testWrappedCursorMovesBetweenTheLines")
end

-- The wrapped value makes a field sized to it higher
local function testAWrappingFieldGrowsWithItsLines()
  local field = InputField({charLimit = 100, filter = InputField.Filter.NONE, wrapsText = true,
                            layoutRules = {sizing = {horizontal = Layout.fixed(100), vertical = Layout.fit(44)}}})
  field:layOut()
  assertEqual(field.layoutRect.height, 44, "The height of an empty field")
  field:setValue(("word "):rep(12))
  field:layOut()
  local label = field.valueLabel
  assert(label.lineCount > 2, "the value wraps onto " .. label.lineCount .. " lines")
  assertEqual(field.layoutRect.height, label.lineCount * label.drawable:getFont():getHeight() + 16, "The field's height, its lines and padding")
  logger.trace("passed test testAWrappingFieldGrowsWithItsLines")
end

-- Two elements with the same contents are still two elements; comparing contents also never ends for elements that hold each other
local function testOnlyATouchOnATypingAreaItselfGoesOnTyping()
  local field = InputField({})
  local area, lookalike = UiElement({}), UiElement({})
  lookalike.id = area.id
  field.typingAreas = {area}
  assert(field:isTypedIntoTouching(area), "a touch on the typing area goes on typing")
  assert(not field:isTypedIntoTouching(lookalike), "a touch on another element like it ends the typing")
  logger.trace("passed test testOnlyATouchOnATypingAreaItselfGoesOnTyping")
end

testDefaultFilterIsAlphanumeric()
testNumericFilter()
testNoFilter()
testTheValueIsWrittenInTheStrongFontAndShrinksToFit()
testTheCursorOfAnEmptyFieldStandsAtTheValuesLeft()
testTheCursorIsCenteredBetweenTheCharactersAroundIt()
testAnEditedFieldIsDrawnEditingWithItsCursor()
testReturnConfirmsTheEditedField()
testEscapeCancelsTheEditedField()
testWrappedCursorFollowsTheWordToTheNextLine()
testWrappedCursorMovesBetweenTheLines()
testAWrappingFieldGrowsWithItsLines()
testOnlyATouchOnATypingAreaItselfGoesOnTyping()
