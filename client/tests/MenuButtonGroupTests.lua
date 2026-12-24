local MenuButtonGroup = require("client.src.ui.MenuButtonGroup")
local MenuButtonGroupChoice = require("client.src.ui.MenuButtonGroupChoice")
local ButtonGroupMenuItem = require("client.src.ui.ButtonGroupMenuItem")
local TabsMenuItem = require("client.src.ui.TabsMenuItem")
local Layout = require("client.src.ui.Layout")
local LayoutSolver = require("client.src.ui.LayoutSolver")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual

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
  return ButtonGroupMenuItem({title = "Show FPS", translate = false}, offOnGroup())
end

-- A button group row is a row of the new menu with its title at its left and its group at its right, 8 below the row's top,
-- with the group's choices 2 in from its edges, each 6 above and below its name written in the strong font
local function aButtonGroupRowHasItsTitleLeftAndItsGroupRight()
  local row = showFpsRow()
  row:layOut()
  local group = row.buttonGroup
  local groupX, groupY = group:getPositionRelativeToElement(row)
  local off = group.buttons[1]
  local offX, offY = off:getPositionRelativeToElement(group)
  local label = assert(off.label)
  local _, nameY = label:getPositionRelativeToElement(off)

  assertEqual(row.title.fontName, "strong", "The title's font")
  assertEqual(row.title:getPositionRelativeToElement(row), 20, "The title's distance from the row's left")
  assertEqual(groupX + group.layoutRect.width, row.layoutRect.width - 20, "The group's right edge in the row")
  assertEqual(groupY, 8, "The group's distance from the row's top")
  assertEqual(row.layoutRect.height, group.layoutRect.height + 16, "The row's height, the group's and 8 above and below it")
  assertEqual(offX, 2, "The first choice's distance from the group's left")
  assertEqual(offY, 2, "The first choice's distance from the group's top")
  assertEqual(group.layoutRect.height, off.layoutRect.height + 4, "The group's height, its choices' and 2 above and below them")
  assertEqual(nameY, 6, "The name's distance from its choice's top")
  assertEqual(off.layoutRect.height, label.layoutRect.height + 12, "A choice's height, its name's and 6 above and below it")
  assertEqual(label.fontName, "strong", "A choice's font")
  assertEqual(label.fontSize, 16, "A choice's font size")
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

-- The picked choice is written in the picked text color, on its fill, and the others in the normal color, whether or not the
-- selection is on the row, as the row's frame shows that
local function thePickedChoiceIsWrittenInThePickedColor()
  local row = showFpsRow()
  local off, on = row.buttonGroup.buttons[1], row.buttonGroup.buttons[2]
  local picked = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.PICKED)
  local normal = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL)
  assertEqual(assert(off.label).textColor, picked, "The picked choice's color")
  assertEqual(assert(on.label).textColor, normal, "The color of a choice that isn't picked")

  row:setSelected(true)
  assertEqual(assert(off.label).textColor, picked, "The picked choice's color while the row is selected")
  assertEqual(assert(on.label).textColor, normal, "The color of a choice that isn't picked while the row is selected")

  row:setSelected(false)
  row.buttonGroup:choose(2)
  assertEqual(assert(on.label).textColor, picked, "The newly picked choice's color")
  assertEqual(assert(off.label).textColor, normal, "The color of the choice no longer picked")
end

