local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local DebugSettings = require("client.src.debug.DebugSettings")
local LayoutSolver = require("client.src.ui.LayoutSolver")
local Layout = require("client.src.ui.Layout")
local UIStyle = require("client.src.ui.UIStyle")
local logger = require("common.lib.logger")
local UIKeyPress = require("client.src.input.UIKeyPress")
local InputSource = require("client.src.input.InputSource")

-- the keys of Clay's element declaration, the only rules an element has
local LAYOUT_RULE_KEYS = {
  id = true, sizing = true, padding = true, childGap = true, childAlignment = true, layoutDirection = true, clip = true,
  floating = true, wraps = true,
}

---@class UiElement
---@field isVisible boolean the element's own switch for being drawn, updated and touched; it stays true while a parent is
--- hidden, such as the root of a scene the navigation stack does not draw, so ask isOnScreen whether the element is shown
---@field isEnabled boolean if the element currently takes touches and presses
---@field parent UiElement the element's parent it is getting position relative to via its properties
---@field debugName string? the name layout warnings give the element in place of its type, a scene's name on its root
---@field children UiElement[] the element's children that get positioned relative to it
---@field id integer unique identifier of the element
---@field onTouch function? called when a touch lands on the element, for an element a touch drags or holds
---@field onDrag function? called while the touch on the element moves
---@field onRelease function? called when the touch on the element ends, wherever it ends
---@field onHold function? called each frame a touch stays on the element
---@field onScroll fun(self: UiElement, dx: number, dy: number)? takes the mouse wheel's movement over the element, in
--- notches, in place of scrolling it
---@field touchMargin number? how far past its sides the element is touched too, for one drawn past them or too small for a finger
---@field focusedChild table<InputSource, UiElement> per input source, the next element down its focus chain
---@field focusedFrom table<InputSource, UiElement> per input source that has this element on its focus chain, the element that focused it
---@field focusesOnTouch boolean? true on a part of a screen the presses move between, such as a page's rows, that a touch or the
--- wheel landing in gives the presses to, see UIElement:takePresses
---@field isFocusRoot boolean? true on a scene's root, where every focus chain starts and which so has the focus of a source that has focused nothing
---@field activate (fun(self: UiElement, inputSource: InputSource, secondsHeld: number?))? what a select, a click or a tap on this element does; a click or a tap comes from the touch player's source, or else the any-player source, with how long it was held
---@field back (fun(self: UiElement, inputSource: InputSource))? what a back does while this element is on the input source's focus chain
---@field layoutRect LayoutRect where the last layout placed the element, x and y measured from the parent, and the only size it has
---@field layoutState table the layout solver's working data
---@field layoutDirty boolean true from a change to the element or a child until its tree is next laid out
---@field isBeingLaidOut boolean? true on a root while the layout solver runs on its tree
---@field resizePending boolean true from the element being added until a layout runs its onResize
---@field layoutRules LayoutRules the element's LayoutRules: how it is sized and placed and how it places its children.
--- It is in its parent's flow unless the rules say it floats. The table and the tables in it are never changed, so
--- many elements can share them; setLayoutRule replaces the table with a changed copy.
---@field scrollX number how far the children in the flow are drawn and touched from where the layout placed them, 0 or
--- negative to scroll them left; only an element whose rules clip horizontally scrolls
---@field scrollY number the same vertically, negative to scroll them up
---@field childToScrollIntoView UiElement? the child the next layout scrolls into view, asked for while the layout was out of date
---@field areaToScrollIntoView LayoutRect? the area the next layout scrolls into view, asked for while the layout was out of date
---@field isPressed boolean whether a touch is holding the element down
---@field uiStyle string? set on a class whose elements draw with a UI style file: the file's name without its extension, see UIStyle
---@field loadedUIStyle UIStyle? the element's own UI style, from its first update or layout, whichever is first
---@field scrollCueStyles table<string, UIStyle>? per side of an element that clips, the ScrollCue style drawn there while its
--- content continues past that side, from its first update
---@field [any] any

---@class UiElementOptions
---@field isVisible boolean? if the element is currently visible for rendering (also disables touch interaction)
---@field isEnabled boolean? if the element is currently eligible for touch interaction
---@field layoutRules LayoutRules? the element's own LayoutRules: how it is sized and placed and how it places its children

local uniqueId = 0
local NO_PADDING = {}
-- the states an element is drawn in unless its class has more
local DRAW_STATES = {"default"}
-- the sides an element that clips can have content past, which are the states of its ScrollCue style
local SCROLL_CUE_SIDES = {"top", "bottom", "left", "right"}
-- how far in from its side the cue on a side reaches
local SCROLL_CUE_DEPTH = 36
-- how far past its sides an element that clips along only one axis draws its children along the other, past any screen
local UNCLIPPED_REACH = 10000

