local PopupPicker = require("client.src.ui.PopupPicker")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")
local touchHandler = require("client.src.ui.touchHandler")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual

local SCREEN_WIDTH = 390
local SCREEN_HEIGHT = 844

-- Returns a picker of Off, Hidden and Shown with Hidden picked, recording the values its onChange reports
---@return PopupPicker picker
---@return any[] changes
local function offHiddenShownPicker()
  local changes = {}
  local picker = PopupPicker({
    choices = {{text = "Off", translate = false}, {text = "Hidden", translate = false}, {text = "Shown", translate = false}},
    values = {"off", "hidden", "shown"},
    selectedIndex = 2,
    onChange = function(_, value)
      changes[#changes + 1] = value
    end,
  })
  return picker, changes
end

-- Returns a phone sized screen, the root of its focus chains, with the picker on it at the point, focused for the source
---@param picker PopupPicker
---@param x number
---@param y number
---@param inputSource InputSource
---@return UiElement
local function screenWithPickerAt(picker, x, y, inputSource)
  local screen = UIElement({layoutRules = {sizing = Layout.fixedSize(SCREEN_WIDTH, SCREEN_HEIGHT)}})
  screen.isFocusRoot = true
  picker:setLayoutRule("floating", Layout.floatAt("leftTop", x, y))
  screen:addChild(picker)
  screen:focusChild(picker, inputSource)
  screen:layOut()
  return screen
end

-- Closed, the picker writes its picked choice's name in the normal color beside its indicator, with no list on screen
local function closedItShowsThePickedChoiceAndAnIndicator()
  local picker = offHiddenShownPicker()
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, 20, 20, source)

  assertEqual(picker.label.text, "Hidden", "The closed picker's text")
  assertEqual(picker.label.textColor, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), "The closed picker's text color")
  local labelX = picker.label:getScreenPos()
  local indicatorX = picker.indicator:getScreenPos()
  assert(indicatorX > labelX + picker.label.layoutRect.width, "the indicator should be right of the text")
  assert(not picker.isOpen, "the picker should start closed")
  assertEqual(#screen.children, 1, "The elements on the screen while the picker is closed")
end

-- A select opens the list on the screen with the picked choice highlighted, taking the source's presses
local function aSelectOpensTheListWithThePickedChoiceHighlighted()
  local picker = offHiddenShownPicker()
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, 20, 20, source)

  TestInput.dispatch(screen, source, UIKeyPress.SELECT)
  screen:layOut()

  assert(picker.isOpen, "a select should open the picker")
  assertEqual(picker.popup.parent, screen, "The element the list is drawn over")
  assertEqual(screen.children[#screen.children], picker.popup, "The list should be drawn after everything else on the screen")
  assertEqual(picker.popup.list.highlightedIndex, 2, "The highlighted choice on opening")
  assert(picker.choices[2].isPicked and not picker.choices[1].isPicked, "the picked choice should be drawn highlighted")
  assert(picker.popup:hasFocus(source), "the open list should have the source's focus")
end

-- While open, down and up move the highlight within the choices, and a select picks the highlighted one, closing the list
-- before onChange reports it
local function upAndDownMoveTheHighlightAndASelectPicksIt()
  local picker, changes = offHiddenShownPicker()
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, 20, 20, source)
  local wasOpenOnChange
  local onChange = picker.onChange
  picker.onChange = function(p, value)
    wasOpenOnChange = p.isOpen
    onChange(p, value)
  end
  TestInput.dispatch(screen, source, UIKeyPress.SELECT)

  TestInput.dispatch(screen, source, UIKeyPress.DOWN)
  assertEqual(picker.popup.list.highlightedIndex, 3, "The highlight after down")
  TestInput.dispatch(screen, source, UIKeyPress.DOWN)
  assertEqual(picker.popup.list.highlightedIndex, 3, "The highlight after down from the last choice")
  TestInput.dispatch(screen, source, UIKeyPress.UP)
  TestInput.dispatch(screen, source, UIKeyPress.UP)
  assertEqual(picker.popup.list.highlightedIndex, 1, "The highlight after up twice")
  assertEqual(#changes, 0, "The changes reported while the highlight moves")

  TestInput.dispatch(screen, source, UIKeyPress.SELECT)

  assert(not picker.isOpen, "a select should close the list")
  assertEqual(#changes, 1, "The changes a select reported")
  assertEqual(changes[1], "off", "The value a select reported")
  assertEqual(wasOpenOnChange, false, "Whether the list was still open when onChange ran")
  assertEqual(picker.value, "off", "The picker's value after the pick")
  assertEqual(picker.label.text, "Off", "The closed picker's text after the pick")
  assertEqual(picker.popup.parent, nil, "The list's parent once closed")
  assert(picker:hasFocus(source), "the source's focus should come back to the picker")
end

-- A back closes the list and changes nothing, even with the highlight moved
local function aBackClosesTheListUnchanged()
  local picker, changes = offHiddenShownPicker()
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, 20, 20, source)
  TestInput.dispatch(screen, source, UIKeyPress.SELECT)
  TestInput.dispatch(screen, source, UIKeyPress.DOWN)

  TestInput.dispatch(screen, source, UIKeyPress.BACK)

  assert(not picker.isOpen, "a back should close the list")
  assertEqual(#changes, 0, "The changes a back reported")
  assertEqual(picker.value, "hidden", "The picker's value after a back")
  assert(picker:hasFocus(source), "the source's focus should come back to the picker")
end

-- Closed, left and right step to the choice beside the picked one, reporting it, and go no further than the ends
local function leftAndRightStepThroughTheChoicesWhileClosed()
  local picker, changes = offHiddenShownPicker()
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, 20, 20, source)

  TestInput.dispatch(screen, source, UIKeyPress.RIGHT)
  TestInput.dispatch(screen, source, UIKeyPress.RIGHT)
  TestInput.dispatch(screen, source, UIKeyPress.LEFT)

  assertEqual(table.concat(changes, ","), "shown,hidden", "The values left and right reported")
  assertEqual(picker.label.text, "Hidden", "The closed picker's text after stepping")
  assert(not picker.isOpen, "stepping should not open the list")
end

-- The list opens below the picker when its choices fit between the picker and the screen's bottom, and above it when they
-- don't, as wide as the picker at least and inside the screen's sides
local function theListOpensBelowWhereThereIsRoomAndAboveWhereThereIsNot()
  local source = TestInput.playerSource()
  local top = offHiddenShownPicker()
  local topScreen = screenWithPickerAt(top, 280, 100, source)
  top:open(source)
  topScreen:layOut()
  local topX, topY = top:getScreenPos()
  local listX, listY = top.popup.list:getScreenPos()
  local list = top.popup.list.layoutRect
  assert(listY >= topY + top.layoutRect.height, "near the top the list should open below the picker")
  assert(list.width >= top.layoutRect.width, "the list should be as wide as the picker at least")
  assert(listX + list.width <= SCREEN_WIDTH, "the list should end inside the screen's right side")
  assert(listX <= topX, "the list should start at the picker's left or left of it")

  local bottom = offHiddenShownPicker()
  local bottomScreen = screenWithPickerAt(bottom, 20, SCREEN_HEIGHT - 80, source)
  bottom:open(source)
  bottomScreen:layOut()
  local _, bottomY = bottom:getScreenPos()
  local _, aboveY = bottom.popup.list:getScreenPos()
  assert(aboveY + bottom.popup.list.layoutRect.height <= bottomY, "near the bottom the list should open above the picker")
  assert(aboveY >= 0, "the list should start inside the screen's top")
end

-- An open list follows its screen's new size, staying inside the screen's sides once the screen narrows
local function anOpenListStaysInsideAScreenThatNarrows()
  local source = TestInput.playerSource()
  local picker = offHiddenShownPicker()
  local screen = screenWithPickerAt(picker, 140, 100, source)
  picker:open(source)
  screen:layOut()
  local narrowWidth = 240
  screen:setFixedSize(narrowWidth, SCREEN_HEIGHT)
  screen:layOut()
  screen:update(0)
  screen:layOut()
  local listX = picker.popup.list:getScreenPos()
  local listWidth = picker.popup.list.layoutRect.width
  assert(listX + listWidth <= narrowWidth, "the list should end inside the narrowed screen, not at " .. listX + listWidth)
end

-- A list of names wider than the closed picker is as wide as its widest name at its size and stays inside the screen; one of
-- more than six choices shows six and scrolls, starting on the picked choice
local function aListIsAsWideAsItsNamesAndScrollsWhatDoesNotFit()
  local choices, values = {}, {}
  for i = 1, 30 do
    choices[i] = {text = "Stage " .. i .. "% | Character " .. (100 - i) .. "%", translate = false}
    values[i] = i
  end
  local picker = PopupPicker({choices = choices, values = values, selectedIndex = 25})
  picker:setLayoutRule("sizing", {horizontal = Layout.fixed(120)})
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, 250, 300, source)
  picker:open(source)
  screen:layOut()

  local list = picker.popup.list
  local listX, listY = list:getScreenPos()
  local widestName = picker.choices[1]:measureContentWidth()
  assert(list.layoutRect.width >= widestName + 24, "the list should be as wide as its widest name and its padding")
  assert(listX >= 12 and listX + list.layoutRect.width <= SCREEN_WIDTH - 12, "the list should stay 12 inside the screen")
  assertEqual(list.layoutRect.height, 6 * Layout.TOUCH_TARGET_SIZE + 4, "The height of a long list, six choices and padding")
  assertEqual(assert(picker.choices[25].label).shownFontSize, 16, "The size of a name in the wide list")
  local _, choiceY = picker.choices[25]:getScreenPos()
  assert(choiceY >= listY and choiceY + 44 <= listY + list.layoutRect.height, "the picked choice should be scrolled into view")
end

-- Returns a picker of the count of choices named long enough to be wider than a phone's half, the first picked
---@param count integer
---@return PopupPicker
local function pickerOfLongNames(count)
  local choices, values = {}, {}
  for i = 1, count do
    choices[i] = {text = "Garbage pattern number " .. i, translate = false}
    values[i] = i
  end
  local picker = PopupPicker({choices = choices, values = values})
  picker:setLayoutRule("sizing", {horizontal = Layout.fixed(80)})
  return picker
end

-- Opens the picker at the point on a screen of the size and returns the list's rect on screen
---@param picker PopupPicker
---@param x number
---@param y number
---@param width number
---@param height number
---@return number listX
---@return number listY
---@return number listWidth
---@return number listHeight
local function openListAt(picker, x, y, width, height)
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, x, y, source)
  screen:setFixedSize(width, height)
  screen:layOut()
  picker:open(source)
  screen:layOut()
  local list = picker.popup.list
  local listX, listY = list:getScreenPos()
  return listX, listY, list.layoutRect.width, list.layoutRect.height
