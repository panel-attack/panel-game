local FieldMenuItem = require("client.src.ui.FieldMenuItem")
local InputField = require("client.src.ui.InputField")
local UIKeyPress = require("client.src.input.UIKeyPress")
local Layout = require("client.src.ui.Layout")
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

logger.info("running FieldMenuItemTests")
aFieldRowHasItsTitleLeftAndItsFieldRight()
anEmptyFieldInARowIsALineHigh()
selectingAFieldRowStartsTypingIntoItsField()
aTapOnAFieldRowsTitleStartsTypingIntoItsField()
aFieldRowShowsTheLengthOfItsValue()
aNewRowTakesTheFieldFromTheOldOne()
