local ButtonMenuItem = require("client.src.ui.ButtonMenuItem")
local MenuItem = require("client.src.ui.MenuItem")
local Theme = require("client.src.mods.Theme")
local Layout = require("client.src.ui.Layout")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual
local TEXT_COLOR_NAMES = Theme.TEXT_COLOR_NAMES

-- Asserts the place puts something of the size in the middle of the room, or a point off it where the layout rounded its
-- edges to even points
---@param place number the distance from the room's start
---@param roomSize number
---@param size number
---@param message string
local function assertCenteredIn(place, roomSize, size, message)
  local exact = (roomSize - size) / 2
  assert(math.abs(place - exact) <= 1, message .. ": expected " .. exact .. " or a point off it, got " .. place)
end

-- Returns a laid out button row of the options, its title written as it is
---@param options MenuItemOptions
---@param badge MenuItemBadgeOptions?
---@return ButtonMenuItem
local function layOutRow(options, badge)
  options.title = options.title or "Endless"
  options.translate = false
  local row = ButtonMenuItem(options, function() end)
  if badge then
    row:addBadge(badge)
  end
  row:layOut()
  return row
end

-- A row with only a title is as wide as the list and a touch target high, its title in the theme's strong font
local function aRowWithOnlyATitleIsATouchTargetHigh()
  local row = layOutRow({})

  assertEqual(row.layoutRect.width, 470, "The row's width")
  assertEqual(row.layoutRect.height, Layout.TOUCH_TARGET_SIZE, "The row's height")
  assertEqual(row.title.fontName, "strong", "The title's font")
  assertEqual(row.title.fontSize, MenuItem.TEXT_SIZES.title, "The title's font size")
  assertEqual(row.title:getPositionRelativeToElement(row), 20, "The title's distance from the row's left")
end

-- A row's icon is left of its title, centered on the row's height
local function aRowsIconIsLeftOfItsTitle()
  local row = layOutRow({icon = "endless"})
  local icon = assert(row.icon)
  local iconX, iconY = icon:getPositionRelativeToElement(row)

  assertEqual(icon.layoutRect.width, 26, "The icon's width")
  assertEqual(icon.layoutRect.height, 26, "The icon's height")
  assertEqual(iconX, 20, "The icon's distance from the row's left")
  assertEqual(iconY, 10, "The icon's distance from the row's top")
  assertEqual(row.title:getPositionRelativeToElement(row), 64, "The title's distance from the row's left, past the icon")
end

-- A row's subtitle is under its title in the strong font and the subtitle color, the two centered on the row's height
local function aRowsSubtitleIsUnderItsTitle()
  local row = layOutRow({subtitle = "Play until you top out"})
  local titleX, titleY = row.title:getPositionRelativeToElement(row)
  local subtitle = assert(row.subtitle)
  local subtitleX, subtitleY = subtitle:getPositionRelativeToElement(row)

  assertEqual(subtitleX, titleX, "The subtitle's distance from the row's left")
  assertEqual(subtitleY, titleY + row.title.layoutRect.height + 2, "The subtitle's distance from the row's top")
  assertEqual(subtitle.fontName, "strong", "The subtitle's font")
  assertEqual(subtitle.fontSize, MenuItem.TEXT_SIZES.subtitle, "The subtitle's font size")
  assert(subtitle.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.SUBTITLE), "The subtitle should be in the subtitle color")
  local textsBottom = subtitleY + subtitle.layoutRect.height
  -- the layout rounds edges to even points, so the room above the texts and the room below can differ by 2
  assertEqual(titleY, 8, "The room above the title")
  assertEqual(row.layoutRect.height - textsBottom, 8, "The room below the subtitle")
end

-- A row without a subtitle shows none
local function aRowWithoutASubtitleHasNone()
  local row = layOutRow({})

  assert(row.subtitle == nil, "A row without a subtitle should have none")
end

-- The selected row's title and icon are in the selected color, the others' in the normal text color
local function theSelectedRowsTitleAndIconAreInTheSelectedColor()
  local row = layOutRow({icon = "endless"})
  local normal, selected = Theme.getTextColor(TEXT_COLOR_NAMES.NORMAL), Theme.getTextColor(TEXT_COLOR_NAMES.SELECTED)
  assert(row.title.textColor == normal and assert(row.icon).color == normal, "A row should start in the normal color")

  row:setSelected(true)

  assert(row.title.textColor == selected, "The selected row's title should be in the selected color")
  assert(assert(row.icon).color == selected, "The selected row's icon should be in the selected color")

  row:setSelected(false)

  assert(row.title.textColor == normal and assert(row.icon).color == normal, "A row no longer selected should be in the normal color")
