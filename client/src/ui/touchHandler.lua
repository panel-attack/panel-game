local input = require("client.src.inputManager")
local InputSource = require("client.src.input.InputSource")
local inputFieldManager = require("client.src.ui.inputFieldManager")

-- canvas pixels a touch moves before it becomes a drag for an element that doesn't take drags itself
local DRAG_THRESHOLD = 8

-- The touch router: the only place that decides what the mouse or a finger is over and which element gets each event.
-- It hit-tests the elements' layout rects in the game's ui tree, sends every event to the element under the touch and on
-- up through its parents until one handles it, decides a scroll against a tap, scrolls the elements that clip, and sets
-- the touched element's pressed state.
-- A touch released inside the element it landed on activates that element, the same action a select on it runs. An
-- element with an activate action has the touch to itself: its parents get none of the touch's events.
-- A player whose input device is touch is who touches: a tap comes from their input source, and their grid cursor moves
-- to what they touch. While no player's is, a tap comes from the any-player source.
local touchHandler = {
  ---@type UiElement? the element the touch landed on
  touchedElement = nil,
  ---@type UiElement? the element taking the drags and the release: the touched element if it takes drags, or else the
  --- closest of its parents that does once the touch moved past the threshold
  draggingElement = nil,
  ---@type UiElement? the element the touch scrolls, once it moved past the threshold with an element that can scroll
  --- closer to the touched element than any that takes drags
  scrollingElement = nil,
  -- where the scrolling element was scrolled to when the touch started scrolling it
  scrollStartX = 0,
  scrollStartY = 0,
  touchX = 0,
  touchY = 0,
  holdTimer = 0,
  draggedThisFrame = false,
}

-- canvas pixels one notch of the mouse wheel scrolls
touchHandler.WHEEL_SCROLL_STEP = 40

-- Returns whether the element clips content that reaches past it
---@param element UiElement
---@return boolean
local function canScroll(element)
  if not element.layoutRules.clip then
    return false
  end
  local maxX, maxY = element:getMaxScroll()
  return maxX > 0 or maxY > 0
end

-- Returns whether a touch that moved this far scrolls the element: past the drag threshold along an axis the element
-- has content to scroll on
---@param element UiElement
---@param movedX number canvas pixels the touch moved sideways, in either direction
---@param movedY number canvas pixels the touch moved up or down
---@return boolean
local function scrollsWithMovement(element, movedX, movedY)
  local maxX, maxY = element:getMaxScroll()
  return maxX > 0 and movedX >= DRAG_THRESHOLD or maxY > 0 and movedY >= DRAG_THRESHOLD
end

-- Returns whether the element handles any touch event or the mouse wheel, itself or by scrolling
---@param element UiElement
---@return boolean
local function takesTouch(element)
  local handler = element.activate or element.onTouch or element.onDrag or element.onRelease or element.onHold or element.onScroll
  return handler ~= nil or canScroll(element)
end

-- Returns whether the element can still be touched: it is in the game's ui tree, and it and all its parents are visible
-- and enabled. A scene that leaves the screen during a touch takes the touched element out of reach.
---@param element UiElement
---@return boolean
local function canStillBeTouched(element)
  while element.parent do
    if not element.isVisible or not element.isEnabled then
      return false
    end
    element = element.parent
  end
  return element == GAME.uiRoot and element.isVisible and element.isEnabled
end

local hitTest

-- Returns the topmost of the element's floating children under the point that takes touches, or one inside them
---@param element UiElement
---@param x number
---@param y number
---@return UiElement?
local function hitTestFloatingChildren(element, x, y)
  for i = #element.children, 1, -1 do
    local child = element.children[i]
    local hit = child.layoutRules.floating ~= nil and hitTest(child, x, y)
    if hit then
      return hit
    end
  end
end

-- Returns the topmost of the children in the element's flow under the point that takes touches, or one inside them
---@param element UiElement
---@param x number
---@param y number
---@return UiElement?
local function hitTestFlowChildren(element, x, y)
  for i = #element.children, 1, -1 do
    local child = element.children[i]
    local hit = child.layoutRules.floating == nil and hitTest(child, x, y)
    if hit then
      return hit
    end
  end
end

-- Returns the topmost of the element's children under the point that takes touches, or one inside them
---@param element UiElement
---@param x number
---@param y number
---@return UiElement?
local function hitTestChildren(element, x, y)
  for i = #element.children, 1, -1 do
    local hit = hitTest(element.children[i], x, y)
    if hit then
      return hit
    end
  end
