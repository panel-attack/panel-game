local FieldMenuItem = require("client.src.ui.FieldMenuItem")
local FieldSuggestionList = require("client.src.ui.FieldSuggestionList")
local InputField = require("client.src.ui.InputField")
local UIKeyPress = require("client.src.input.UIKeyPress")
local Layout = require("client.src.ui.Layout")
local UiElement = require("client.src.ui.UIElement")
local touchHandler = require("client.src.ui.touchHandler")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

-- Returns a laid out row named Name over a field holding ab
---@param showsLength boolean?
---@return FieldMenuItem
local function layOutNameRow(showsLength)
  local row = FieldMenuItem({title = "Name", translate = false, field = InputField({value = "ab", charLimit = 16}),
                             showsLength = showsLength})
  row:layOut()
  return row
end

-- The title is at the row's left and the field takes the room right of it, at least 180 wide, up to the row's right padding
local function aFieldRowHasItsTitleLeftAndItsFieldRight()
  local row = layOutNameRow()
  local fieldX = row.field:getPositionRelativeToElement(row)
  assertEqual(row.title:getPositionRelativeToElement(row), 20, "The title's distance from the row's left")
  assertEqual(fieldX + row.field.layoutRect.width, row.layoutRect.width - 20, "The field's right edge in the row")
  assert(row.field.layoutRect.width >= 180, "the field is at least 180 wide, got " .. row.field.layoutRect.width)
  assert(row:getControl() == row.field, "the row's presses go to the field")
  logger.trace("passed test aFieldRowHasItsTitleLeftAndItsFieldRight")
end

-- An empty field keeps the height of a line of text rather than closing up
local function anEmptyFieldInARowIsALineHigh()
  local row = FieldMenuItem({title = "Name", translate = false, field = InputField({})})
  row:layOut()
  assertEqual(row.field.layoutRect.height, 40, "The empty field's height")
  logger.trace("passed test anEmptyFieldInARowIsALineHigh")
end

-- A field that wraps has all the room beside the title before anything is written in it, so typing never widens it
local function aWrappingFieldIsAsWideEmptyAsFull()
  local widths = {}
  for i, value in ipairs({"", string.rep("word ", 60)}) do
    local row = FieldMenuItem({title = "Name", translate = false, field = InputField({value = value, charLimit = 1000, wrapsText = true})})
    local parent = UiElement({layoutRules = {sizing = Layout.fixedSize(760, 400)}})
    row:setLayoutRule("sizing", {horizontal = Layout.GROW})
    parent:addChild(row)
    parent:layOut()
    widths[i] = row.field.layoutRect.width
  end
  assertEqual(widths[1], widths[2], "The empty field's width beside the full one's")
  logger.trace("passed test aWrappingFieldIsAsWideEmptyAsFull")
end

local function selectingAFieldRowStartsTypingIntoItsField()
  local row = layOutNameRow()
  local source = TestInput.playerSource()
  row:onFocus(source)
  TestInput.dispatch(row, source, UIKeyPress.SELECT)
  assert(row.field.isEditing, "select starts typing into the field")
  row.field:stopEditing()
  logger.trace("passed test selectingAFieldRowStartsTypingIntoItsField")
end

-- A tap on the row's title, outside its field, starts typing into the field, as a select on the row does
local function aTapOnAFieldRowsTitleStartsTypingIntoItsField()
  local row = layOutNameRow()
  row:setLayoutRule("floating", Layout.floatAt("leftTop", 0, 0))
  GAME.uiRoot:addChild(row)
  local ok, err = pcall(function()
    GAME.uiRoot:layOut()
    local x, y = row.title:getScreenPos()
    touchHandler:touch(x + 2, y + 2)
    touchHandler:release(x + 2, y + 2)
    assert(row.field.isEditing, "the tap on the title should start typing into the field")
  end)
  touchHandler:release(-1, -1)
  row.field:stopEditing()
  row:detach()
  if not ok then
    error(err, 0)
  end
  logger.trace("passed test aTapOnAFieldRowsTitleStartsTypingIntoItsField")
end

-- The line under the title shows how much of its limit the field's value takes, following what is typed
local function aFieldRowShowsTheLengthOfItsValue()
  local row = layOutNameRow(true)
  assertEqual(row.subtitle.text, "(2/16)", "The length shown")
  row.field:startEditing()
  row.field:textInput("c")
  row:update(0)
  assertEqual(row.subtitle.text, "(3/16)", "The length shown after typing")
  row.field:stopEditing()
  logger.trace("passed test aFieldRowShowsTheLengthOfItsValue")
end

