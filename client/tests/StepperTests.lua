local Stepper = require("client.src.ui.Stepper")
local StepperMenuItem = require("client.src.ui.StepperMenuItem")
local Theme = require("client.src.mods.Theme")
local InputSource = require("client.src.input.InputSource")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual
local positionIn = TestUtils.positionIn
local TEXT_COLOR_NAMES = Theme.TEXT_COLOR_NAMES

-- Returns the name of a choice, written as it is
---@param text string
---@return StepperChoiceName
local function choiceName(text)
  return {text = text, translate = false}
end

-- Returns a stepper of the difficulties Easy, Normal and Hard on Normal, and the values it was changed to
---@return Stepper
---@return string[] changes
local function difficultyStepper()
  local changes = {}
  local stepper = Stepper({
    names = {choiceName("Easy"), choiceName("Normal"), choiceName("Hard")},
    values = {"easy", "normal", "hard"},
    selectedIndex = 2,
    onChange = function(value)
      changes[#changes + 1] = value
    end
  })
  return stepper, changes
end

-- Returns a laid out stepper row titled Difficulty
---@return StepperMenuItem
local function layOutDifficultyRow()
  local row = StepperMenuItem({title = "Difficulty", translate = false, stepper = difficultyStepper()})
  row:layOut()
  return row
end

-- A stepper row is a row of the new menu with its title at its left and its stepper at its right
local function aStepperRowHasItsTitleLeftAndItsStepperRight()
  local row = layOutDifficultyRow()
  local stepperX = positionIn(row.stepper, row)

  assertEqual(row.layoutRect.height, 44, "The row's height")
  assertEqual(row.title.fontName, "strong", "The title's font")
  assertEqual(positionIn(row.title, row), 22, "The title's distance from the row's left")
  assertEqual(stepperX + row.stepper.layoutRect.width, row.layoutRect.width - 18, "The stepper's right edge in the row")
end

-- The picked choice's name is written between the arrows, 4 from each, in the strong font at 20
local function theChoiceIsBetweenItsArrows()
  local row = layOutDifficultyRow()
  local stepper = row.stepper
  local leftX, leftY = positionIn(stepper.leftArrow, row)
  local choiceX = positionIn(stepper.choice, row)
  local rightX = positionIn(stepper.rightArrow, row)

  assertEqual(stepper.choice.shownText, "Normal", "The choice's text")
  assertEqual(stepper.choice.fontName, "strong", "The choice's font")
  assertEqual(stepper.choice.fontSize, 20, "The choice's font size")
  assertEqual(stepper.leftArrow.layoutRect.width, 24, "The left arrow's width")
  assertEqual(stepper.leftArrow.layoutRect.height, 24, "The left arrow's height")
  assertEqual(leftY, 10, "The left arrow's distance from the row's top")
  assertEqual(choiceX, leftX + 24 + 4, "The choice's left")
  assertEqual(rightX, choiceX + stepper.choice.layoutRect.width + 4, "The right arrow's left")
end

-- Stepping writes the next choice's name and tells the stepper's owner of its value, stopping at the list's ends
local function steppingShowsTheNextChoice()
  local stepper, changes = difficultyStepper()

  stepper:setState(3)
  stepper:setState(4)

  assertEqual(stepper.choice.shownText, "Hard", "The choice's text after a step right")
  assertEqual(stepper.value, "hard", "The stepper's value")
  assertEqual(#changes, 1, "The number of changes, the step past the end making none")
end

-- A tap on an arrow takes the choice before or after the picked one
local function aTapOnAnArrowStepsThatWay()
  local stepper = difficultyStepper()

  stepper.leftArrow:activate(InputSource.anyPlayer)

  assertEqual(stepper.value, "easy", "The value after a tap on the left arrow")

  stepper.rightArrow:activate(InputSource.anyPlayer)
  stepper.rightArrow:activate(InputSource.anyPlayer)

  assertEqual(stepper.value, "hard", "The value after two taps on the right arrow")
end

-- The arrows are in the subtitle color and the choice in the normal one, and both in the selected color while the selection is
-- on the row
local function theSelectedRowColorsItsChoiceAndArrows()
  local row = layOutDifficultyRow()
  local stepper = row.stepper
  local normal, subtitle = Theme.getTextColor(TEXT_COLOR_NAMES.NORMAL), Theme.getTextColor(TEXT_COLOR_NAMES.SUBTITLE)
  local selected = Theme.getTextColor(TEXT_COLOR_NAMES.SELECTED)
  assert(stepper.choice.textColor == normal, "The choice should start in the normal color")
  assert(stepper.leftArrow.color == subtitle and stepper.rightArrow.color == subtitle, "The arrows should start in the subtitle color")

  row:setSelected(true)

  assert(stepper.choice.textColor == selected, "The selected row's choice should be in the selected color")
  assert(stepper.leftArrow.color == selected and stepper.rightArrow.color == selected,
         "The selected row's arrows should be in the selected color")

  row:setSelected(false)

  assert(stepper.choice.textColor == normal and stepper.leftArrow.color == subtitle, "A row no longer selected should be as it started")
end

-- A stepper given no choices shows no arrows and no name, and shows the choices it is given later
local function aStepperWithoutChoicesShowsNoArrows()
  local stepper = Stepper({names = {}, values = {}})

  assert(not stepper.leftArrow.isVisible and not stepper.rightArrow.isVisible, "A stepper without choices should hide its arrows")
  assertEqual(stepper.choice.shownText, "", "The choice's text without choices")

  stepper:setChoices({choiceName("Yoshi")}, {"yoshi"}, 1)

  assert(stepper.leftArrow.isVisible and stepper.rightArrow.isVisible, "A stepper given choices should show its arrows")
  assertEqual(stepper.choice.shownText, "Yoshi", "The choice's text once it has choices")
end

aStepperRowHasItsTitleLeftAndItsStepperRight()
theChoiceIsBetweenItsArrows()
steppingShowsTheNextChoice()
aTapOnAnArrowStepsThatWay()
theSelectedRowColorsItsChoiceAndArrows()
aStepperWithoutChoicesShowsNoArrows()