end

-- Returns the topmost visible, enabled element in the tree under the point that takes touches.
-- It hits what is drawn there: a child is hit outside its parent's rect too, unless the parent clips and the child is
-- in its flow, and a clipping parent's floating children are over the ones in its flow.
---@param element UiElement
---@param x number
---@param y number
---@return UiElement?
function hitTest(element, x, y)
  if not element.isVisible or not element.isEnabled then
    return nil
  end
  local isInside = element:inBounds(x, y)
  local hit
  if element.layoutRules.clip then
    hit = hitTestFloatingChildren(element, x, y) or (isInside and hitTestFlowChildren(element, x, y) or nil)
  else
    hit = hitTestChildren(element, x, y)
  end
  if hit then
    return hit
  end
  if isInside and takesTouch(element) then
    return element
  end
end

-- Returns the element under the point in the game's ui tree, which the scene on screen is part of
---@param x number
---@param y number
---@return UiElement?
local function elementAt(x, y)
  return hitTest(GAME.uiRoot, x, y)
end

-- Returns the element or the closest of its parents that has the handler, looking no further up than an element with
-- an activate action, and that handler
---@param element UiElement?
---@param handler string
---@return UiElement?
---@return function?
local function handlerOf(element, handler)
  while element and not element[handler] do
    if element.activate then
      return nil
    end
    element = element.parent
  end
  return element, element and element[handler]
end

---@return InputSource # the source of the player whose input device is touch, or else the any-player source
local function getTouchInputSource()
  local player = input.getTouchInputConfiguration().player
  return player and player.inputSource or InputSource.anyPlayer
end

-- Tells every parent of the element that keeps a selection among its children which of them the touch is in
---@param element UiElement
local function selectTouchedChild(element)
  local child = element
  local parent = element.parent
  while parent do
    if parent.selectChild then
      parent:selectChild(child)
    end
    child = parent
    parent = parent.parent
  end
end

-- Gives the presses to every part of a screen the touch or the wheel is in, the outermost first, see UIElement.focusesOnTouch
---@param element UiElement
local function givePressesToTouchedParts(element)
  local parts = {}
  while element do
    if element.focusesOnTouch then
      table.insert(parts, 1, element)
    end
    element = element.parent
  end
  for _, part in ipairs(parts) do
    part:takePresses()
  end
end

-- Hands the touch over, once it moved far enough, to the closest of the touched element and its parents that takes drags
-- or scrolls the way the touch moved, so the touched element is no longer pressed
---@param touched UiElement
---@param x number
---@param y number
local function startDrag(touched, x, y)
  local movedX = math.abs(x - touchHandler.touchX)
  local movedY = math.abs(y - touchHandler.touchY)
  if movedX < DRAG_THRESHOLD and movedY < DRAG_THRESHOLD then
    return
  end
  local element = touched
  while element and not element.onDrag and not scrollsWithMovement(element, movedX, movedY) do
    element = element.parent
  end
  if not element then
    return
  end
  touched:setPressed(false)
  if element.onDrag then
    touchHandler.draggingElement = element
    local onTouch = element.onTouch
    if onTouch and element ~= handlerOf(touched, "onTouch") then
      onTouch(element, touchHandler.touchX, touchHandler.touchY)
    end
  else
    touchHandler.scrollingElement = element
    touchHandler.scrollStartX = element.scrollX
    touchHandler.scrollStartY = element.scrollY
  end
end

-- Scrolls the scrolling element by how far the touch moved since it landed
---@param scrollingElement UiElement
---@param x number
---@param y number
local function scrollWithTouch(scrollingElement, x, y)
  local handler = touchHandler
  scrollingElement:setScroll(handler.scrollStartX + x - handler.touchX, handler.scrollStartY + y - handler.touchY)
end

-- Ends the typing into a field when the touch is off it and what belongs to it, which closes a phone's keyboard
---@param element UiElement? the element touched
local function stopTypingOff(element)
  local field = inputFieldManager.selectedInputField
  if field and not field:isTypedIntoTouching(element) then
    field:stopEditing()
  end
end

