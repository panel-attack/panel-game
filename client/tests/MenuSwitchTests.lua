local MenuSwitch = require("client.src.ui.MenuSwitch")
local SwitchMenuItem = require("client.src.ui.SwitchMenuItem")
local InputSource = require("client.src.input.InputSource")
local Layout = require("client.src.ui.Layout")
local touchHandler = require("client.src.ui.touchHandler")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual
local positionIn = TestUtils.positionIn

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
  local switchX, switchY = positionIn(switch, row)

  assertEqual(row.layoutRect.height, 44, "The row's height")
  assertEqual(row.title.fontName, "strong", "The title's font")
  assertEqual(positionIn(row.title, row), 22, "The title's distance from the row's left")
  assertEqual(switch.layoutRect.width, 52, "The switch's width")
  assertEqual(switch.layoutRect.height, 28, "The switch's height")
  assertEqual(switchX + 52, row.layoutRect.width - 22, "The switch's right edge in the row")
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

-- A tap above the switch but inside its row, where a finger lands on a row a touch target high, flips the switch
local function aTapAboveTheSwitchInItsRowFlipsIt()
  local row = layOutShowFpsRow()
  row:setLayoutRule("floating", Layout.floatAt("leftTop", 0, 0))
  GAME.uiRoot:addChild(row)
  local ok, err = pcall(function()
    GAME.uiRoot:layOut()
    local switchX, switchY = row.switch:getScreenPos()
    local _, rowY = row:getScreenPos()
    local x, y = switchX + 4, rowY + 2
    assert(y < switchY, "the tap should land above the switch's own rect")
    touchHandler:touch(x, y)
    touchHandler:release(x, y)
    assert(row.switch.value, "the tap above the switch in its row should flip it on")
  end)
  touchHandler:release(-1, -1)
  row:detach()
  if not ok then
    error(err, 0)
  end
end

aSwitchRowHasItsTitleLeftAndItsSwitchRight()
aTapAboveTheSwitchInItsRowFlipsIt()
aSwitchIsInItsOnStateWhileOn()
aSwitchIsPressedWhileATouchHoldsIt()