end

-- A row of the main menu's sizes has the larger title, subtitle and icon, and is as high as they are and their padding
local function aMainMenuRowHasTheLargerSizes()
  local row = ButtonMenuItem({title = "Endless", translate = false, icon = "endless", subtitle = "Play until you top out",
                              textSizes = MenuItem.MAIN_MENU_TEXT_SIZES}, function() end)
  row:layOut()
  local subtitle = assert(row.subtitle)
  local _, subtitleY = subtitle:getPositionRelativeToElement(row)

  assertEqual(row.title.fontSize, 24, "The title's font size")
  assertEqual(subtitle.fontSize, 16, "The subtitle's font size")
  assertEqual(assert(row.icon).layoutRect.width, 32, "The icon's width")
  assertEqual(row.layoutRect.height, subtitleY + subtitle.layoutRect.height + 8, "The row's height, its texts and the room below them")
end

-- A button for a row of buttons is as wide as its title and a little room and a touch target high, its title centered in it
-- when it is widened
local function aButtonForARowIsAsWideAsItsTitle()
  local row = ButtonMenuItem.createForButtonRow({title = "Back", translate = false}, function() end)
  row:layOut()
  local titleX = row.title:getPositionRelativeToElement(row)
  assertEqual(row.layoutRect.width, titleX + row.title.layoutRect.width + 8, "The button's width, its title and the room right of it")
  assertEqual(titleX, 8, "The title's distance from the button's left")
  assertEqual(row.layoutRect.height, Layout.TOUCH_TARGET_SIZE, "The button's height")

  row:setLayoutRule("sizing", {horizontal = Layout.fixed(200), vertical = assert(row.layoutRules.sizing).vertical})
  row:layOut()
  local widenedTitleX = row.title:getPositionRelativeToElement(row)
  local roomRight = 200 - widenedTitleX - row.title.layoutRect.width
  assert(math.abs(widenedTitleX - roomRight) <= 2, "The title should be centered in the widened button")
end

-- A row given a least width is no narrower than that, rather than the list's width
local function aRowGivenALeastWidthIsThatWide()
  local row = layOutRow({leastWidth = 340})

  assertEqual(row.layoutRect.width, 340, "The row's width")
end

-- A row asking for an icon no theme has is an error naming it
local function aRowWithAnIconNoThemeHasErrors()
  TestUtils.expectErrorQuiet(function()
    layOutRow({icon = "noSuchIcon"})
  end, "noSuchIcon")
end

-- A row whose title is too long for the list's width widens to hold it
local function aRowWithALongTitleWidensToHoldIt()
  local row = layOutRow({title = "A title far too long to fit in a row the width of the list"})
  local titleX = row.title:getPositionRelativeToElement(row)

  assert(row.layoutRect.width > MenuItem.WIDTH, "The row should be wider than the list's " .. MenuItem.WIDTH)
  assertEqual(row.layoutRect.width, titleX + row.title.layoutRect.width + 20, "The row's width, its title and the room right of it")
end

-- A row set back is drawn faded, its title and icon in the dimmed text color
local function aSetBackRowIsDrawnFadedInTheDimmedColor()
  local row = layOutRow({icon = "endless"})
  local dimmed = Theme.getTextColor(TEXT_COLOR_NAMES.DIMMED)

  row:setSetBack(true)

  assertEqual(row:getCurrentDrawState(), "setBack", "The set back row's draw state")
  assert(row.title.textColor == dimmed and assert(row.icon).color == dimmed, "The set back row should be in the dimmed color")

  row:setSetBack(false)

  assertEqual(row:getCurrentDrawState(), "default", "The draw state of the row no longer set back")
  assert(row.title.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.NORMAL), "The row no longer set back should be in the normal color")
end

-- A row given a width too narrow for its title shrinks the whole title to fit beside its icon, and keeps it at its size
-- otherwise
local function aRowTooNarrowForItsTitleShrinksIt()
  local title = "A title far too long to fit in a row the width of the list"
  local row = layOutRow({icon = "endless", title = title})
  assertEqual(row.title.shownFontSize, MenuItem.TEXT_SIZES.title, "The size of the title of a row widened to hold it")

  row:setLayoutRule("sizing", {horizontal = Layout.fixed(MenuItem.WIDTH), vertical = assert(row.layoutRules.sizing).vertical})
  row:layOut()
  local titleX = row.title:getPositionRelativeToElement(row)

  assert(row.title.shownFontSize < MenuItem.TEXT_SIZES.title, "The title should be written smaller")
  assertEqual(row.title.shownText, title, "The shrunk title's text, never cut short")
  assert(titleX + row.title.layoutRect.width <= MenuItem.WIDTH - 20, "The title should end 20 short of the row's right, at "
         .. titleX + row.title.layoutRect.width)
  assert(row.title.drawable:getWidth() <= row.title.layoutRect.width, "The title should fit in its width")