-- Starts a touch on the element under the point, giving the presses to the parts of the screen it is in, ignoring any other
-- finger while one is down
---@param x number
---@param y number
function touchHandler:touch(x, y)
  if self.touchedElement then
    return
  end
  local element = elementAt(x, y)
  stopTypingOff(element)
  if not element then
    return
  end
  self.touchedElement = element
  self.touchX = x
  self.touchY = y
  if element.onDrag then
    self.draggingElement = element
  end
  element:setPressed(true)
  selectTouchedChild(element)
  givePressesToTouchedParts(element)
  local handler, onTouch = handlerOf(element, "onTouch")
  if onTouch then
    onTouch(handler, x, y)
  end
end

-- Returns whether a finger or the mouse is down on the element or anything in it, which must stay in the ui tree for the drag, scroll or
-- tap to finish
---@param element UiElement
---@return boolean
function touchHandler:isTouching(element)
  local touched = self.touchedElement
  while touched and touched ~= element do
    touched = touched.parent
  end
  return touched ~= nil
end

-- Moves the touch: the element taking drags gets it, and a touch that moved far enough becomes a drag of a parent that
-- takes drags, or scrolls an element that can scroll. Nothing moves once the touched element can no longer be touched.
---@param x number
---@param y number
function touchHandler:drag(x, y)
  if not self.touchedElement or not canStillBeTouched(self.touchedElement) then
    return
  end
  self.draggedThisFrame = true
  if not self.draggingElement and not self.scrollingElement then
    startDrag(self.touchedElement, x, y)
  end
  local draggingElement, scrollingElement = self.draggingElement, self.scrollingElement
  local onDrag = draggingElement and draggingElement.onDrag
  if onDrag then
    onDrag(draggingElement, x, y)
  elseif scrollingElement then
    scrollWithTouch(scrollingElement, x, y)
  end
end

-- Ends the touch on the element dragging it, or else on the touched element or the closest of its parents that takes
-- releases, and activates the touched element if the touch ends inside it; a touch that scrolled ends with the scroll
-- and releases and activates nothing, and neither does a touch on an element that can no longer be touched
---@param x number
---@param y number
function touchHandler:release(x, y)
  local touched = self.touchedElement
  if not touched then
    return
  end
  local handler, onRelease
  local isTap = false
  if canStillBeTouched(touched) then
    local scrollingElement = self.scrollingElement
    if scrollingElement then
      scrollWithTouch(scrollingElement, x, y)
    else
      handler, onRelease = handlerOf(self.draggingElement or touched, "onRelease")
      -- a touch a parent took over as a drag is no tap on the element it landed on
      isTap = (not self.draggingElement or self.draggingElement == touched) and touched:inBounds(x, y)
    end
  end
  local secondsHeld = self.holdTimer
  touched:setPressed(false)
  self.touchedElement = nil
  self.draggingElement = nil
  self.scrollingElement = nil
  self.holdTimer = 0
  self.draggedThisFrame = false
  if onRelease then
    onRelease(handler, x, y, secondsHeld)
  end
  -- the release handler may have taken the element off the screen
  local activate = touched.activate
  if isTap and activate and canStillBeTouched(touched) then
    activate(touched, getTouchInputSource(), secondsHeld)
  end
end

-- Gives the presses to the parts of the screen under the mouse, and a mouse wheel movement to the closest element that takes it
-- or can scroll, from the one under the mouse up through its parents. One that takes it gets the movement in wheel notches; one that only scrolls is scrolled, a
-- positive y moving the content down to show what is above
---@param x number
---@param y number
---@param dx number
---@param dy number
function touchHandler:scroll(x, y, dx, dy)
  local element = elementAt(x, y)
  if element then
    givePressesToTouchedParts(element)
  end
  while element and not element.onScroll and not canScroll(element) do
    element = element.parent
  end
  if not element then
    return
  end
  local onScroll = element.onScroll
  if onScroll then
    onScroll(element, dx, dy)
  else
    element:scrollBy(dx * touchHandler.WHEEL_SCROLL_STEP, dy * touchHandler.WHEEL_SCROLL_STEP)
  end
end

-- Counts how long a touch that isn't moving has been held on the element under it, telling the element that takes holds
---@param dt number
function touchHandler:update(dt)
  local touched = self.touchedElement
  if not touched or self.scrollingElement or self.draggingElement and self.draggingElement ~= touched then
    return
  end
  if self.draggedThisFrame then
    self.draggedThisFrame = false
    return
  end
  local handler, onHold = handlerOf(touched, "onHold")
  if onHold and canStillBeTouched(touched) and touched:inBounds(input.mouse.x, input.mouse.y) then
    self.holdTimer = self.holdTimer + dt
    onHold(handler, self.holdTimer)
  end
end

return touchHandler
