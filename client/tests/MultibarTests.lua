local consts = require("common.engine.consts")
local IdleMatchTestingUtils = require("client.tests.IdleMatchTestingUtils")
local MatchDrawingTestingUtils = require("client.tests.MatchDrawingTestingUtils")
local Layout = require("client.src.ui.Layout")
local ui = require("client.src.ui")

local FRAME_COUNT = 300

local function testStopTimeShowsAtItsLength()
  local heights = ui.MultibarElement.getHeights(FRAME_COUNT, 60, 90, 45)
  assert(heights.stop == 60 / FRAME_COUNT and heights.preStop == 45 / FRAME_COUNT, "stop time doesn't show at its length")
  assert(heights.shake == 0, "shake time shows although stop time lasts longer")
  assert(heights.leftoverSeconds == 0, "stop time that fits is left over")
end

testStopTimeShowsAtItsLength()

local function testOnlyShakeTimeShowsWhenItLastsLonger()
  local heights = ui.MultibarElement.getHeights(FRAME_COUNT, 30, 90, 45)
  assert(heights.shake == 90 / FRAME_COUNT and heights.stop == 0 and heights.preStop == 0)
end

testOnlyShakeTimeShowsWhenItLastsLonger()

local function testStopTimeThatDoesNotFitIsLeftOver()
  local heights = ui.MultibarElement.getHeights(FRAME_COUNT, 250, 0, 200)
  assert(math.abs(heights.stop + heights.preStop - 1) < 1e-9, "the bars don't end at the top")
  assert(math.abs(heights.leftoverSeconds - (450 - FRAME_COUNT) / consts.FRAMES_PER_SECOND) < 1e-9, "left over " .. heights.leftoverSeconds)
end

testStopTimeThatDoesNotFitIsLeftOver()

local function testTheNumberIsInTheMiddleOfTheBarsAndFitsThemHoweverLongItIs()
  local match = IdleMatchTestingUtils.createIdleMatch(2)
  for _, stack in ipairs(match.stacks) do
    local multibar = ui.MultibarElement({stack = stack})
    local canvas = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)}})
    canvas:addChild(multibar)
    local barsCenterX, barsWidth = multibar:getBarsCenter()
    for _, seconds in ipairs({1, 11, 106}) do
      stack.engine.stop_time = stack.multiBarFrameCount + seconds * consts.FRAMES_PER_SECOND
      local label = MatchDrawingTestingUtils.getShownLabels(canvas)[1]
      local area = MatchDrawingTestingUtils.getScreenArea(label)
      assert(tonumber(label.shownText) == seconds, "the number of " .. seconds .. " seconds is " .. label.shownText)
      assert(math.abs((area.left + area.right) / 2 - barsCenterX) <= 0.5, label.shownText .. " is off the middle of the bars at " .. barsCenterX)
      assert(area.right - area.left <= barsWidth and not label.isCut, label.shownText .. " doesn't fit")
    end
  end
  match:deinit()
end

testTheNumberIsInTheMiddleOfTheBarsAndFitsThemHoweverLongItIs()
