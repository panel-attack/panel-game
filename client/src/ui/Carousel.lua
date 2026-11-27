local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local tableUtils = require("common.lib.tableUtils")
local DebugSettings = require("client.src.debug.DebugSettings")
local UIKeyPress = require("client.src.input.UIKeyPress")

local function calculateFontSize(height)
  return math.floor(height / 2) + 1
end

-- Adds the passenger's element to the carousel, hidden, floating on it so the passengers overlap
---@param carousel table the Carousel
---@param uiElement UiElement
local function board(carousel, uiElement)
  -- passengers overlap at the carousel's top left unless they float somewhere else
  if not uiElement.layoutRules.floating then
    uiElement:setLayoutRule("floating", Layout.floatAt("leftTop"))
  end
  carousel:addChild(uiElement)
  uiElement:setVisibility(false)
end

-- A carousel with arrow touch buttons that allows to spin a selection of elements around in both directions
-- This is an "abstract" class, classes should inherit this and overwrite createPassenger and drawPassenger
local Carousel = class(function(carousel, options)
  carousel:setFocusable(true)

  if options.passengers == nil then
    carousel.passengers = {}
  else
    carousel.passengers = options.passengers
    for i, passenger in ipairs(carousel.passengers) do
      board(carousel, passenger.uiElement)
    end
  end
  carousel.selectedId = nil
  if options.selectedId then
    carousel.selectedId = options.selectedId
  else
    carousel.selectedId = 1
  end

  if carousel.passengers[carousel.selectedId] then
    carousel.passengers[carousel.selectedId].uiElement:setVisibility(true)
  end

  carousel.initialTouchX = 0
  carousel.initialTouchY = 0
  carousel.swiping = false

  carousel.TYPE = "Carousel"
end, UiElement)

function Carousel:createPassenger(id, uiElement)
  error("Each specific carousel needs to implement its own passenger")
  -- passengers are expected to have an id property with a unique identifier
  -- passengers are expected to have a uiElement property for being drawn
end

function Carousel.addPassenger(self, passenger)
  self.passengers[#self.passengers + 1] = passenger
  board(self, passenger.uiElement)
end

function Carousel.removeSelectedPassenger(self)
  local passenger = self:getSelectedPassenger()
  table.remove(self.passengers, passenger)
  -- selectedId may be out of bounds now
  self.selectedId = wrap(1, self.selectedId, #self.passengers)
end

function Carousel.moveToNextPassenger(self, directionSign)
  self:playMoveSfx()
  self.passengers[self.selectedId].uiElement:setVisibility(false)
  self.selectedId = wrap(1, self.selectedId + directionSign, #self.passengers)
  self.passengers[self.selectedId].uiElement:setVisibility(true)
  self:onPassengerUpdate(self.passengers[self.selectedId])
end

function Carousel.getSelectedPassenger(self)
  return self.passengers[self.selectedId]
end

-- Returns the passenger with the id, nil if the carousel has none
---@param passengerId string
---@return table?
function Carousel:getPassengerById(passengerId)
  return tableUtils.first(self.passengers, function(passenger) return passenger.id == passengerId end)
end

function Carousel.setPassengerById(self, passengerId)
  local passenger = self:getPassengerById(passengerId)
  if passenger then
    self:setPassengerByIndex(tableUtils.indexOf(self.passengers, passenger))
  end
end

function Carousel.setPassengerByIndex(self, index)
  self.passengers[self.selectedId].uiElement:setVisibility(false)
  self.selectedId = index
  self.passengers[index].uiElement:setVisibility(true)
  self:onPassengerUpdate(self.passengers[self.selectedId])
end

function Carousel:drawSelf()
  if DebugSettings.showUIElementBorders() then
    GraphicsUtil.drawRectangle("line", 0, 0, self.layoutRect.width, self.layoutRect.height)
  end
end

function Carousel:onPassengerUpdate(selectedPassenger)
  if self.onPassengerUpdateCallback then
    self:onPassengerUpdateCallback(selectedPassenger)
  end
end

-- this should/may be overwritten by the parent
function Carousel:onSelect()
  if self.onSelectCallback then
    self.onSelectCallback()
  end
end

-- this should/may be overwritten by the parent
function Carousel:onBack()
  if self.onBackCallback then
    self.onBackCallback()
  end
end

-- the parent makes sure this is only called while focused
function Carousel:receiveInputsSelf(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.LEFT, 0.25, 0.15) then
    self:moveToNextPassenger(-1)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.RIGHT, 0.25, 0.15) then
    self:moveToNextPassenger(1)
  elseif inputSource:isPressed(UIKeyPress.SELECT) then
    self:playValidationSfx()
    self:onSelect()
    self:yieldFocus(inputSource)
  elseif inputSource:isPressed(UIKeyPress.BACK) then
    self:playCancelSfx()
    self:onBack()
    self:yieldFocus(inputSource)
  end
end

-- TODO: Interpret touch inputs such as swipes
-- probably needs some groundwork in inputManager though
function Carousel:onTouch(x, y)
  self.swiping = true
  self.initialTouchX = x
  self.initialTouchY = y
  self.initialTouchPassenger = self.selectedId
end

function Carousel:onDrag(x, y)
  -- let's say 40 pixels are 1 stage
  local indexOffset = math.floor((x - self.initialTouchX) / 40)
  local direction = math.sign(indexOffset)
  local passengerIndex = self.initialTouchPassenger
  for i = self.initialTouchPassenger, self.initialTouchPassenger + (indexOffset - 1), direction do
    passengerIndex = wrap(1, passengerIndex + direction, #self.passengers)
  end
  if passengerIndex ~= self.selectedId then
    self:setPassengerByIndex(passengerIndex)
  end
end

function Carousel:onRelease(x, y)
  self:onDrag(x, y)
  self.swiping = false
  self.initialTouchX = 0
  self.initialTouchY = 0
  self.initialTouchPassenger = nil
  self:onSelect()
end

return Carousel