end

-- A row's badge is at its right, 20 from its edge clear of the gear, and 8 from its top and bottom, its value alone centered in it
-- in the strong font
local function aRowsBadgeIsAtItsRight()
  local row = layOutRow({}, {value = "English"})
  local badge = row.badges[1]
  local badgeX, badgeY = badge:getPositionRelativeToElement(row)
  local valueX, valueY = badge.label:getPositionRelativeToElement(badge)

  assertEqual(badgeX + badge.layoutRect.width, MenuItem.WIDTH - 20, "The badge's right, 20 short of the row's")
  assertEqual(badgeY, 8, "The badge's distance from the row's top")
  assertEqual(badgeY + badge.layoutRect.height, row.layoutRect.height - 8, "The badge's bottom, 8 above the row's")
  assert(badge.captionLabel == nil, "A badge without a caption should have none")
  assertEqual(badge.label.text, "English", "The badge's value")
  assertEqual(badge.label.fontName, "strong", "The value's font")
  assertEqual(badge.label.fontSize, 17, "The value's font size")
  assertCenteredIn(valueX, badge.layoutRect.width, badge.label.layoutRect.width, "The value's distance from the badge's left")
  assertCenteredIn(valueY, badge.layoutRect.height, badge.label.layoutRect.height, "The value's distance from the badge's top")
  assertEqual(badge:getCurrentDrawState(), "default", "The badge's draw state")
  assert(badge.label.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.NORMAL), "The value should be in the normal color")
end

-- A badge with a caption has it over its value, the two centered in the badge, the caption smaller and in the subtitle color
local function aBadgesCaptionIsOverItsValue()
  local row = layOutRow({subtitle = "Play until you top out"}, {value = "24,310", caption = "Best"})
  local badge = row.badges[1]
  local captionLabel = assert(badge.captionLabel)
  local captionX, captionY = captionLabel:getPositionRelativeToElement(badge)
  local valueX, valueY = badge.label:getPositionRelativeToElement(badge)

  assertEqual(captionLabel.text, "Best", "The badge's caption")
  assertEqual(captionLabel.fontName, "strong", "The caption's font")
  assertEqual(captionLabel.fontSize, 13, "The caption's font size")
  assert(captionLabel.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.SUBTITLE), "The caption should be in the subtitle color")
  assertEqual(valueY, captionY + captionLabel.layoutRect.height, "The value's distance from the badge's top, under the caption")
  local roomBelow = badge.layoutRect.height - valueY - badge.label.layoutRect.height
  assert(math.abs(captionY - roomBelow) <= 2, "The texts should be centered on the badge's height, " .. captionY .. " above and "
         .. roomBelow .. " below")
  assertCenteredIn(captionX, badge.layoutRect.width, captionLabel.layoutRect.width, "The caption's distance from the left")
  assertCenteredIn(valueX, badge.layoutRect.width, badge.label.layoutRect.width, "The value's distance from the left")
end

-- A badge of a short value is 64 wide, and one of a longer value as wide as it with 12 either side
local function aBadgeIsAtLeast64Wide()
  assertEqual(layOutRow({}, {value = "5"}).badges[1].layoutRect.width, 64, "The width of a badge of a short value")
  local badge = layOutRow({}, {value = "131 / 247"}).badges[1]
  assertEqual(badge.layoutRect.width, badge.label.layoutRect.width + 24, "The width of a badge of a long value")
end

-- A dashed badge is drawn in its dashed state, its value in the subtitle color, and both kinds dim with a row set back
local function aDashedBadgeIsDrawnDashedAndDimsWithItsRow()
  local row = layOutRow({}, {value = "Debug only", isDashed = true})
  local subtitle = Theme.getTextColor(TEXT_COLOR_NAMES.SUBTITLE)

  assertEqual(row.badges[1]:getCurrentDrawState(), "dashed", "The dashed badge's draw state")
  assert(row.badges[1].label.textColor == subtitle, "The dashed badge's value should be in the subtitle color")

  row:setSetBack(true)

  assert(row.badges[1].label.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.DIMMED), "A set back row's badge should be dimmed")

  row:setSetBack(false)

  assert(row.badges[1].label.textColor == subtitle, "The badge of a row no longer set back should be in its own color again")