end

-- A list wider than its picker grows right from a picker at the screen's left, and left from one at the screen's right, so it
-- always stays inside the screen's sides
local function aWideListGrowsTowardTheRoomBesideThePicker()
  local atLeft = pickerOfLongNames(3)
  local leftX, _, leftWidth = openListAt(atLeft, 12, 100, SCREEN_WIDTH, SCREEN_HEIGHT)
  assertEqual(leftX, 12, "The left of the list of a picker at the screen's left")
  assert(leftWidth > 80, "the list should be wider than its picker")

  local atRight = pickerOfLongNames(3)
  local rightX, _, rightWidth = openListAt(atRight, SCREEN_WIDTH - 12 - 80, 100, SCREEN_WIDTH, SCREEN_HEIGHT)
  assertEqual(rightX + rightWidth, SCREEN_WIDTH - 12, "The right of the list of a picker at the screen's right")
  assert(rightX < SCREEN_WIDTH - 12 - 80, "the list should grow left of the picker")
end

-- On a short screen, a list whose six choices fit neither above nor below its picker takes the room on the side with more of
-- it, leaving the picker in view, and scrolls with its picked choice in view, whether the picker sits high or low
local function aListOnAShortScreenTakesTheBiggerSidesRoom()
  local shortHeight = 300
  for _, pickerY in ipairs({40, 230}) do
    local picker = pickerOfLongNames(20)
    picker:setSelectedIndex(15)
    local _, listY, _, listHeight = openListAt(picker, 100, pickerY, SCREEN_WIDTH, shortHeight)
    local _, shownPickerY = picker:getScreenPos()
    local pickerBottom = shownPickerY + picker.layoutRect.height
    assert(listHeight < 6 * Layout.TOUCH_TARGET_SIZE + 4, "six choices shouldn't fit, picker at " .. pickerY)
    assert(listHeight >= Layout.TOUCH_TARGET_SIZE, "the list should show a choice at least, picker at " .. pickerY)
    assert(listY >= pickerBottom or listY + listHeight <= shownPickerY,
           "the list should leave the picker in view, picker at " .. pickerY)
    assert(listY >= 12 and listY + listHeight <= shortHeight - 12, "the list should stay inside the screen, picker at " .. pickerY)
    local _, choiceY = picker.choices[15]:getScreenPos()
    assert(choiceY >= listY and choiceY + Layout.TOUCH_TARGET_SIZE <= listY + listHeight,
           "the picked choice should be in view, picker at " .. pickerY)
  end
