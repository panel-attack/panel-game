local MenuSlider = require("client.src.ui.MenuSlider")
local SliderMenuItem = require("client.src.ui.SliderMenuItem")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual

-- Returns a laid out slider row titled Master Volume, at the value out of 0 to 100
---@param value number
---@return SliderMenuItem
local function layOutVolumeRow(value)
  local row = SliderMenuItem({title = "Master Volume", translate = false, slider = MenuSlider({min = 0, max = 100, value = value})})
  row:layOut()
  return row
end

-- A slider row is a row of the new menu with its title at its left, and at its right its amount and then its track, 130 wide,
-- its track's right edge at the row's padding, where the other rows' switches and pickers end
local function aSliderRowHasItsAmountThenItsTrackRight()
  local row = layOutVolumeRow(50)
  local slider = row.slider --[[@as MenuSlider]]
  local barX, barY = slider.bar:getPositionRelativeToElement(row)
  local amountX = slider.amount:getPositionRelativeToElement(row)

  assertEqual(row.layoutRect.height, 44, "The row's height")
  assertEqual(row.title:getPositionRelativeToElement(row), 20, "The title's distance from the row's left")
  assertEqual(slider.bar.layoutRect.width, 130, "The track's width")
  assertEqual(slider.bar.layoutRect.height, 10, "The track's height")
  -- the layout lays every edge on an even point, so an odd distance is a point off
  local barRightFromRowRight = row.layoutRect.width - (barX + 130)
  assert(math.abs(barRightFromRowRight - 20) <= 1, "The track's right edge should be 20 from the row's, it is " ..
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
  assert(math.abs(slider.fill:getFilledWidth() - 65) <= 1, "Half a track should be filled at 50, " ..
         slider.fill:getFilledWidth() .. " is")

  slider:setValue(100)
  row:layOut()
  assertEqual(slider.fill:getFilledWidth(), 130, "The fill at the most")
  assertEqual(slider.amount.text, "100", "The amount at the most")

  slider:setValue(0)
  row:layOut()
  assertEqual(slider.fill:getFilledWidth(), 0, "The fill at the least")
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

-- A touch on the knob at the track's right end, which reaches past the track, is on the slider, as one a little over or under is
local function aTouchOnTheKnobPastTheTracksEndIsOnTheSlider()
  local row = layOutVolumeRow(100)
  local slider = row.slider --[[@as MenuSlider]]
  local barX, barY = slider.bar:getScreenPos()
  assert(slider:inBounds(barX + 130 + 8, barY + 5), "the knob's right half is touched")
  assert(slider:inBounds(barX + 65, barY + 5 - 20), "the track is touched from a little over it")
  assert(not slider:inBounds(barX - 120, barY + 5), "the row's title is not")
end

-- The amount is written in the subtitle color, and in the normal text color while the selection is on the row
local function theAmountBrightensWhileTheRowIsSelected()
  local row = layOutVolumeRow(50)
  local slider = row.slider --[[@as MenuSlider]]
  assertEqual(slider.amount.textColor, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.SUBTITLE), "The amount's color off the selection")

  row:setSelected(true)

  assertEqual(slider.amount.textColor, Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), "The amount's color on the selection")
end


-- On a row too narrow for the title, the amount and a full track, the track gives up room first, down to 72 wide, so the title
-- shrinks less, and the fill and a touch follow the narrower track
local function aNarrowRowShrinksTheTrackBeforeTheTitle()
  local row = SliderMenuItem({title = "Master Volume", translate = false, slider = MenuSlider({min = 0, max = 100, value = 100})})
  row:setFixedSize(300, 44)
  row:layOut()
  local slider = row.slider --[[@as MenuSlider]]
  local barWidth = slider.bar.layoutRect.width
  assert(barWidth < 130 and barWidth >= 72, "the track should be between 72 and 130 wide, it is " .. barWidth)
  assertEqual(slider.fill:getFilledWidth(), barWidth, "The fill of a full track, the track's width")
  local barX = slider.bar:getScreenPos()
  slider:setValue(slider:getValueForPos(barX + barWidth / 2))
  assertEqual(slider.value, 50, "The value at the middle of the narrower track")
end

aSliderRowHasItsAmountThenItsTrackRight()
aSlidersFillReachesItsValue()
aTouchOnTheTrackSetsItsValue()
aTouchOnTheKnobPastTheTracksEndIsOnTheSlider()
theAmountBrightensWhileTheRowIsSelected()
aNarrowRowShrinksTheTrackBeforeTheTitle()