end

-- A row's second badge is right of its first, 18 apart, the second 20 from the row's right edge, and both dim with the row set back
local function aSecondBadgeIsRightOfTheFirst()
  local row = layOutRow({}, {value = "4/12", caption = "Stage"})
  row:addBadge({value = "2", caption = "Continues"})
  row:layOut()
  local first, second = row.badges[1], row.badges[2]
  local firstX = first:getPositionRelativeToElement(row)
  local secondX, secondY = second:getPositionRelativeToElement(row)

  assertEqual(#row.badges, 2, "The row's badges")
  assertEqual(secondX + second.layoutRect.width, MenuItem.WIDTH - 20, "The second badge's right, 20 short of the row's")
  assertEqual(secondX, firstX + first.layoutRect.width + 18, "The second badge's left, 18 past the first's right")
  assertEqual(secondY, 8, "The second badge's distance from the row's top")
  assertEqual(assert(second.captionLabel).text, "Continues", "The second badge's caption")

  row:setSetBack(true)

  local dimmed = Theme.getTextColor(TEXT_COLOR_NAMES.DIMMED)
  assert(first.label.textColor == dimmed and second.label.textColor == dimmed, "Both badges of a set back row should be dimmed")
end

-- A highlighted or a dashed badge is a note on its row: a pill as high as its value with 4 above and below it, centered on the
-- row's height and as far from its right as the row's texts are from its left, its value in the strong font at 15
local function aNoteBadgeIsAPillAsHighAsItsValue()
  for _, options in ipairs({{value = "Wants to play", isHighlighted = true}, {value = "Request sent", isDashed = true}}) do
    local row = layOutRow({subtitle = "You 48 ms"}, options)
    local badge = row.badges[1]
    local badgeX, badgeY = badge:getPositionRelativeToElement(row)
    local _, valueY = badge.label:getPositionRelativeToElement(badge)

    assertEqual(badge.label.fontName, "strong", "The value's font")
    assertEqual(badge.label.fontSize, 15, "The value's font size")
    assertEqual(valueY, 4, "The room above the value")
    assertEqual(badge.layoutRect.height, badge.label.layoutRect.height + 8, "The pill's height")
    assertEqual(badgeX + badge.layoutRect.width, MenuItem.WIDTH - 20, "The pill's right, 20 short of the row's")
    local roomBelow = row.layoutRect.height - badgeY - badge.layoutRect.height
    assert(math.abs(badgeY - roomBelow) <= 2, "The pill should be centered on the row's height, " .. badgeY .. " above and "
           .. roomBelow .. " below")
  end
end

-- A checked row has a check at its right, 20 from its edge and centered on its height, and a row not checked has none
local function aCheckedRowHasACheckAtItsRight()
  local row = layOutRow({})
  row:addCheck()
  row:layOut()
  local check = assert(row.check)
  local checkX, checkY = check:getPositionRelativeToElement(row)

  assertEqual(checkX + check.layoutRect.width, MenuItem.WIDTH - 20, "The check's right, 20 short of the row's")
  assertEqual(checkY, (row.layoutRect.height - check.layoutRect.height) / 2, "The check's distance from the row's top")
  assert(layOutRow({}).check == nil, "A row not checked should have no check")
end

aRowWithOnlyATitleIsATouchTargetHigh()
aRowsIconIsLeftOfItsTitle()
aRowsSubtitleIsUnderItsTitle()
aRowWithoutASubtitleHasNone()
theSelectedRowsTitleAndIconAreInTheSelectedColor()
aMainMenuRowHasTheLargerSizes()
aButtonForARowIsAsWideAsItsTitle()
aRowGivenALeastWidthIsThatWide()
aRowWithAnIconNoThemeHasErrors()
aRowWithALongTitleWidensToHoldIt()
aSetBackRowIsDrawnFadedInTheDimmedColor()
aRowTooNarrowForItsTitleShrinksIt()
aRowsBadgeIsAtItsRight()
aBadgesCaptionIsOverItsValue()
aBadgeIsAtLeast64Wide()
aDashedBadgeIsDrawnDashedAndDimsWithItsRow()
aNoteBadgeIsAPillAsHighAsItsValue()
aSecondBadgeIsRightOfTheFirst()
aCheckedRowHasACheckAtItsRight()
