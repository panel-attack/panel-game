local MenuSwitch = require("client.src.ui.MenuSwitch")
local SwitchMenuItem = require("client.src.ui.SwitchMenuItem")
local InputSource = require("client.src.input.InputSource")
local Layout = require("client.src.ui.Layout")
local touchHandler = require("client.src.ui.touchHandler")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual

-- Returns a laid out switch row titled Show FPS, off
---@return SwitchMenuItem
local function layOutShowFpsRow()
  local row = SwitchMenuItem({title = "Show FPS", translate = false, switch = MenuSwitch({startValue = false})})
  row:layOut()
  return row
end

-- A switch row is a row of the new menu with its title at its left and its switch, 52 by 28, at its right
local function aSwitchRowHasItsTitleLeftAndItsSwitchRight()
  local row = layOutShowFpsRow()
  local switch = row.switch
  local switchX, switchY = switch:getPositionRelativeToElement(row)

  assertEqual(row.layoutRect.height, 44, "The row's height")
  assertEqual(row.title.fontName, "strong", "The title's font")
  assertEqual(row.title:getPositionRelativeToElement(row), 20, "The title's distance from the row's left")
  assertEqual(switch.layoutRect.width, 52, "The switch's width")
  assertEqual(switch.layoutRect.height, 28, "The switch's height")
  assertEqual(switchX + 52, row.layoutRect.width - 20, "The switch's right edge in the row")
  assertEqual(switchY, 8, "The switch's distance from the row's top")
end

-- A switch is drawn in its on state while it is on, and a select or a tap flips it
local function aSwitchIsInItsOnStateWhileOn()
  local switch = MenuSwitch({startValue = false})
  assertEqual(switch:getCurrentDrawState(), "default", "The state of a switch that is off")

  switch:activate(InputSource.anyPlayer)

  assertEqual(switch.value, true, "The value after a select")
  assertEqual(switch:getCurrentDrawState(), "on", "The state of a switch that is on")
end

-- A switch a touch holds down is in the pressed state of its value
local function aSwitchIsPressedWhileATouchHoldsIt()
  local switch = MenuSwitch({startValue = false})
  switch:setPressed(true)
  assertEqual(switch:getCurrentDrawState(), "pressed", "The state of a held switch that is off")

  switch:setValue(true)

  assertEqual(switch:getCurrentDrawState(), "onPressed", "The state of a held switch that is on")
  switch:setPressed(false)
  assertEqual(switch:getCurrentDrawState(), "on", "The state of a switch that is on, let go")
end

-- Runs the test with a laid out switch row on top of everything, taking it away and letting go of the touch afterwards
---@param test fun(row: SwitchMenuItem)
local function withShowFpsRowPlaced(test)
  local row = layOutShowFpsRow()
  row:setLayoutRule("floating", Layout.floatAt("leftTop", 0, 0))
  GAME.uiRoot:addChild(row)
  GAME.uiRoot:layOut()
  local ok, err = pcall(test, row)
  touchHandler:release(-1, -1)
  row:detach()
  if not ok then
    error(err, 0)
  end
end

-- Turns the row's switch off, taps the point and returns whether the switch is on
---@param row SwitchMenuItem
---@param x number
---@param y number
---@return boolean
local function tapTurnsSwitchOn(row, x, y)
  row.switch:setValue(false)
  touchHandler:touch(x, y)
  touchHandler:release(x, y)
  return row.switch.value
end

-- A tap anywhere on a switch row flips its switch, as a select on the row does: on the switch, above or below it, where a finger
-- lands on a row a touch target high, and on the title
local function aTapAnywhereOnASwitchRowFlipsIt()
  withShowFpsRowPlaced(function(row)
    local switchX, switchY = row.switch:getScreenPos()
    local _, rowY = row:getScreenPos()
    local rowBottom = rowY + row.layoutRect.height
    assert(rowY + 2 < switchY and rowBottom - 2 > switchY + row.switch.layoutRect.height, "the switch should be lower than its row")
    local titleX, titleY = row.title:getScreenPos()

    assert(tapTurnsSwitchOn(row, switchX + 4, switchY + 4), "the tap on the switch should flip it on")
    assert(tapTurnsSwitchOn(row, switchX + 4, rowY + 2), "the tap above the switch in its row should flip it on")
    assert(tapTurnsSwitchOn(row, switchX + 4, rowBottom - 2), "the tap below the switch in its row should flip it on")
    assert(tapTurnsSwitchOn(row, titleX + 2, titleY + 2), "the tap on the row's title should flip it on")
  end)
end

aSwitchRowHasItsTitleLeftAndItsSwitchRight()
aTapAnywhereOnASwitchRowFlipsIt()
aSwitchIsInItsOnStateWhileOn()
aSwitchIsPressedWhileATouchHoldsIt()