-- A button group row too narrow for its title and its group at their sizes shrinks both, the wider first, keeping the choices
-- equally wide and writing each name whole in the largest font that fits its choice
local function aRowTooNarrowShrinksItsTitleAndItsChoicesNames()
  local group = MenuButtonGroup({
    buttons = {
      MenuButtonGroupChoice({text = "Automatic", translate = false}),
      MenuButtonGroupChoice({text = "OpenGL", translate = false})
    },
    values = {1, 2},
    selectedIndex = 1
  })
  local row = ButtonGroupMenuItem({title = "Renderer (after restart)", translate = false}, group)
  row:setLayoutRule("sizing", {horizontal = Layout.fixed(366), vertical = assert(row.layoutRules.sizing).vertical})
  row:layOut()
  local automatic, openGL = group.buttons[1], group.buttons[2]
  local titleX = row.title:getPositionRelativeToElement(row)
  local groupX = group:getPositionRelativeToElement(row)

  assert(row.title.shownFontSize < row.title.fontSize, "The title should be written smaller, at " .. row.title.shownFontSize)
  assert(assert(automatic.label).shownFontSize < 16, "Automatic, the longer name, should be written smaller, at " .. assert(automatic.label).shownFontSize)
  assert(assert(openGL.label).shownFontSize >= assert(automatic.label).shownFontSize, "OpenGL, the shorter name, should be no smaller than Automatic")
  for _, choice in ipairs(group.buttons) do
    local label = assert(choice.label)
    local room = label.layoutRect.width - label.paddingLeft - label.paddingRight
    assert(label.shownFontSize == label.fontSize or label:getFont(label.shownFontSize + 1):getWidth(label.text) > room,
           label.text .. " should be written in the largest size that fits its choice, not " .. label.shownFontSize)
  end
  assert(math.abs(automatic.layoutRect.width - openGL.layoutRect.width) <= 2, "Automatic and OpenGL should be equally wide, not "
         .. automatic.layoutRect.width .. " and " .. openGL.layoutRect.width)
  assertEqual(assert(automatic.label).shownText, "Automatic", "The name's text, never cut short")
  assert(assert(automatic.label).drawable:getWidth() <= assert(automatic.label).layoutRect.width, "The longer name should fit in its width")
  assertEqual(groupX + group.layoutRect.width, 366 - 20, "The group's right edge in the row")
  assert(titleX + row.title.layoutRect.width <= groupX - 18, "The title should end 18 short of the group")
end

-- A choice with both an image and a name has the image, 24 high, centered over the name, 2 above it
local function aChoiceWithAnImageHasItOverItsName()
  local choice = MenuButtonGroupChoice({text = "1 Player", translate = false, image = GAME.theme:loadMenuImage("icons/singlePlayer")})
  local group = MenuButtonGroup({buttons = {choice}, values = {1}, selectedIndex = 1})
  group:layOut()
  local icon = assert(choice.icon)
  local iconX, iconY = icon:getPositionRelativeToElement(choice)
  local label = assert(choice.label)
  local nameX, nameY = label:getPositionRelativeToElement(choice)

  assertEqual(icon.layoutRect.width, 24, "The image's width")
  assertEqual(choice.icon.layoutRect.height, 24, "The image's height")
  assertEqual(iconY, 6, "The image's distance from the choice's top")
  assertEqual(nameY, iconY + 24 + 2, "The name's distance from the choice's top")
  assertEqual(choice.layoutRect.height, nameY + label.layoutRect.height + 6, "The choice's height")
  assertEqual(iconX, LayoutSolver.toEvenPoints((choice.layoutRect.width - 24) / 2), "The image's distance from the choice's left")
  assertEqual(nameX, LayoutSolver.toEvenPoints((choice.layoutRect.width - label.layoutRect.width) / 2),
              "The name's distance from the choice's left")
  assertEqual(choice.icon.color, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.PICKED), "The picked choice's image color")
end

-- A tabs row lays its group across its whole width, every tab an equal share of it, and highlights it while it is selected
local function aTabsRowLaysItsGroupAcrossIt()
  local function tab(text, icon)
    return MenuButtonGroupChoice({text = text, translate = false, image = GAME.theme:loadMenuImage("icons/" .. icon)})
  end
  local group = MenuButtonGroup({
    buttons = {tab("Players", "multiplayer"), tab("Single Player", "singlePlayer"), tab("Leaderboard", "online")},
    values = {1, 2, 3},
    selectedIndex = 1
  })
  local row = TabsMenuItem({buttonGroup = group, layoutRules = {sizing = {horizontal = Layout.fixed(436)}}})
  row:layOut()
  local groupX = group:getPositionRelativeToElement(row)

  assertEqual(groupX, 0, "The group's distance from the row's left")
  assertEqual(group.layoutRect.width, 436, "The group's width")
  assert(not row.frame.isVisible, "The selection's frame should be hidden while the row isn't selected")
  row:setSelected(true)
  assert(row.frame.isVisible, "The selection's frame should show while the row is selected")
  assertEqual(row.frame.layoutRect.width, 436, "The selection's frame's width, the row's")
  for i, choice in ipairs(group.buttons) do
    assert(math.abs(choice.layoutRect.width - (436 - 4) / 3) < 2, "Tab " .. i .. " should take a third of the group, not "
           .. choice.layoutRect.width)
  end
