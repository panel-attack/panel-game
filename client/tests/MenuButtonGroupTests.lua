local MenuButtonGroup = require("client.src.ui.MenuButtonGroup")
local MenuButtonGroupChoice = require("client.src.ui.MenuButtonGroupChoice")
local ButtonGroupMenuItem = require("client.src.ui.ButtonGroupMenuItem")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual
local positionIn = TestUtils.positionIn

-- Returns a menu button group of the choices Off and On with Off picked
---@return MenuButtonGroup
local function offOnGroup()
  return MenuButtonGroup({
    buttons = {MenuButtonGroupChoice({text = "Off", translate = false}), MenuButtonGroupChoice({text = "On", translate = false})},
    values = {false, true},
    selectedIndex = 1
  })
end

-- Returns a menu button group of the choices Low, Medium and High with Low picked
---@return MenuButtonGroup
local function lowMediumHighGroup()
  return MenuButtonGroup({
    buttons = {
      MenuButtonGroupChoice({text = "Low", translate = false}),
      MenuButtonGroupChoice({text = "Medium", translate = false}),
      MenuButtonGroupChoice({text = "High", translate = false})
    },
    values = {1, 2, 3},
    selectedIndex = 1
  })
end

-- Returns a row titled Show FPS with an Off and On group, Off picked
---@return ButtonGroupMenuItem
local function showFpsRow()
  return ButtonGroupMenuItem({title = "Show FPS", translate = false, buttonGroup = offOnGroup()})
end

-- A button group row is a row of the new menu with its title at its left and its group, 28 high, at its right, with the
-- group's choices 2 in from its edges and written in the strong font
local function aButtonGroupRowHasItsTitleLeftAndItsGroupRight()
  local row = showFpsRow()
  row:layOut()
  local group = row.buttonGroup
  local groupX, groupY = positionIn(group, row)
  local off = group.buttons[1]
  local offX, offY = positionIn(off, group)

  assertEqual(row.layoutRect.height, 44, "The row's height")
  assertEqual(row.title.fontName, "strong", "The title's font")
  assertEqual(positionIn(row.title, row), 22, "The title's distance from the row's left")
  assertEqual(group.layoutRect.height, 28, "The group's height")
  assertEqual(groupX + group.layoutRect.width, row.layoutRect.width - 22, "The group's right edge in the row")
  assertEqual(groupY, 8, "The group's distance from the row's top")
  assertEqual(offX, 2, "The first choice's distance from the group's left")
  assertEqual(offY, 2, "The first choice's distance from the group's top")
  assertEqual(off.layoutRect.height, 24, "A choice's height")
  assertEqual(off.label.fontName, "strong", "A choice's font")
end

-- Every choice of a group is as wide as its widest, so a short name sits in as wide a slot as a long one
local function everyChoiceIsAsWideAsTheWidest()
  local group = MenuButtonGroup({
    buttons = {
      MenuButtonGroupChoice({text = "Off", translate = false}),
      MenuButtonGroupChoice({text = "Windowed fullscreen", translate = false})
    },
    values = {1, 2},
    selectedIndex = 1
  })
  group:layOut()
  local off, long = group.buttons[1], group.buttons[2]

  assert(long.layoutRect.width > 56, "The long name's choice should be wider than the narrowest a choice is")
  assertEqual(off.layoutRect.width, long.layoutRect.width, "The width of Off beside a longer name")
end

-- The picked choice is written in the picked text color, on its fill, and the others in the subtitle color, or the normal color
-- while the selection is on the row
local function thePickedChoiceIsWrittenInThePickedColor()
  local row = showFpsRow()
  local off, on = row.buttonGroup.buttons[1], row.buttonGroup.buttons[2]
  local picked = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.PICKED)
  local normal = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL)
  local subtitle = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.SUBTITLE)
  assertEqual(off.label.textColor, picked, "The picked choice's color")
  assertEqual(on.label.textColor, subtitle, "The color of a choice that isn't picked")

  row:setSelected(true)
  assertEqual(off.label.textColor, picked, "The picked choice's color while the row is selected")
  assertEqual(on.label.textColor, normal, "The color of a choice that isn't picked while the row is selected")

  row:setSelected(false)
  row.buttonGroup:setActiveButton(2)
  assertEqual(on.label.textColor, picked, "The newly picked choice's color")
  assertEqual(off.label.textColor, subtitle, "The color of the choice no longer picked")
end

