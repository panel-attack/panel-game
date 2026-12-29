local Carousel = require("client.src.ui.Carousel")
local UiElement = require("client.src.ui.UIElement")

-- canvas pixels a drag covers to spin the carousel by one passenger
local PIXELS_PER_PASSENGER = 40

---@param count integer
---@return table carousel a carousel of count passengers showing the first
local function createCarousel(count)
  local passengers = {}
  for i = 1, count do
    passengers[i] = {id = "passenger" .. i, uiElement = UiElement({})}
  end
  return Carousel({passengers = passengers})
end

-- Drags the carousel sideways from a touch at x 100 and returns the passenger it ends on
---@param carousel table
---@param pixels number canvas pixels, negative to the left
---@return integer selectedId
local function dragBy(carousel, pixels)
  carousel:onTouch(100, 0)
  carousel:onDrag(100 + pixels, 0)
  carousel:onRelease(100 + pixels, 0)
  return carousel.selectedId
end

local function testADragToTheRightSpinsOnePassengerForEachStepOfPixels()
  local carousel = createCarousel(7)

  assert(dragBy(carousel, PIXELS_PER_PASSENGER - 1) == 1, "short of a step the carousel stays")
  assert(dragBy(carousel, PIXELS_PER_PASSENGER) == 2, "one step to the right is the next passenger")
  assert(dragBy(carousel, 2 * PIXELS_PER_PASSENGER) == 4, "two steps to the right are two passengers on")
end

local function testADragToTheLeftSpinsAsFarAsTheSameDragToTheRight()
  local carousel = createCarousel(7)

  local selectedId = dragBy(carousel, -(PIXELS_PER_PASSENGER - 1))
  assert(selectedId == 1, "short of a step the carousel stays, got passenger " .. selectedId)
  selectedId = dragBy(carousel, -PIXELS_PER_PASSENGER)
  assert(selectedId == 7, "one step to the left wraps to the last passenger, got passenger " .. selectedId)
  selectedId = dragBy(carousel, -2 * PIXELS_PER_PASSENGER)
  assert(selectedId == 5, "two steps to the left are two passengers back, got passenger " .. selectedId)
end

testADragToTheRightSpinsOnePassengerForEachStepOfPixels()
testADragToTheLeftSpinsAsFarAsTheSameDragToTheRight()
