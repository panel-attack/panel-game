local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local MenuButtonGroup = require(PATH .. ".MenuButtonGroup")
local Layout = require(PATH .. ".Layout")
local MenuPage = require(PATH .. ".MenuPage")
local class = require("common.lib.class")
local util = require("common.lib.util")

local PADDING = MenuButtonGroup.PADDING
local GAP = 4
local MOST_SHOWN_CHOICES = 6
local SCREEN_EDGE_ROOM = MenuPage.EDGE_ROOM
local CLIP = {vertical = true}

---@class PopupPickerListOptions : UiElementOptions
---@field buttons MenuButtonGroupChoice[]

-- What a list was placed for, so it is placed again only when one of them changed
---@class PopupPickerListPlacement
---@field anchorX number
---@field anchorY number
---@field anchorHeight number
---@field screenWidth number
---@field screenHeight number
---@field width number how wide the list was asked to be

-- Draws the panel of choices a popup picker or a field's suggestions open over everything else on their screen, from its theme's
-- UI style file.
---@class PopupPickerList : UiElement
---@field buttons MenuButtonGroupChoice[] the choices, top to bottom, which each fit the widest of them
---@field highlightedIndex integer the choice a select picks, drawn picked
---@field placement PopupPickerListPlacement? what it was last placed for, nil before it is and for new choices
---@overload fun(options: PopupPickerListOptions): PopupPickerList
local PopupPickerList = class(
---@param self PopupPickerList
---@param options PopupPickerListOptions
function(self, options)
  self:setLayoutRule("padding", Layout.padding(PADDING))
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("clip", CLIP)
  self.highlightedIndex = 1
  self:setButtons(options.buttons)
end, UiElement)
PopupPickerList.TYPE = "PopupPickerList"
PopupPickerList.uiStyle = "PopupPickerList"
PopupPickerList.PADDING = PADDING
PopupPickerList.CHOICE_SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(Layout.TOUCH_TARGET_SIZE)}

-- Replaces the choices with the buttons, top to bottom
---@param buttons MenuButtonGroupChoice[]
function PopupPickerList:setButtons(buttons)
  if self.buttons then
    for _, choice in ipairs(self.buttons) do
      choice:detach()
    end
  end
  self.buttons = buttons
  self.placement = nil
  for _, choice in ipairs(buttons) do
    self:addChild(choice)
  end
end

-- Draws the choice at the index picked and the others not, scrolling it into view
---@param index integer
function PopupPickerList:highlight(index)
  self.highlightedIndex = index
  for i, choice in ipairs(self.buttons) do
    choice:setPicked(i == index)
  end
  if self.buttons[index] then
    self:scrollChildIntoView(self.buttons[index])
  end
end

-- Moves the highlight to the choice above or below, staying on the first and last
---@param offset integer -1 for up, 1 for down
---@return boolean # whether it moved
function PopupPickerList:moveHighlight(offset)
  local index = util.bound(1, self.highlightedIndex + offset, #self.buttons)
  if index == self.highlightedIndex then
    return false
  end
  self:highlight(index)
  return true
end

-- Places the list on the screen from the anchor's left, as wide as given and inside the screen's sides: below the anchor when six
-- choices fit there, else above it when they fit there, else on the side with more room, scrolling; a list already placed for them
-- stays as it is
---@param anchor UiElement
---@param screen UiElement the element the list is a child of, covering the screen
---@param width number
function PopupPickerList:placeBeside(anchor, screen, width)
  local anchorX, anchorY = anchor:getPositionRelativeToElement(screen)
  local anchorHeight = anchor.layoutRect.height
  local screenWidth, screenHeight = screen.layoutRect.width, screen.layoutRect.height
  local placement = self.placement
  if placement and placement.anchorX == anchorX and placement.anchorY == anchorY and placement.anchorHeight == anchorHeight
     and placement.screenWidth == screenWidth and placement.screenHeight == screenHeight and placement.width == width then
    return
  end
  self.placement = {anchorX = anchorX, anchorY = anchorY, anchorHeight = anchorHeight, screenWidth = screenWidth,
                    screenHeight = screenHeight, width = width}
  width = math.min(width, screenWidth - 2 * SCREEN_EDGE_ROOM)
  local shownChoices = math.min(#self.buttons, MOST_SHOWN_CHOICES)
  local height = math.min(shownChoices * Layout.TOUCH_TARGET_SIZE + 2 * PADDING, screenHeight - 2 * SCREEN_EDGE_ROOM)

  local belowY = anchorY + anchorHeight + GAP
  local roomBelow = screenHeight - SCREEN_EDGE_ROOM - belowY
  local roomAbove = anchorY - GAP - SCREEN_EDGE_ROOM
  local leastHeight = math.min(height, Layout.TOUCH_TARGET_SIZE + 2 * PADDING)
  local y
  if height <= roomBelow then
    y = belowY
  elseif height <= roomAbove then
    y = anchorY - GAP - height
  elseif math.max(roomBelow, roomAbove) >= leastHeight then
    height = math.max(roomBelow, roomAbove)
    y = SCREEN_EDGE_ROOM
    if roomBelow >= roomAbove then
      y = belowY
    end
  else
    y = util.bound(SCREEN_EDGE_ROOM, belowY, screenHeight - SCREEN_EDGE_ROOM - height)
  end
  local x = util.bound(SCREEN_EDGE_ROOM, anchorX, screenWidth - SCREEN_EDGE_ROOM - width)

  self:setFixedSize(width, height)
  self:setLayoutRule("floating", Layout.floatAt("leftTop", x, y))
end

return PopupPickerList