end

-- A tabs row of text tabs given only a width, as Mods gives it, is still as high as a touch target
local function aTabsRowGivenOnlyAWidthIsATouchTargetHigh()
  local row = TabsMenuItem({buttonGroup = lowMediumHighGroup(), layoutRules = {sizing = {horizontal = Layout.GROW}}})
  row:setLayoutRule("floating", Layout.floatAt("leftTop"))
  row:layOut()
  assert(row.layoutRect.height >= Layout.TOUCH_TARGET_SIZE, "the row should be a touch target high, not " .. row.layoutRect.height)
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

  group:choose(2)
  assert(not firstDivider:isBetweenUnpickedChoices() and not secondDivider:isBetweenUnpickedChoices(),
         "Neither divider beside picked Medium should be drawn")

  group:choose(3)
  assert(firstDivider:isBetweenUnpickedChoices(), "The divider between Low and Medium should be drawn while High is picked")
  assert(not secondDivider:isBetweenUnpickedChoices(), "The divider beside picked High should not be drawn")
end

aButtonGroupRowHasItsTitleLeftAndItsGroupRight()
everyChoiceIsAsWideAsTheWidest()
thePickedChoiceIsWrittenInThePickedColor()
aRowTooNarrowShrinksItsTitleAndItsChoicesNames()
aChoiceWithAnImageHasItOverItsName()
aTabsRowLaysItsGroupAcrossIt()
aTabsRowGivenOnlyAWidthIsATouchTargetHigh()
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

-- A choice drawn as an icon is tinted as a name is written: in the picked color while picked and the normal color otherwise
local function aChoiceDrawnAsAnIconIsTintedAsANameIsWritten()
  local row = ButtonGroupMenuItem({title = "Configuration", translate = false}, keyboardControllerGroup())
  local keyboard, controller = row.buttonGroup.buttons[1], row.buttonGroup.buttons[2]
  assert(keyboard.label == nil, "A choice drawn as an icon should have no name")
  assertEqual(assert(keyboard.icon).color, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.PICKED), "The picked icon's color")
  assertEqual(assert(controller.icon).color, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), "The color of an icon that isn't picked")
end

-- A group given a height is that high, its choices 2 in from its edges
local function aGroupGivenAHeightIsThatHigh()
  local group = keyboardControllerGroup(40)
  group:layOut()

  assertEqual(group.layoutRect.height, 40, "The group's height")
  assertEqual(group.buttons[1].layoutRect.height, 36, "A choice's height")
end

-- Setting a group's choices replaces the ones it had, divides the new ones and colors them
local function settingTheChoicesDividesAndColorsTheNewOnes()
  local row = ButtonGroupMenuItem({title = "Configuration", translate = false}, keyboardControllerGroup())
  local group = row.buttonGroup
  local keyboard = MenuButtonGroupChoice({image = GAME.theme:getInputPromptIcon("keyboard")})
  local controller = MenuButtonGroupChoice({image = GAME.theme:getSpecificInputIcon("controller", "generic")})
  local add = MenuButtonGroupChoice({image = GAME.theme:getInputPromptIcon("controller_add")})

  group:setButtons({keyboard, controller, add}, {1, 2, 3}, 2)

  assertEqual(#group.children, 5, "The group's children, three choices and two dividers")
  assert(group.children[2].choiceBefore == keyboard and group.children[4].choiceAfter == add,
         "The dividers should be between the new choices")
  assertEqual(group.value, 2, "The group's value")
  assertEqual(assert(controller.icon).color, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.PICKED), "The picked new choice's color")
  assertEqual(assert(add.icon).color, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), "The color of a new choice that isn't picked")
end

aChoiceDrawnAsAnIconIsTintedAsANameIsWritten()
aGroupGivenAHeightIsThatHigh()
settingTheChoicesDividesAndColorsTheNewOnes()
