local KeyBindingMenuItem = require("client.src.ui.KeyBindingMenuItem")
local MenuItem = require("client.src.ui.MenuItem")
local InputSource = require("client.src.input.InputSource")
local Layout = require("client.src.ui.Layout")
local touchHandler = require("client.src.ui.touchHandler")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual

-- Returns a laid out key row binding up to the up arrow, counting the times it is run
---@return KeyBindingMenuItem
---@return {count: integer} runs
local function layOutUpRow()
  local runs = {count = 0}
  local row = KeyBindingMenuItem({keyName = "Up", bindingText = "up", onActivate = function()
    runs.count = runs.count + 1
  end})
  row:layOut()
  return row, runs
end

-- A key row is a row of the new menu with the key's name at its left and, in a pill 110 wide and 24 high at its right, the key it
-- is bound to centered in the strong font 15 in the theme's key binding color
local function aKeyRowHasItsNameLeftAndItsBindingInAPillRight()
  local row = layOutUpRow()
  local pillX, pillY = row.pill:getPositionRelativeToElement(row)
  local bindingX = row.bindingLabel:getPositionRelativeToElement(row)

  assertEqual(row.layoutRect.height, Layout.TOUCH_TARGET_SIZE, "The row's height")
  assertEqual(row.title.fontName, "strong", "The title's font")
  assertEqual(row.title.fontSize, MenuItem.TEXT_SIZES.title, "The title's font size")
  assertEqual(row.title:getPositionRelativeToElement(row), 20, "The title's distance from the row's left")
  assertEqual(row.pill.layoutRect.width, 110, "The pill's width")
  assertEqual(row.pill.layoutRect.height, 24, "The pill's height")
  assertEqual(pillX + row.pill.layoutRect.width, row.layoutRect.width - 20, "The pill's right edge in the row")
  assertEqual(pillY, 10, "The pill's distance from the row's top")
  local roomRight = pillX + row.pill.layoutRect.width - (bindingX + row.bindingLabel.layoutRect.width)
  assert(math.abs((bindingX - pillX) - roomRight) <= 2, "The binding should be centered in its pill")
  assertEqual(row.bindingLabel.text, "up", "The binding's text")
  assertEqual(row.bindingLabel.fontName, "strong", "The binding's font")
  assertEqual(row.bindingLabel.fontSize, 15, "The binding's font size")
  assertEqual(row.bindingLabel.textColor, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.KEY_BINDING), "The binding's color")
end

-- While the row waits for its key, its pill is in its waiting state and shows __ whatever the binding is set to, and it shows the
-- binding again once the key is bound
local function aKeyRowShowsItIsWaitingUntilItsKeyIsBound()
  local row = layOutUpRow()
  assertEqual(row.pill:getCurrentDrawState(), "default", "The pill's state before the row waits")

  row:setWaitingForKey(true)
  row:setBinding("up")

  assertEqual(row.pill:getCurrentDrawState(), "waiting", "The pill's state while the row waits")
  assertEqual(row.bindingLabel.text, "__", "The binding's text while the row waits")

  row:setBinding("w")
  row:setWaitingForKey(false)

  assertEqual(row.pill:getCurrentDrawState(), "default", "The pill's state once its key is bound")
  assertEqual(row.bindingLabel.text, "w", "The binding's text once its key is bound")
end

-- A select or a tap on the row runs it, as the row takes its presses itself
local function aSelectOnAKeyRowRunsIt()
  local row, runs = layOutUpRow()

  row:activate(InputSource.anyPlayer)

  assertEqual(row:getControl(), nil, "The row's control")
  assertEqual(runs.count, 1, "The times a select ran the row")
end

-- A touch on a key row's title holds the row itself down, as the row takes its touches itself, so the row is in its pressed state
-- until the touch lets go
local function aTouchOnAKeyRowPressesTheRow()
  local row = layOutUpRow()
  row:setLayoutRule("floating", Layout.floatAt("leftTop", 0, 0))
  GAME.uiRoot:addChild(row)
  local ok, err = pcall(function()
    GAME.uiRoot:layOut()
    local titleX, titleY = row.title:getScreenPos()
    touchHandler:touch(titleX + 1, titleY + 1)
    assertEqual(row:getCurrentDrawState(), "pressed", "The state of a key row a touch holds")
    touchHandler:release(titleX + 1, titleY + 1)
    assertEqual(row:getCurrentDrawState(), "default", "The state of the key row let go")
  end)
  touchHandler:release(0, 0)
  row:detach()
  if not ok then
    error(err, 0)
  end
end

-- A key row given a subtitle says under the key's name what else the key does, and is high enough for both
local function aKeyRowWithASubtitleShowsItUnderTheName()
  local row = KeyBindingMenuItem({keyName = "Swap1", subtitle = "swap1_sub", bindingText = "z", onActivate = function() end})
  row:layOut()
  local subtitle = assert(row.subtitle)
  local _, subtitleY = subtitle:getPositionRelativeToElement(row)

  assertEqual(row.title.text, "swap1", "The title's localization key")
  assertEqual(subtitle.text, "swap1_sub", "The subtitle's localization key")
  assertEqual(row.layoutRect.height, subtitleY + subtitle.layoutRect.height + 8, "The row's height, its texts and the room below them")
end

-- Rows of a column bound to keys of short and long names have their pills as wide and as far in, so the pills form one column
local function thePillsOfAColumnOfKeyRowsLineUp()
  local up = KeyBindingMenuItem({keyName = "Up", bindingText = "up", onActivate = function() end})
  local start = KeyBindingMenuItem({keyName = "Start", bindingText = "return", onActivate = function() end})
  up:layOut()
  start:layOut()

  assertEqual(start.pill.layoutRect.width, up.pill.layoutRect.width, "The width of the pill of return beside the one of up")
  assertEqual(start.pill:getPositionRelativeToElement(start), up.pill:getPositionRelativeToElement(up), "The distance of the pill of return from its row's left")
end

aKeyRowHasItsNameLeftAndItsBindingInAPillRight()
aKeyRowWithASubtitleShowsItUnderTheName()
thePillsOfAColumnOfKeyRowsLineUp()
aKeyRowShowsItIsWaitingUntilItsKeyIsBound()
aSelectOnAKeyRowRunsIt()
aTouchOnAKeyRowPressesTheRow()
