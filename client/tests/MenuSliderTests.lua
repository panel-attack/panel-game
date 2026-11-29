local MenuSlider = require("client.src.ui.MenuSlider")
local SliderMenuItem = require("client.src.ui.SliderMenuItem")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual
local positionIn = TestUtils.positionIn

-- Returns a laid out slider row titled Master Volume, at the value out of 0 to 100
---@param value number
---@return SliderMenuItem
local function layOutVolumeRow(value)
  local row = SliderMenuItem({title = "Master Volume", translate = false, slider = MenuSlider({min = 0, max = 100, value = value})})
  row:layOut()
  return row
end

-- A slider row is a row of the new menu with its title at its left, and at its right its amount and then its track, 130 wide,
-- 15 in from the row's padding so the knob at the end of a full track stays inside the row
local function aSliderRowHasItsAmountThenItsTrackRight()
  local row = layOutVolumeRow(50)
  local slider = row.slider --[[@as MenuSlider]]
  local barX, barY = positionIn(slider.bar, row)
  local amountX = positionIn(slider.amount, row)

  assertEqual(row.layoutRect.height, 44, "The row's height")
  assertEqual(positionIn(row.title, row), 22, "The title's distance from the row's left")
  assertEqual(slider.bar.layoutRect.width, 130, "The track's width")
  assertEqual(slider.bar.layoutRect.height, 10, "The track's height")
  -- the layout lays every edge on an even point, so an odd distance is a point off
  local barRightFromRowRight = row.layoutRect.width - (barX + 130)
  assert(math.abs(barRightFromRowRight - (18 + 15)) <= 1, "The track's right edge should be 33 from the row's, it is " ..
         barRightFromRowRight)
  assert(math.abs(barY + 5 - 22) <= 1, "The track's middle should be at the row's, 22 from its top, it is " .. barY + 5)
  assertEqual(slider.amount.fontName, "strong", "The amount's font")
  assertEqual(slider.amount.fontSize, 18, "The amount's font size")
  assertEqual(slider.amount.text, "50", "The amount's text")
  assertEqual(amountX + slider.amount.layoutRect.width + 18, barX, "The amount's right edge plus the gap before the track")
end

-- The track is filled from its left to the value, and the amount says it
local function aSlidersFillReachesItsValue()
  local row = layOutVolumeRow(50)
  local slider = row.slider --[[@as MenuSlider]]
  assert(math.abs(slider.fill.layoutRect.width - 65) <= 1, "Half a track should be filled at 50, " ..
         slider.fill.layoutRect.width .. " is")

  slider:setValue(100)
  row:layOut()
  assertEqual(slider.fill.layoutRect.width, 130, "The fill at the most")
  assertEqual(slider.amount.text, "100", "The amount at the most")

  slider:setValue(0)
  row:layOut()
  assertEqual(slider.fill.layoutRect.width, 0, "The fill at the least")
end

-- A touch or a drag sets the value of the point of the track it is at
local function aTouchOnTheTrackSetsItsValue()
  local row = layOutVolumeRow(50)
  local slider = row.slider --[[@as MenuSlider]]
  local barX = slider.bar:getScreenPos()

  assertEqual(slider:getValueForPos(barX), 0, "The value at the track's left")
  assertEqual(slider:getValueForPos(barX + 130), 100, "The value at the track's right")
  assertEqual(slider:getValueForPos(barX + 65), 50, "The value at the track's middle")
  assertEqual(slider:getValueForPos(barX - 40), 0, "The value left of the track")
end

-- The amount is written in the subtitle color, and in the normal text color while the selection is on the row
local function theAmountBrightensWhileTheRowIsSelected()
  local row = layOutVolumeRow(50)
  local slider = row.slider --[[@as MenuSlider]]
  assertEqual(slider.amount.textColor, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.SUBTITLE), "The amount's color off the selection")

  row:setSelected(true)

  assertEqual(slider.amount.textColor, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), "The amount's color on the selection")
end

aSliderRowHasItsAmountThenItsTrackRight()
aSlidersFillReachesItsValue()
aTouchOnTheTrackSetsItsValue()
theAmountBrightensWhileTheRowIsSelected()