end

-- A list too wide for a narrow screen is as wide as the screen leaves, its names shrunk to fit
local function aListTooWideForTheScreenFitsBetweenItsSides()
  local narrowWidth = 120
  local picker = pickerOfLongNames(3)
  local listX, _, listWidth = openListAt(picker, 20, 100, narrowWidth, SCREEN_HEIGHT)
  assertEqual(listX, 12, "The left of a list too wide for the screen")
  assertEqual(listWidth, narrowWidth - 24, "The width of a list too wide for the screen")
end

-- A picker without choices shows no name and no indicator and doesn't open; given choices later, it shows the one picked and
-- opens a list of them
local function aPickerTakesNewChoicesAndCanHaveNone()
  local changes = {}
  local picker = PopupPicker({choices = {}, values = {}, onChange = function(_, value)
    changes[#changes + 1] = value
  end})
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, 20, 100, source)
  assertEqual(picker.label.text, "", "The name a picker without choices shows")
  assertEqual(picker.indicator.isVisible, false, "Whether a picker without choices shows its indicator")
  picker:activate(source)
  assertEqual(picker.isOpen, false, "Whether a picker without choices opens")

  picker:setChoices({{text = "Cheer", translate = false}, {text = "Ouch", translate = false}}, {"cheer.ogg", "ouch.ogg"}, 2)
  screen:layOut()
  assertEqual(picker.label.text, "Ouch", "The name shown once the picker has choices")
  assertEqual(picker.value, "ouch.ogg", "The value picked once the picker has choices")
  assertEqual(picker.indicator.isVisible, true, "Whether a picker with choices shows its indicator")
  picker:activate(source)
  screen:layOut()
  assertEqual(#picker.popup.list.buttons, 2, "The choices in the opened list")
  picker.popup.list.buttons[1]:onClick(source, 0)
  assertEqual(table.concat(changes, ","), "cheer.ogg", "The values reported")
end

-- Runs the test with the screen on the game's ui tree, where touches find it, and the canvas the screen's size, and takes it off
-- afterwards
---@param screen UiElement
---@param test fun()
local function withScreenTouchable(screen, test)
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  GAME:setCanvasSize(SCREEN_WIDTH, SCREEN_HEIGHT)
  screen:setLayoutRule("floating", Layout.floatAt("leftTop"))
  GAME.uiRoot:addChild(screen)
  local ok, err = pcall(test)
  touchHandler:release(-1, -1)
  screen:detach()
  GAME:setCanvasSize(canvasWidth, canvasHeight)
  if not ok then
    error(err, 0)
  end
end

-- Taps the middle of the element
---@param element UiElement
local function tap(element)
  local x, y = element:getScreenPos()
  x, y = x + element.layoutRect.width / 2, y + element.layoutRect.height / 2
  touchHandler:touch(x, y)
  touchHandler:release(x, y)
end

-- A tap on the picker opens the list, a tap on a choice picks it, and a tap outside the list closes it unchanged
local function tapsOpenPickAndCloseTheList()
  local picker, changes = offHiddenShownPicker()
  local source = TestInput.playerSource()
  local screen = screenWithPickerAt(picker, 20, 20, source)
  withScreenTouchable(screen, function()
    GAME.uiRoot:layOut()
    tap(picker)
    GAME.uiRoot:layOut()
    assert(picker.isOpen, "a tap on the picker should open the list")

    tap(picker.choices[3])
    assertEqual(table.concat(changes, ","), "shown", "The values a tap on a choice reported")
    assert(not picker.isOpen, "a tap on a choice should close the list")

    GAME.uiRoot:layOut()
    tap(picker)
    GAME.uiRoot:layOut()
    touchHandler:touch(SCREEN_WIDTH - 5, SCREEN_HEIGHT - 5)
    touchHandler:release(SCREEN_WIDTH - 5, SCREEN_HEIGHT - 5)
    assert(not picker.isOpen, "a tap outside the list should close it")
    assertEqual(#changes, 1, "The changes after a tap outside the list")
  end)
end

-- A picker narrower than its widest name gives its picked name all its room but its padding, the gap and the indicator, so the
-- name shrinks no more than it has to
local function aNarrowPickerGivesItsNameAllItsRoom()
  local picker = offHiddenShownPicker()
  picker:setLayoutRule("sizing", {horizontal = Layout.fixed(80)})
  screenWithPickerAt(picker, 20, 20, TestInput.playerSource())

  local padding = picker.layoutRules.padding
  local gap = picker.layoutRules.childGap
  assert(padding)
  assertEqual(picker.label.layoutRect.width, 80 - padding.left - padding.right - gap - picker.indicator.layoutRect.width,
              "The name's width in a picker 80 wide")
end

closedItShowsThePickedChoiceAndAnIndicator()
aNarrowPickerGivesItsNameAllItsRoom()
aSelectOpensTheListWithThePickedChoiceHighlighted()
upAndDownMoveTheHighlightAndASelectPicksIt()
aBackClosesTheListUnchanged()
leftAndRightStepThroughTheChoicesWhileClosed()
theListOpensBelowWhereThereIsRoomAndAboveWhereThereIsNot()
anOpenListStaysInsideAScreenThatNarrows()
aListIsAsWideAsItsNamesAndScrollsWhatDoesNotFit()
aWideListGrowsTowardTheRoomBesideThePicker()
aListOnAShortScreenTakesTheBiggerSidesRoom()
aListTooWideForTheScreenFitsBetweenItsSides()
aPickerTakesNewChoicesAndCanHaveNone()
tapsOpenPickAndCloseTheList()