-- The base class of every UI element: the layout solver places and sizes it in layoutRect, and it acts on the presses
-- its focus brings it in handlePress, activate and back. The rules every element follows are in docs/Understanding
-- the Codebase.md, under UI elements.
---@class UiElement
---@overload fun(options: UiElementOptions): UiElement
local UIElement = class(
  ---@param self UiElement
  function(self, options)
    self.isVisible = options.isVisible or options.isVisible == nil and true
    self.isEnabled = options.isEnabled or options.isEnabled == nil and true

    self.parent = options.parent
    self.children = options.children or {}

    self.focusedChild = {}
    self.focusedFrom = {}

    self.id = uniqueId
    uniqueId = uniqueId + 1

    self.layoutRules = options.layoutRules or {}
    for key in pairs(self.layoutRules) do
      assert(LAYOUT_RULE_KEYS[key], "no layout rule is called " .. tostring(key))
    end
    self.layoutRect = {x = 0, y = 0, width = 0, height = 0}
    self.layoutState = {}
    self.resizePending = false
    self.scrollX = 0
    self.scrollY = 0
    self:markLayoutDirty()

    self.isPressed = false
  end
)

UIElement.TYPE = "UIElement"

---@param element UiElement
---@return string # the element's type and its ancestors', from the root, a scene's root by the scene's name, and the first text
--- in it, to find it by
local function describeElement(element)
  local types = {}
  local ancestor = element
  while ancestor do
    table.insert(types, 1, ancestor.debugName or ancestor.TYPE or "?")
    ancestor = ancestor.parent
  end
  local description = table.concat(types, " > ")
  local pending = {element}
  while #pending > 0 do
    local next = table.remove(pending, 1)
    if next.shownText and next.shownText ~= "" then
      return description .. " with \"" .. next.shownText .. "\""
    end
    for _, child in ipairs(next.children) do
      pending[#pending + 1] = child
    end
  end
  return description
end

-- Notes that the element's tree needs laying out again, from the element up to its root
function UIElement:markLayoutDirty()
  assert(not self:getRoot().isBeingLaidOut, "the layout changed while it was being laid out")
  local element = self
  while element and not element.layoutDirty do
    element.layoutDirty = true
    element = element.parent
  end
end

-- Adds the child after the element's other children, in its flow unless its rules say it floats. An element is in one tree at
-- a time, so one that has a parent is detached first.
---@param uiElement UiElement
function UIElement:addChild(uiElement)
  if uiElement.parent then
    error(describeElement(uiElement) .. " already has a parent, " .. describeElement(uiElement.parent)
          .. "; detach it before adding it again", 2)
  end
  self.children[#self.children + 1] = uiElement
  uiElement.parent = self
  uiElement.resizePending = true
  uiElement.layoutDirty = false
  uiElement:markLayoutDirty()
end

-- Moves a child to the index in the children, which is its place in the flow
---@param uiElement UiElement
---@param index integer
function UIElement:moveChild(uiElement, index)
  for i, child in ipairs(self.children) do
    if child == uiElement then
      table.remove(self.children, i)
      break
    end
  end
  table.insert(self.children, index, uiElement)
  self:markLayoutDirty()
end

-- Sets one of the element's LayoutRules, by its key in Clay's element declaration, when the value is a different one.
-- The element's rules table is never changed: it is replaced by a copy with the rule set, so the elements sharing the
-- old table, like the ones a layout file's rules were given to, keep theirs. The value is kept, never changed, too.
---@param key string
---@param value any
function UIElement:setLayoutRule(key, value)
  assert(LAYOUT_RULE_KEYS[key], "no layout rule is called " .. tostring(key))
  if self.layoutRules[key] ~= value then
    local rules = shallowcpy(self.layoutRules)
    rules[key] = value
    self.layoutRules = rules
    self:markLayoutDirty()
  end
end

---@param sizing LayoutSizing?
---@param size number
---@return boolean # whether the sizing fixes the size along its axis
local function isFixedAt(sizing, size)
  return sizing ~= nil and sizing.type == "fixed" and sizing.min == size and sizing.max == size
end

-- Gives the element a fixed size, leaving its rules as they are when they already fix it at that size
---@param width number
---@param height number
function UIElement:setFixedSize(width, height)
  local sizing = self.layoutRules.sizing
  if not sizing or not isFixedAt(sizing.horizontal, width) or not isFixedAt(sizing.vertical, height) then
    self:setLayoutRule("sizing", Layout.fixedSize(width, height))
  end
end

-- Sizes the element's width, keeping how its height is sized
---@param horizontal LayoutSizing
function UIElement:setHorizontalSizing(horizontal)
  local sizing = self.layoutRules.sizing
  self:setLayoutRule("sizing", {horizontal = horizontal, vertical = sizing and sizing.vertical})
end

-- Sizes the element's height, keeping how its width is sized
---@param vertical LayoutSizing
function UIElement:setVerticalSizing(vertical)
  local sizing = self.layoutRules.sizing
  self:setLayoutRule("sizing", {horizontal = sizing and sizing.horizontal, vertical = vertical})
end

-- Returns whether the layout gives the element both its width and its height, as its sizing grows along both axes
---@return boolean
function UIElement:hasGrowingSize()
  local sizing = self.layoutRules.sizing
  if not sizing then
    return false
  end
  local horizontal, vertical = sizing.horizontal, sizing.vertical
  if not horizontal or not vertical then
    return false
  end
  return horizontal.type == "grow" and vertical.type == "grow"
end

-- overridable function to define extra behaviour to the element itself on resize
function UIElement:onResize()
end

-- Called by the layout solver with the element's final size, once every rect is placed; runs onResize when the element
-- was added or its size changed, and keeps the scroll of an element that clips within its new content
---@param width number
---@param height number
function UIElement:onLayoutSized(width, height)
  if self.resizePending or width ~= self.sizedWidth or height ~= self.sizedHeight then
    self.sizedWidth, self.sizedHeight = width, height
    self.resizePending = false
    self:resizeScrollCues()
    self:onResize()
  end
  if self.layoutRules.clip then
    local child = self.childToScrollIntoView
    local area = self.areaToScrollIntoView
    if child and child.parent == self then
      self:scrollChildIntoView(child)
    elseif area then
      self:scrollAreaIntoView(area.x, area.y, area.width, area.height)
    else
      self:setScroll(self.scrollX, self.scrollY)
    end
  end
end

---@return UiElement # the element at the top of this element's tree
function UIElement:getRoot()
  local root = self
  while root.parent do
    root = root.parent
  end
  return root
end

-- Clears the dirty marks of the element's tree
---@param element UiElement
local function markLaidOut(element)
  element.layoutDirty = false
  for _, child in ipairs(element.children) do
    markLaidOut(child)
  end
end

local warnedOverflowingNodes = setmetatable({}, {__mode = "k"})

-- Stops a debug build at a flow whose children stick out of it, and warns once about each such flow in a player's build
---@param overflows LayoutOverflow[]
local function reportOverflows(overflows)
  for _, overflow in ipairs(overflows) do
    local what = overflow.floatingChild and ("its floating child " .. describeElement(overflow.floatingChild) .. " is")
                 or "its children are"
    local message = "Layout overflow: " .. describeElement(overflow.node) .. ": " .. what .. " " .. math.ceil(overflow.excess)
                    .. " too " .. (overflow.axis == LayoutSolver.X_AXIS and "wide" or "tall") .. " to fit"
    if DEBUG_ENABLED then
      error(message)
    elseif not warnedOverflowingNodes[overflow.node] then
      warnedOverflowingNodes[overflow.node] = true
      logger.warn(message)
    end
  end
end

-- Loads the UI style files of the shown elements no update has reached, such as one added or shown after its parent's update
---@param element UiElement
local function loadUIStylesOfShown(element)
  if element.isVisible then
    if element.uiStyle and not element.loadedUIStyle then
      element:updateUIStyle(0)
    end
    for _, child in ipairs(element.children) do
      loadUIStylesOfShown(child)
    end
  end
end

-- Lays out the tree under this root if anything in it changed since its last layout, reporting the flows its children
-- don't fit, and leaves every shown element of it ready to be drawn
function UIElement:layOut()
  assert(not self.parent, "only the root of a tree is laid out")
  assert(not self.isBeingLaidOut, "a layout of the tree started while it was being laid out")
  if self.layoutDirty then
    self.isBeingLaidOut = true
    local overflows = LayoutSolver.solve(self)
    self.isBeingLaidOut = false
    reportOverflows(overflows)
    markLaidOut(self)
  end
  loadUIStylesOfShown(self)
end

-- Returns whether the rects of the element's tree are the ones a layout placed for the tree as it is now
---@return boolean
function UIElement:hasCurrentLayout()
  local root = self:getRoot()
  return not root.layoutDirty or root.isBeingLaidOut == true
end

-- Returns how far the element can scroll along each axis: how far the children in its flow and its padding after them
-- reach past its rect along the axes it clips
---@return number maxX
---@return number maxY
function UIElement:getMaxScroll()
  local clip = self.layoutRules.clip
  if not clip then
    return 0, 0
  end
  local reachX = 0
  local reachY = 0
  for _, child in ipairs(self.children) do
    if child.layoutRules.floating == nil then
      local childRect = child.layoutRect
      reachX = math.max(reachX, childRect.x + childRect.width)
      reachY = math.max(reachY, childRect.y + childRect.height)
    end
  end
  local padding = self.layoutRules.padding or NO_PADDING
  local rect = self.layoutRect
  local maxX = clip.horizontal and math.max(0, reachX + (padding.right or 0) - rect.width) or 0
  local maxY = clip.vertical and math.max(0, reachY + (padding.bottom or 0) - rect.height) or 0
  return maxX, maxY
end

-- Scrolls the children in the flow to the offsets, 0 or negative, along the axes the element clips, rounded onto the
-- pixel grid and no further than the content reaches. While the layout is out of date the next one bounds the far end.
---@param x number
---@param y number
function UIElement:setScroll(x, y)
  self.childToScrollIntoView = nil
  self.areaToScrollIntoView = nil
  local clip = self.layoutRules.clip
  x = clip and clip.horizontal and math.min(0, LayoutSolver.toEvenPoints(x)) or 0
  y = clip and clip.vertical and math.min(0, LayoutSolver.toEvenPoints(y)) or 0
  if self:hasCurrentLayout() then
    local maxX, maxY = self:getMaxScroll()
    x = math.max(x, -maxX)
    y = math.max(y, -maxY)
  end
  if x ~= self.scrollX or y ~= self.scrollY then
    self.scrollX = x
    self.scrollY = y
    self:onScrollChanged()
  end
end

-- Scrolls by the distances from where the element is scrolled to now, positive to reveal what is left or above
---@param dx number
---@param dy number
function UIElement:scrollBy(dx, dy)
  self:setScroll(self.scrollX + dx, self.scrollY + dy)
end

-- Returns the scroll that shows the stretch from start to start + size in a view of viewSize, changed by as little as it takes,
-- clear of the scroll cue's depth on each side where room allows; at either end of the content the scroll stops at the end,
-- where no cue is drawn
---@param scroll number
---@param start number
---@param size number
---@param viewSize number
---@return number
local function scrollToShow(scroll, start, size, viewSize)
  local cueRoom = math.max(0, math.min(SCROLL_CUE_DEPTH, (viewSize - size) / 2))
  if start + size + scroll > viewSize - cueRoom then
    scroll = viewSize - cueRoom - start - size
  end
  if start + scroll < cueRoom then
    scroll = cueRoom - start
  end
  return scroll
end

-- Scrolls just far enough that the area, measured like the layout rects of the children in the flow, is inside the
-- element and clear of its scroll cues; the next layout does it when the layout is out of date
---@param x number
---@param y number
---@param width number
---@param height number
function UIElement:scrollAreaIntoView(x, y, width, height)
  if not self:hasCurrentLayout() then
    self.childToScrollIntoView = nil
    self.areaToScrollIntoView = {x = x, y = y, width = width, height = height}
    return
  end
  local rect = self.layoutRect
  self:setScroll(scrollToShow(self.scrollX, x, width, rect.width), scrollToShow(self.scrollY, y, height, rect.height))
end

-- Scrolls just far enough that the child in the flow is inside the element; the next layout does it when the layout is
-- out of date, as for a child just added
---@param child UiElement
function UIElement:scrollChildIntoView(child)
  if self:hasCurrentLayout() then
    local rect = child.layoutRect
    self:scrollAreaIntoView(rect.x, rect.y, rect.width, rect.height)
  else
    self.childToScrollIntoView = child
    self.areaToScrollIntoView = nil
  end
end

-- overridable function to react to the scroll having changed
function UIElement:onScrollChanged()
end

-- Returns how far the children in the flow of an element that clips are drawn and touched from where the layout placed them
---@return number x
---@return number y
function UIElement:getFlowOffset()
  return self.scrollX, self.scrollY
end

function UIElement:detach()
  if self.parent then
    for i, child in ipairs(self.parent.children) do
      if child.id == self.id then
        table.remove(self.parent.children, i)
        self:onDetach()
        self.parent:markLayoutDirty()
        self.parent = nil
        -- not drawn on its own, so laid out only when added again or asked to
        self.layoutDirty = true
        break
      end
    end
    return self
  end
end

function UIElement:onDetach()
end

-- The element's position on screen, from the layout rects of the element and its parents and how far the parents scrolled
---@return number x
---@return number y
function UIElement:getScreenPos()
  local x, y = 0, 0
  local element = self
  while element do
    x = x + element.layoutRect.x
    y = y + element.layoutRect.y
    local parent = element.parent
    if parent and parent.layoutRules.clip and element.layoutRules.floating == nil then
      local offsetX, offsetY = parent:getFlowOffset()
      x = x + offsetX
      y = y + offsetY
    end
    element = parent
  end
  return x, y
end

-- Returns the root of the scene the element is in, or the top of its tree when it is in none. A list opened over the element goes
-- there, as it covers the screen and leaves it with the scene, while the element's own parents may clip the list.
---@return UiElement
function UIElement:getSceneRoot()
  local element = self
  while element.parent and not element.isFocusRoot do
    element = element.parent
  end
  return element
end

-- Returns the element's left and top on screen measured from the other element's
---@param other UiElement
---@return number x
---@return number y
function UIElement:getPositionRelativeToElement(other)
  local x, y = self:getScreenPos()
  local otherX, otherY = other:getScreenPos()
  return x - otherX, y - otherY
end

-- Returns whether the element is shown right now: it and every parent up to its root are visible. The navigation stack
-- hides the root of every scene it does not draw, so an element of a scene under another one is not on screen.
-- Worked out on every call from isVisible, so it never goes stale.
---@return boolean
function UIElement:isOnScreen()
  local element = self
  while element do
    if not element.isVisible then
      return false
    end
    element = element.parent
  end
  return true
end

-- The element's menu sounds, played only while it is on screen so a scene under another one stays silent
function UIElement:playMoveSfx()
  if self:isOnScreen() then
    GAME.theme:playMoveSfx()
  end
end

function UIElement:playValidationSfx()
  if self:isOnScreen() then
    GAME.theme:playValidationSfx()
  end
end

function UIElement:playCancelSfx()
  if self:isOnScreen() then
    GAME.theme:playCancelSfx()
  end
end

-- Sets whether a touch is holding the element down
---@param isPressed boolean
function UIElement:setPressed(isPressed)
  self.isPressed = isPressed
end

-- Returns every state the element can be drawn in. A class with more states than the default one overrides this.
---@return string[]
function UIElement:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the state the element is drawn in, one of getAllDrawStates.
-- A class with more states overrides this to pick one from what the element knows, such as isPressed. Nothing sets the state,
-- so whatever changes those facts never has to restore a state another fact asked for.
---@return string
function UIElement:getCurrentDrawState()
  return "default"
end

-- passes a retranslation request through the tree to reach all Labels
function UIElement:refreshLocalization()
  for _, uiElement in ipairs(self.children) do
    uiElement:refreshLocalization()
  end
end

function UIElement:update(dt)
  if self.isVisible then
    self:updateUIStyle(dt)
    self:updateScrollCues(dt)
    self:updateSelf(dt)
    self:updateChildren(dt)
  end
end

-- Returns the area the UI style file is drawn over, from the element's top left: all of it, unless a class draws it over a part
---@return number x
---@return number y
---@return number width
---@return number height
function UIElement:getUIStyleArea()
  return 0, 0, self.layoutRect.width, self.layoutRect.height
end

-- Runs the tracks of the UI style file the element's class names, puts it in the state the element is in and loads the file for
-- the current theme if it isn't yet
---@param dt number seconds since the last update
function UIElement:updateUIStyle(dt)
  if self.uiStyle then
    local loadedUIStyle = self.loadedUIStyle
    if not loadedUIStyle then
      loadedUIStyle = UIStyle(self.uiStyle, self:getAllDrawStates())
      self.loadedUIStyle = loadedUIStyle
    end
    local _, _, width, height = self:getUIStyleArea()
    loadedUIStyle:update(dt, width, height, self:getCurrentDrawState())
  end
end

-- Returns whether the children in the flow of an element that clips reach past the side where it is scrolled to
---@param side "top"|"bottom"|"left"|"right"
---@return boolean
function UIElement:hasContentPast(side)
  local clip = self.layoutRules.clip
  if not clip then
    return false
  end
  if side == "top" or side == "bottom" then
    if not clip.vertical then
      return false
    end
    local _, maxY = self:getMaxScroll()
    return side == "top" and self.scrollY < 0 or side == "bottom" and -self.scrollY < maxY
  end
  if not clip.horizontal then
    return false
  end
  local maxX = self:getMaxScroll()
  return side == "left" and self.scrollX < 0 or side == "right" and -self.scrollX < maxX
end

-- Returns where the strip the cue on the side is drawn over starts in the element, and its size
---@param side "top"|"bottom"|"left"|"right"
---@return number x
---@return number y
---@return number width
---@return number height
function UIElement:getScrollCueRect(side)
  local width, height = self.layoutRect.width, self.layoutRect.height
  local depth = math.min(SCROLL_CUE_DEPTH, side == "top" and height / 2 or side == "bottom" and height / 2 or width / 2)
  if side == "top" then
    return 0, 0, width, depth
  elseif side == "bottom" then
    return 0, height - depth, width, depth
  elseif side == "left" then
    return 0, 0, depth, height
  end
  return width - depth, 0, depth, height
end

-- Runs the tracks of the cues of an element that clips and fits them to its sides, loading the ScrollCue style for each side
-- the first time
---@param dt number seconds since the last update
function UIElement:updateScrollCues(dt)
  if not self.layoutRules.clip then
    return
  end
  local scrollCueStyles = self.scrollCueStyles or {}
  self.scrollCueStyles = scrollCueStyles
  for _, side in ipairs(SCROLL_CUE_SIDES) do
    local style = scrollCueStyles[side]
    if not style then
      style = UIStyle("ScrollCue", SCROLL_CUE_SIDES)
      scrollCueStyles[side] = style
    end
    local _, _, width, height = self:getScrollCueRect(side)
    style:update(dt, width, height, side)
  end
end

-- Gives the cue on each side the size of its strip of the element's new layout rect, once the cues are loaded
function UIElement:resizeScrollCues()
  if not self.scrollCueStyles then
    return
  end
  for side, style in pairs(self.scrollCueStyles) do
    local _, _, width, height = self:getScrollCueRect(side)
    style:resize(width, height)
  end
end

-- Draws the cue on each side the content continues past, over the children in the flow
function UIElement:drawScrollCues()
  local scrollCueStyles = self.scrollCueStyles
  if not scrollCueStyles then
    return
  end
  for _, side in ipairs(SCROLL_CUE_SIDES) do
    if self:hasContentPast(side) then
      local x, y = self:getScrollCueRect(side)
      love.graphics.push("transform")
      love.graphics.translate(x, y)
      scrollCueStyles[side]:draw()
      love.graphics.pop()
    end
  end
end

-- UiElements can override this method to do custom update logic
-- implementation is optional
function UIElement:updateSelf(dt)
end

function UIElement:updateChildren(dt)
  for _, uiElement in ipairs(self.children) do
    uiElement:update(dt)
  end
end

-- Outlines the element while element borders are shown
function UIElement:drawDebugOutline()
  if DebugSettings.showUIElementBorders() then
    GraphicsUtil.setColor(0, 0, 1, 1)
    GraphicsUtil.drawRectangle("line", 0, 0, self.layoutRect.width, self.layoutRect.height)
    GraphicsUtil.setColor(1, 1, 1, 1)
  end
end

-- Draws the element and its children moved to its layout rect, which is measured from its parent's
function UIElement:draw()
  if self.isVisible then
    local rect = self.layoutRect
    love.graphics.push("transform")
    love.graphics.translate(rect.x, rect.y)
    self:drawDebugOutline()
    self:drawSelf()
    self:drawChildren()
    love.graphics.pop()
  end
end

-- Draws the element at its layout rect, whose top left is 0, 0: its UI style file if its class names one.
-- UiElements can override this method to do custom drawing instead
function UIElement:drawSelf()
  if self.uiStyle then
    self:drawUIStyle()
  end
end

-- Draws the UI style file the element's class names over its area, as the element's last update left it. Drawn before the first
-- update or layout loads the file, it stops a debug build and draws nothing in a player's build.
function UIElement:drawUIStyle()
  local loadedUIStyle = self.loadedUIStyle
  if not loadedUIStyle then
    if DEBUG_ENABLED then
      error("A " .. self.uiStyle .. " element is drawn before its first update and layout, which load its UI style file")
    end
    return
  end
  local x, y, width, height = self:getUIStyleArea()
  loadedUIStyle:resize(width, height)
  love.graphics.push("transform")
  love.graphics.translate(x, y)
  loadedUIStyle:draw()
  love.graphics.pop()
end

-- Draws the children; an element that clips draws the children in its flow scrolled inside its rect with a cue on each side
-- they continue past, and its floating children on top
function UIElement:drawChildren()
  local clip = self.layoutRules.clip
  if clip then
    -- along an axis it doesn't clip, what reaches past its sides, such as a selected row's frame, is drawn whole
    local left = clip.horizontal and 0 or -UNCLIPPED_REACH
    local top = clip.vertical and 0 or -UNCLIPPED_REACH
    local width = clip.horizontal and self.layoutRect.width or self.layoutRect.width + 2 * UNCLIPPED_REACH
    local height = clip.vertical and self.layoutRect.height or self.layoutRect.height + 2 * UNCLIPPED_REACH
    GraphicsUtil.clipStack:pushRectangle(left, top, width, height)
    love.graphics.push("transform")
    love.graphics.translate(self:getFlowOffset())
    self:drawChildrenInFlow(true)
    love.graphics.pop()
    self:drawScrollCues()
    GraphicsUtil.clipStack:pop()
    self:drawChildrenInFlow(false)
  else
    for _, uiElement in ipairs(self.children) do
      uiElement:draw()
    end
  end
end

-- Draws the children that are in the flow, or the ones that float
---@param inFlow boolean
function UIElement:drawChildrenInFlow(inFlow)
  for _, uiElement in ipairs(self.children) do
    if (uiElement.layoutRules.floating == nil) == inFlow then
      uiElement:draw()
    end
  end
end

-- Switches the element itself on or off for drawing, updating and touch, as for children that are temporarily
-- "offscreen", e.g. as part of a scrolling UiElement; whether it is shown also depends on its parents and scene (isOnScreen)
-- if you want to stop drawing an element, e.g. due to changing a subscreen,
--  the more opportune method is to simply remove it from the ui tree via detach()
function UIElement:setVisibility(isVisible)
  self.isVisible = isVisible
  self:onVisibilityChanged()
end

-- Hides the element and makes it float, so it takes no room in its parent's flow, or shows it in the flow again. Only for an
-- element that doesn't float otherwise, as showing it clears its floating rule.
---@param isHidden boolean
function UIElement:setHiddenAndFloating(isHidden)
  self:setVisibility(not isHidden)
  self:setLayoutRule("floating", isHidden and Layout.OUT_OF_FLOW or nil)
end

function UIElement:onVisibilityChanged()
end

function UIElement:setEnabled(isEnabled)
  self.isEnabled = isEnabled
  for _, uiElement in ipairs(self.children) do
    uiElement:setEnabled(isEnabled)
  end
end

-- Returns whether a touch at the point is on the element: inside its rect
---@param x number
---@param y number
---@return boolean
function UIElement:inBounds(x, y)
  local screenX, screenY = self:getScreenPos()
  local margin = self.touchMargin or 0
  return x > screenX - margin and x < screenX + self.layoutRect.width + margin
    and y > screenY - margin and y < screenY + self.layoutRect.height + margin
end

---Uses what the input source pressed this frame, if this element has a use for it, on top of activate and back.
---UiElements override this for the presses that are theirs: a menu its up and down, a slider its left and right.
---@param inputSource InputSource
---@param dt number seconds since the last frame
---@return boolean # true if it used a press, which then goes no further up the focus chain
function UIElement:handlePress(inputSource, dt)
  return false
end

-- Returns what the hint bar names on a page showing the element, given what the page itself offers. Elements that offer something
-- of their own, such as a menu's rows, override it to add that.
---@param pageActions HintAction[]
---@return HintAction[]
function UIElement:getHintActionsWith(pageActions)
  return pageActions
end

-- Tells the elements this one is in that what the player can do on it may have changed, up to the page, which has the hint bar
-- name it again
function UIElement:tellHintsChanged()
  local parent = self.parent
  if parent then
    parent:tellHintsChanged()
  end
end

---Called when the element gets the input source's focus. Elements with a selection override it to focus what they
---have selected.
---@param inputSource InputSource
function UIElement:onFocus(inputSource)
end

---Called when the element loses the input source's focus
---@param inputSource InputSource
function UIElement:onFocusLost(inputSource)
end

-- Offers the element what the input source pressed this frame: handlePress first, then a select to activate and a back
-- to back
---@param element UiElement
---@param inputSource InputSource
---@param dt number
---@return boolean # true if the element used a press
local function offerPresses(element, inputSource, dt)
  if element:handlePress(inputSource, dt) then
    return true
  end
  local activate = element.activate
  if activate and inputSource:isPressed(UIKeyPress.SELECT) then
    activate(element, inputSource)
    return true
  end
  local back = element.back
  if back and inputSource:isPressed(UIKeyPress.BACK) then
    back(element, inputSource)
    return true
  end
  return false
end

-- Searches the shown elements from the front one back for the focus root the input source's presses go to, or the front one
-- anyone has focused something in without a source
---@param element UiElement
---@param inputSource InputSource?
---@return UiElement? focused
---@return UiElement? hindmost the hindmost focus root searched
local function searchFocusRoot(element, inputSource)
  if element.isFocusRoot then
    local focusedChild = element.focusedChild
    local isFocused = next(focusedChild) ~= nil
    if inputSource then
      isFocused = (focusedChild[inputSource] or focusedChild[InputSource.anyPlayer]) ~= nil
    end
    if isFocused then
      return element, element
    end
    return nil, element
  end
  local hindmost
  for i = #element.children, 1, -1 do
    local child = element.children[i]
    if child.isVisible then
      local focused, childHindmost = searchFocusRoot(child, inputSource)
      if focused then
        return focused, childHindmost
      end
      hindmost = childHindmost or hindmost
    end
  end
  return nil, hindmost
end

---Returns the focus root in the tree below the element that the input source's presses go to: the front one shown in which the
---source or any player has focused something, or else the hindmost. Without a source, whoever has focused something in it.
---@param inputSource InputSource?
---@return UiElement?
function UIElement:findFocusRoot(inputSource)
  local focused, hindmost = searchFocusRoot(self, inputSource)
  return focused or hindmost
end

---Returns the element at the end of the input source's focus chain from this element, the one its presses go to first;
---a disabled element ends the chain above it
---@param inputSource InputSource
---@return UiElement
function UIElement:getFocusedElement(inputSource)
  local deepest = self
  local child = deepest.focusedChild[inputSource]
  while child and child.isEnabled do
    deepest = child
    child = deepest.focusedChild[inputSource]
  end
  return deepest
end

---Gives what the input source pressed this frame to the element at the end of its focus chain from this one, and from there back
---up until one uses it; to none on a focus root while the source's presses go to another in front of it. Scenes call this on
---their root once a frame for each of their input sources, and nothing else starts presses.
---@param inputSource InputSource
---@param dt number seconds since the last frame
function UIElement:dispatchPresses(inputSource, dt)
  if not self.isEnabled then
    return
  end
  if self.isFocusRoot and self:getRoot():findFocusRoot(inputSource) ~= self then
    return
  end
  ---@type UiElement?
  local element = self:getFocusedElement(inputSource)
  while element do
    -- the element's focuser is read first, as using the press may resign its focus
    local focuser = element ~= self and element.focusedFrom[inputSource] or nil
    if offerPresses(element, inputSource, dt) then
      return
    end
    element = focuser
  end
end

-- Takes the input source's focus from everything below the element, the deepest first
---@param element UiElement
---@param inputSource InputSource
local function popFocusBelow(element, inputSource)
  local popped = {}
  local child = element.focusedChild[inputSource]
  while child do
    element.focusedChild[inputSource] = nil
    child.focusedFrom[inputSource] = nil
    popped[#popped + 1] = child
    element, child = child, child.focusedChild[inputSource]
  end
  for i = #popped, 1, -1 do
    popped[i]:onFocusLost(inputSource)
  end
end

---Takes the input source's focus from everything below this element and gives it to child. Nothing happens if child is
---already the deepest element with the focus.
---@param child UiElement
---@param inputSource InputSource
function UIElement:focusChild(child, inputSource)
  assert(child, "focusChild needs a child; resignFocus gives the focus back")
  if self.focusedChild[inputSource] == child and not child.focusedChild[inputSource] then
    return
  end
  popFocusBelow(self, inputSource)
  self.focusedChild[inputSource] = child
  child.focusedFrom[inputSource] = self
  child:onFocus(inputSource)
  self:onChildFocused(child, inputSource)
end

---Called when the element gives the input source's focus to a child, for an element that shows which of its parts has the
---presses
---@param child UiElement
---@param inputSource InputSource
function UIElement:onChildFocused(child, inputSource)
end

---Gives the input source's focus back to the element that focused this one; nothing on an element nothing focused
---@param inputSource InputSource
function UIElement:resignFocus(inputSource)
  local focuser = self.focusedFrom[inputSource]
  if focuser then
    popFocusBelow(focuser, inputSource)
  end
end

---Gives the element the presses of every input source whose focus chain reaches its closest parent on one, as a touch on a
---part of a screen does, for the sources it doesn't have already
function UIElement:takePresses()
  local holder = self.parent
  while holder and next(holder.focusedFrom) == nil and not holder.isFocusRoot do
    holder = holder.parent
  end
  if not holder then
    return
  end
  local inputSources = {}
  for inputSource in pairs(holder.isFocusRoot and holder.focusedChild or holder.focusedFrom) do
    if self.focusedFrom[inputSource] ~= holder then
      inputSources[#inputSources + 1] = inputSource
    end
  end
  for _, inputSource in ipairs(inputSources) do
    holder:focusChild(self, inputSource)
  end
end

---Gives the element, shown over the screen, the any-player source's presses from the element the screen gives them to, such as
---its page, rather than from deeper down, where a row the screen rebuilds under the element would take them back
---@param screen UiElement the root of the scene the element shows over
function UIElement:takePressesOver(screen)
  local focuser = screen.focusedChild[InputSource.anyPlayer] or screen
  focuser:focusChild(self, InputSource.anyPlayer)
end

---Gives the presses back to the elements they came from, each passing them on to what it has selected
function UIElement:givePressesBack()
  for inputSource, focuser in pairs(self.focusedFrom) do
    self:resignFocus(inputSource)
    focuser:onFocus(inputSource)
  end
end

---@param inputSource InputSource
---@return boolean # true if the input source's presses go to this element first
function UIElement:hasFocus(inputSource)
  return self.focusedChild[inputSource] == nil and (self.focusedFrom[inputSource] ~= nil or self.isFocusRoot == true)
end

---Returns a formatted list of this element and its direct children only (non-recursive)
---@return string
function UIElement:toString()
  local typeStr = self.TYPE and (" [" .. self.TYPE .. "]") or ""
  local x, y = self:getScreenPos()
  local lines = {string.format("%s @ (%.1f, %.1f)", typeStr, x, y)}

  for _, child in ipairs(self.children) do
    local childTypeStr = child.TYPE and (" [" .. child.TYPE .. "]") or ""
    local childX, childY = child:getScreenPos()
    table.insert(lines, string.format("  %s @ (%.1f, %.1f)", childTypeStr, childX, childY))
  end

  return table.concat(lines, "\n")
end

return UIElement