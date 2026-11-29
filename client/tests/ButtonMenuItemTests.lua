local ButtonMenuItem = require("client.src.ui.ButtonMenuItem")
local MenuItem = require("client.src.ui.MenuItem")
local Theme = require("client.src.mods.Theme")
local Layout = require("client.src.ui.Layout")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual
local positionIn = TestUtils.positionIn
local TEXT_COLOR_NAMES = Theme.TEXT_COLOR_NAMES

-- Returns a laid out button row of the options, its title written as it is
---@param options table
---@return ButtonMenuItem
local function layOutRow(options)
  options.title = options.title or "Endless"
  options.translate = false
  options.onClick = function() end
  local row = ButtonMenuItem(options)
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
  assertEqual(positionIn(row.title, row), 22, "The title's distance from the row's left")
end

-- A row's icon is left of its title, centered on the row's height
local function aRowsIconIsLeftOfItsTitle()
  local row = layOutRow({icon = "endless"})
  local iconX, iconY = positionIn(row.icon, row)

  assertEqual(row.icon.layoutRect.width, 26, "The icon's width")
  assertEqual(row.icon.layoutRect.height, 26, "The icon's height")
  assertEqual(iconX, 22, "The icon's distance from the row's left")
  assertEqual(iconY, 10, "The icon's distance from the row's top")
  assertEqual(positionIn(row.title, row), 68, "The title's distance from the row's left, past the icon")
end

-- A row's subtitle is under its title in the strong font and the subtitle color, the two centered on the row's height
local function aRowsSubtitleIsUnderItsTitle()
  local row = layOutRow({subtitle = "Play until you top out"})
  local titleX, titleY = positionIn(row.title, row)
  local subtitleX, subtitleY = positionIn(row.subtitle, row)

  assertEqual(subtitleX, titleX, "The subtitle's distance from the row's left")
  assertEqual(subtitleY, titleY + row.title.layoutRect.height + 2, "The subtitle's distance from the row's top")
  assertEqual(row.subtitle.fontName, "strong", "The subtitle's font")
  assertEqual(row.subtitle.fontSize, MenuItem.TEXT_SIZES.subtitle, "The subtitle's font size")
  assert(row.subtitle.textColor == Theme.getTextColor(TEXT_COLOR_NAMES.SUBTITLE), "The subtitle should be in the subtitle color")
  local textsBottom = subtitleY + row.subtitle.layoutRect.height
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
  assert(row.title.textColor == normal and row.icon.color == normal, "A row should start in the normal color")

  row:setSelected(true)

  assert(row.title.textColor == selected, "The selected row's title should be in the selected color")
  assert(row.icon.color == selected, "The selected row's icon should be in the selected color")

  row:setSelected(false)

  assert(row.title.textColor == normal and row.icon.color == normal, "A row no longer selected should be in the normal color")
end

-- A main menu row has the main menu's larger title, subtitle and icon, and is as high as they are and their padding
local function aMainMenuRowHasTheLargerSizes()
  local row = ButtonMenuItem.createMainMenuRow({title = "Endless", translate = false, icon = "endless",
                                                subtitle = "Play until you top out", onClick = function() end})
  row:layOut()
  local _, subtitleY = positionIn(row.subtitle, row)

  assertEqual(row.title.fontSize, 24, "The title's font size")
  assertEqual(row.subtitle.fontSize, 16, "The subtitle's font size")
  assertEqual(row.icon.layoutRect.width, 32, "The icon's width")
  assertEqual(row.layoutRect.height, subtitleY + row.subtitle.layoutRect.height + 8, "The row's height, its texts and the room below them")
end

-- A button for a row of buttons is as wide as its title and a little room and a touch target high, its title centered in it
-- when it is widened
local function aButtonForARowIsAsWideAsItsTitle()
  local row = ButtonMenuItem.createForButtonRow({title = "Back", translate = false, onClick = function() end})
  row:layOut()
  local titleX = positionIn(row.title, row)
  assertEqual(row.layoutRect.width, titleX + row.title.layoutRect.width + 8, "The button's width, its title and the room right of it")
  assertEqual(titleX, 8, "The title's distance from the button's left")
  assertEqual(row.layoutRect.height, Layout.TOUCH_TARGET_SIZE, "The button's height")

  row:setLayoutRule("sizing", {horizontal = Layout.fixed(200), vertical = row.layoutRules.sizing.vertical})
  row:layOut()
  local widenedTitleX = positionIn(row.title, row)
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
  local titleX = positionIn(row.title, row)

  assert(row.layoutRect.width > MenuItem.WIDTH, "The row should be wider than the list's " .. MenuItem.WIDTH)
  assertEqual(row.layoutRect.width, titleX + row.title.layoutRect.width + 18, "The row's width, its title and the room right of it")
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