-- A group has a divider between each two choices side by side, and divides them again when a choice is removed
local function aDividerSitsBetweenEachTwoChoices()
  local group = lowMediumHighGroup()
  local low, medium, high = group.buttons[1], group.buttons[2], group.buttons[3]
  local firstDivider, secondDivider = group.children[2], group.children[4]

  assertEqual(#group.children, 5, "The group's children, three choices and two dividers")
  assert(group.children[1] == low and group.children[3] == medium and group.children[5] == high,
         "The choices should be the group's first, third and fifth children")
  assert(firstDivider.choiceBefore == low and firstDivider.choiceAfter == medium, "The first divider should be between Low and Medium")
  assert(secondDivider.choiceBefore == medium and secondDivider.choiceAfter == high,
         "The second divider should be between Medium and High")

  group:removeButton(medium)

  assertEqual(#group.children, 3, "The group's children once Medium is removed")
  local divider = group.children[2]
  assert(divider.choiceBefore == low and divider.choiceAfter == high, "The divider should be between Low and High")
end

-- A divider is drawn only between two choices that aren't picked, as the picked choice's tile stands apart on its own
local function aDividerIsDrawnOnlyBetweenChoicesThatArentPicked()
  local group = lowMediumHighGroup()
  local firstDivider, secondDivider = group.children[2], group.children[4]
  assert(not firstDivider:isBetweenUnpickedChoices(), "The divider beside picked Low should not be drawn")
  assert(secondDivider:isBetweenUnpickedChoices(), "The divider between Medium and High should be drawn while Low is picked")

  group:setActiveButton(2)
  assert(not firstDivider:isBetweenUnpickedChoices() and not secondDivider:isBetweenUnpickedChoices(),
         "Neither divider beside picked Medium should be drawn")

  group:setActiveButton(3)
  assert(firstDivider:isBetweenUnpickedChoices(), "The divider between Low and Medium should be drawn while High is picked")
  assert(not secondDivider:isBetweenUnpickedChoices(), "The divider beside picked High should not be drawn")
end

aButtonGroupRowHasItsTitleLeftAndItsGroupRight()
everyChoiceIsAsWideAsTheWidest()
thePickedChoiceIsWrittenInThePickedColor()
aDividerSitsBetweenEachTwoChoices()
aDividerIsDrawnOnlyBetweenChoicesThatArentPicked()

-- Returns a group of two choices drawn as the theme's keyboard and controller icons, the keyboard picked, at the height
---@param height number?
---@return MenuButtonGroup
local function keyboardControllerGroup(height)
  return MenuButtonGroup({
    buttons = {
      MenuButtonGroupChoice({image = GAME.theme:getInputPromptIcon("keyboard")}),
      MenuButtonGroupChoice({image = GAME.theme:getSpecificInputIcon("controller", "generic")})
    },
    values = {1, 2},
    selectedIndex = 1,
    height = height
  })
end

-- A choice drawn as an icon is tinted as a name is written: in the picked color while picked, the normal color while the
-- selection is on its row and the subtitle color otherwise
local function aChoiceDrawnAsAnIconIsTintedAsANameIsWritten()
  local row = ButtonGroupMenuItem({title = "Configuration", translate = false, buttonGroup = keyboardControllerGroup()})
  local keyboard, controller = row.buttonGroup.buttons[1], row.buttonGroup.buttons[2]
  local picked = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.PICKED)
  local normal = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL)
  local subtitle = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.SUBTITLE)
  assert(keyboard.label == nil, "A choice drawn as an icon should have no name")
  assertEqual(keyboard.icon.color, picked, "The picked icon's color")
  assertEqual(controller.icon.color, subtitle, "The color of an icon that isn't picked")

  row:setSelected(true)

  assertEqual(controller.icon.color, normal, "The color of an icon that isn't picked while the row is selected")
end

-- A group given a height is that high, its choices 2 in from its edges
local function aGroupGivenAHeightIsThatHigh()
  local group = keyboardControllerGroup(40)
  group:layOut()

  assertEqual(group.layoutRect.height, 40, "The group's height")
  assertEqual(group.buttons[1].layoutRect.height, 36, "A choice's height")
end

-- Setting a group's choices replaces the ones it had, divides the new ones and colors them for the selection on its row
local function settingTheChoicesDividesAndColorsTheNewOnes()
  local row = ButtonGroupMenuItem({title = "Configuration", translate = false, buttonGroup = keyboardControllerGroup()})
  local group = row.buttonGroup
  row:setSelected(true)
  local keyboard = MenuButtonGroupChoice({image = GAME.theme:getInputPromptIcon("keyboard")})
  local controller = MenuButtonGroupChoice({image = GAME.theme:getSpecificInputIcon("controller", "generic")})
  local add = MenuButtonGroupChoice({image = GAME.theme:getInputPromptIcon("controller_add")})

  group:setButtons({keyboard, controller, add}, {1, 2, 3}, 2)

  assertEqual(#group.children, 5, "The group's children, three choices and two dividers")
  assert(group.children[2].choiceBefore == keyboard and group.children[4].choiceAfter == add,
         "The dividers should be between the new choices")
  assertEqual(group.value, 2, "The group's value")
  assertEqual(controller.icon.color, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.PICKED), "The picked new choice's color")
  assertEqual(add.icon.color, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL),
              "The color of a new choice that isn't picked while the row is selected")
end

aChoiceDrawnAsAnIconIsTintedAsANameIsWritten()
aGroupGivenAHeightIsThatHigh()
settingTheChoicesDividesAndColorsTheNewOnes()