-- A touch anywhere but on the field's row or its suggestions ends the typing, keeping the text, which closes a phone's keyboard
local function aTouchOffAFieldsRowEndsItsTyping()
  local list = FieldSuggestionList({buttons = {}})
  local picked = false
  list:setSuggestions({{text = "Rattles", pick = function()
    picked = true
  end}})
  local row = FieldMenuItem({title = "Name", translate = false, field = InputField({value = "ab"}), suggestionList = list})
  row:setLayoutRule("floating", Layout.floatAt("leftTop", 0, 100))
  GAME.uiRoot:addChild(row)
  row.field:startEditing()
  GAME.uiRoot:layOut()
  row:update(0)
  GAME.uiRoot:layOut()

  local titleX, titleY = row.title:getScreenPos()
  touchHandler:touch(titleX + 2, titleY + 2)
  local isEditingAfterTouchOnRow = row.field.isEditing
  touchHandler:release(-1, -1)
  local choiceX, choiceY = list.buttons[1]:getScreenPos()
  touchHandler:touch(choiceX + 2, choiceY + 2)
  local isEditingAfterTouchOnSuggestion = row.field.isEditing
  touchHandler:release(choiceX + 2, choiceY + 2)
  touchHandler:touch(2, 2)
  local isEditingAfterTouchElsewhere = row.field.isEditing
  touchHandler:release(-1, -1)
  row.field:stopEditing()
  list:hide()
  row:detach()

  assert(isEditingAfterTouchOnRow, "a touch on the row goes on typing")
  assert(isEditingAfterTouchOnSuggestion and picked, "a touch on a suggestion goes on typing, and a tap picks it")
  assert(not isEditingAfterTouchElsewhere, "a touch elsewhere ends the typing")
  assertEqual(row.field.value, "ab", "The text after the typing ended")
  logger.trace("passed test aTouchOffAFieldsRowEndsItsTyping")
end

-- The field outlives its row, so a menu showing its rows again moves it into the new row
local function aNewRowTakesTheFieldFromTheOldOne()
  local field = InputField({value = "ab"})
  local oldRow = FieldMenuItem({title = "Name", translate = false, field = field})
  local newRow = FieldMenuItem({title = "Name", translate = false, field = field})
  assert(field.parent == newRow, "the field is in the new row")
  for _, child in ipairs(oldRow.children) do
    assert(child ~= field, "the old row no longer holds the field")
  end
  logger.trace("passed test aNewRowTakesTheFieldFromTheOldOne")
end

-- A row scrolled out of view takes its suggestions off the screen with it, and scrolled back shows them again
local function aFieldRowScrolledOutOfViewHidesItsSuggestions()
  local list = FieldSuggestionList({buttons = {}})
  list:setSuggestions({{text = "Rattles", pick = function() end}})
  local row = FieldMenuItem({title = "Name", translate = false, field = InputField({value = "ab"}), suggestionList = list})
  local menu = UiElement({layoutRules = {sizing = Layout.fixedSize(800, 100), clip = {vertical = true},
                                         layoutDirection = "topToBottom", floating = Layout.floatAt("leftTop", 0, 100)}})
  menu:addChild(row)
  menu:addChild(UiElement({layoutRules = {sizing = Layout.fixedSize(50, 3000)}}))
  GAME.uiRoot:addChild(menu)
  row.field:startEditing()
  local shown = {}
  for i, scroll in ipairs({0, -2000, 0}) do
    GAME.uiRoot:layOut()
    menu:setScroll(0, scroll)
    GAME.uiRoot:layOut()
    row:update(0)
    GAME.uiRoot:layOut()
    shown[i] = list.parent ~= nil
  end
  row.field:stopEditing()
  list:hide()
  menu:detach()

  assert(shown[1], "the suggestions are listed under the row")
  assert(not shown[2], "the suggestions are gone while the row is scrolled out of view")
  assert(shown[3], "the suggestions are back with the row")
  logger.trace("passed test aFieldRowScrolledOutOfViewHidesItsSuggestions")
end

logger.info("running FieldMenuItemTests")
aFieldRowHasItsTitleLeftAndItsFieldRight()
anEmptyFieldInARowIsALineHigh()
aWrappingFieldIsAsWideEmptyAsFull()
selectingAFieldRowStartsTypingIntoItsField()
aTapOnAFieldRowsTitleStartsTypingIntoItsField()
aFieldRowShowsTheLengthOfItsValue()
aNewRowTakesTheFieldFromTheOldOne()
aTouchOffAFieldsRowEndsItsTyping()
aFieldRowScrolledOutOfViewHidesItsSuggestions()
