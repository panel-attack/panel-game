local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local ChoiceControl = require(PATH .. ".ChoiceControl")
local Label = require(PATH .. ".Label")
local MenuButtonGroupChoice = require(PATH .. ".MenuButtonGroupChoice")
local MenuButtonGroup = require(PATH .. ".MenuButtonGroup")
local Layout = require(PATH .. ".Layout")
local MenuPage = require(PATH .. ".MenuPage")
local class = require("common.lib.class")
local util = require("common.lib.util")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")

local PADDING = {left = 12, right = 8, top = 8, bottom = 8}
local NAME_GAP = 6
local NAME_FONT_SIZE = 16
local INDICATOR_SIZE = 18
local LIST_PADDING = MenuButtonGroup.PADDING
local LIST_GAP = 4
local MOST_SHOWN_CHOICES = 6
local SCREEN_EDGE_ROOM = MenuPage.EDGE_ROOM
local LIST_CHOICE_SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(Layout.TOUCH_TARGET_SIZE)}
local LIST_CLIP = {vertical = true}
local LAYER_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}

-- Draws the closed picker's mark that it opens a list, from its theme's UI style file.
---@class PopupPickerIndicator : UiElement
local PopupPickerIndicator = class(
---@param self PopupPickerIndicator
function(self, options)
  self:setLayoutRule("sizing", Layout.fixedSize(INDICATOR_SIZE, INDICATOR_SIZE))
end, UiElement)
PopupPickerIndicator.TYPE = "PopupPickerIndicator"
PopupPickerIndicator.uiStyle = "PopupPickerIndicator"

-- Draws the panel behind the open list's choices, from its theme's UI style file.
---@class PopupPickerList : UiElement
---@field buttons MenuButtonGroupChoice[] the choices, top to bottom, which each fit the widest of them
local PopupPickerList = class(
---@param self PopupPickerList
function(self, options)
  self:setLayoutRule("padding", Layout.padding(LIST_PADDING))
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("clip", LIST_CLIP)
  self:setButtons(options.buttons)
end, UiElement)
PopupPickerList.TYPE = "PopupPickerList"
PopupPickerList.uiStyle = "PopupPickerList"

-- Replaces the choices with the buttons, top to bottom
---@param buttons MenuButtonGroupChoice[]
function PopupPickerList:setButtons(buttons)
  if self.buttons then
    for _, choice in ipairs(self.buttons) do
      choice:detach()
    end
  end
  self.buttons = buttons
  for _, choice in ipairs(buttons) do
    self:addChild(choice)
  end
end

-- Covers the screen while a picker is open: it holds the list of choices where there is room beside the picker, takes the
-- presses of the source that opened it, and closes the picker on a tap anywhere outside the list.
---@class PopupPickerPopup : UiElement
---@field picker PopupPicker the picker it is open for
---@field list PopupPickerList the choices
---@field highlightedIndex integer the choice a select picks, drawn picked
---@field placedOnWidth number? the width of the screen the list was last placed on
---@field placedOnHeight number? the height of the screen the list was last placed on
local PopupPickerPopup = class(
---@param self PopupPickerPopup
function(self, options)
  self.picker = options.picker
  self.highlightedIndex = 1
  self.list = PopupPickerList({buttons = options.choices})
  self:setLayoutRule("sizing", LAYER_SIZING)
  self:setLayoutRule("floating", Layout.floatAt("leftTop"))
  self:addChild(self.list)
end, UiElement)
PopupPickerPopup.TYPE = "PopupPickerPopup"

-- Places the list again once its screen's size changed, as the window's resize does, so it stays beside the picker and on
-- screen; the placing waits for the layout of the new size
---@param dt number
function PopupPickerPopup:updateSelf(dt)
  local screen = self.parent
  if screen and (screen.layoutRect.width ~= self.placedOnWidth or screen.layoutRect.height ~= self.placedOnHeight) then
    self.picker:placeList(screen)
  end
end

-- Draws the choice at the index picked and the others not, scrolling it into view
---@param index integer
function PopupPickerPopup:highlight(index)
  self.highlightedIndex = index
  for i, choice in ipairs(self.list.buttons) do
    choice:setPicked(i == index)
  end
  self.list:scrollChildIntoView(self.list.buttons[index])
  self.picker:onHighlight(self.picker.values[index])
end

-- Up and down move the highlight, a select picks the highlighted choice and a back closes the picker; it uses every press,
-- so nothing under it acts while it is open
---@param inputSource InputSource
---@param dt number
---@return boolean
function PopupPickerPopup:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.SELECT) then
    self.picker:pick(self.highlightedIndex)
  elseif inputSource:isPressed(UIKeyPress.BACK) then
    self.picker:playCancelSfx()
    self.picker:close()
  elseif inputSource:isPressedOrRepeating(UIKeyPress.UP) then
    self:moveHighlight(-1)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN) then
    self:moveHighlight(1)
  end
  return true
end

-- Moves the highlight to the choice above or below, staying on the first and last
---@param offset integer -1 for up, 1 for down
function PopupPickerPopup:moveHighlight(offset)
  local index = util.bound(1, self.highlightedIndex + offset, #self.list.buttons)
  if index ~= self.highlightedIndex then
    self:highlight(index)
    self.picker:playMoveSfx()
  end
end

-- A tap outside the list closes the picker unchanged
---@param inputSource InputSource
function PopupPickerPopup:activate(inputSource)
  self.picker:playCancelSfx()
  self.picker:close()
end

-- Anything taking the focus from the open list, such as its screen rebuilding what the picker is in, closes the picker
---@param inputSource InputSource
function PopupPickerPopup:onFocusLost(inputSource)
  self.picker:close()
end

---@class PopupPickerOptions : ChoiceControlOptions
---@field choices ChoiceName[] the choices, top to bottom in the list; with none, the picker shows nothing and doesn't open
---@field onChange fun(picker: PopupPicker, value: any)? called with the newly picked choice's value
---@field onHighlight fun(picker: PopupPicker, value: any)? called with the value of each choice the open list highlights, and
--- with the picked choice's value when the list closes

-- Sets a value by picking one of a list of choices, taking little room: closed, it shows the picked choice's name,
-- and left and right step through the choices; a select or a tap opens the list beside it, over everything else on
-- its screen, where up and down move the highlight, a select picks and a back closes it.
---@class PopupPicker : ChoiceControl
---@field onChange fun(picker: PopupPicker, value: any) called with the newly picked choice's value
---@field onHighlight fun(picker: PopupPicker, value: any) called with the value of each choice the open list highlights, so
--- something beside the list can show it before it is picked, and with the picked choice's value when the list closes
---@field choiceTexts ChoiceName[] the name of each choice
---@field choices MenuButtonGroupChoice[] the choices drawn in the list
---@field label Label the picked choice's name
---@field indicator PopupPickerIndicator
---@field popup PopupPickerPopup the layer the list floats on, put on the picker's screen only while it is open
---@field isOpen boolean whether the list is open
---@overload fun(options: PopupPickerOptions): PopupPicker
local PopupPicker = class(
---@param self PopupPicker
---@param options PopupPickerOptions
function(self, options)
  self.isOpen = false
  self.onHighlight = options.onHighlight or function() end
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childGap", NAME_GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)

  self.label = Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG,
                      fontSize = NAME_FONT_SIZE, shrinksToFit = true, textColorName = Theme.TEXT_COLOR_NAMES.NORMAL,
                      layoutRules = {sizing = {horizontal = Layout.GROW}}})
  self:addChild(self.label)
  self.indicator = PopupPickerIndicator({})
  self:addChild(self.indicator)

  self.popup = PopupPickerPopup({picker = self, choices = {}})
  self:setChoices(options.choices, self.values, self.selectedIndex)
end, ChoiceControl)

PopupPicker.TYPE = "PopupPicker"
PopupPicker.uiStyle = "PopupPicker"
local DRAW_STATES = {"default", "pressed", "open"}

---@return string[]
function PopupPicker:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the open state while the list is open, else the pressed state while a touch holds it down, else the default state
---@return string
function PopupPicker:getCurrentDrawState()
  if self.isOpen then
    return "open"
  end
  return self.isPressed and "pressed" or "default"
end

-- Returns the widest choice's name and the indicator beside it, so the picker keeps its width whichever choice is picked,
-- and nothing for its smallest width, which its name shrinking sets
---@return number natural
---@return number smallest
function PopupPicker:measureContentWidth()
  if #self.choiceTexts == 0 then
    return 0, 0
  end
  return ChoiceControl.measureWidestName(self.choiceTexts, self.label:getFont()) + NAME_GAP + INDICATOR_SIZE, 0
end

-- Gives the picker the choices of the names and values and picks the one at the index without reporting it, closing the list
-- of the old choices
---@param names ChoiceName[]
---@param values any[]
---@param selectedIndex integer
function PopupPicker:setChoices(names, values, selectedIndex)
  assert(#names == #values, "A picker needs a value for each of its choices")
  self:close()
  self.choiceTexts = names
  self.values = values
  self.choices = {}
  for i, choice in ipairs(names) do
    self.choices[i] = MenuButtonGroupChoice({text = choice.text, translate = choice.translate, onClick = function()
      self:pick(i)
    end})
    self.choices[i]:setLayoutRule("sizing", LIST_CHOICE_SIZING)
  end
  self.popup.list:setButtons(self.choices)
  self:setSelectedIndex(selectedIndex)
  self:markLayoutDirty()
end

-- Writes the picked choice's name, or nothing and no indicator without choices
function PopupPicker:showSelectedChoice()
  local choice = self.choiceTexts[self.selectedIndex]
  self.indicator:setVisibility(choice ~= nil)
  if choice then
    self.label:setText(choice.text, nil, choice.translate ~= false)
  else
    self.label:setText("", nil, false)
  end
end

-- Closes the list and picks the choice at the index, reporting it to onChange once the list is closed when it changed
---@param index integer
function PopupPicker:pick(index)
  self:close()
  if index == self.selectedIndex then
    self:playValidationSfx()
    return
  end
  self:selectAndReport(index)
end

-- Returns the element the list is put on: the root of the picker's scene, the top of its focus chains, or else the top of
-- its tree
---@return UiElement
function PopupPicker:getScreen()
  local element = self --[[@as UiElement]]
  while element.parent and not element.isFocusRoot do
    element = element.parent
  end
  return element
end

-- Returns how wide the list is to write every choice's name at its size: the widest name, its choice's padding and the list's
---@return number
function PopupPicker:measureListWidth()
  local choice = self.choices[1]
  local padding = choice.layoutRules.padding
  return choice:measureContentWidth() + padding.left + padding.right + 2 * LIST_PADDING
end

-- Places the list from the picker's left, as wide as its names or the picker and inside the screen's sides: below the
-- picker when six choices fit there, else above it when they fit there, else on the side with more room, scrolling.
---@param screen UiElement
function PopupPicker:placeList(screen)
  local pickerX, pickerY = self:getPositionRelativeToElement(screen)
  local screenWidth, screenHeight = screen.layoutRect.width, screen.layoutRect.height
  local width = math.min(math.max(self.layoutRect.width, self:measureListWidth()), screenWidth - 2 * SCREEN_EDGE_ROOM)
  local shownChoices = math.min(#self.choices, MOST_SHOWN_CHOICES)
  local height = math.min(shownChoices * Layout.TOUCH_TARGET_SIZE + 2 * LIST_PADDING, screenHeight - 2 * SCREEN_EDGE_ROOM)

  local belowY = pickerY + self.layoutRect.height + LIST_GAP
  local roomBelow = screenHeight - SCREEN_EDGE_ROOM - belowY
  local roomAbove = pickerY - LIST_GAP - SCREEN_EDGE_ROOM
  local leastHeight = math.min(height, Layout.TOUCH_TARGET_SIZE + 2 * LIST_PADDING)
  local y
  if height <= roomBelow then
    y = belowY
  elseif height <= roomAbove then
    y = pickerY - LIST_GAP - height
  elseif math.max(roomBelow, roomAbove) >= leastHeight then
    height = math.max(roomBelow, roomAbove)
    y = SCREEN_EDGE_ROOM
    if roomBelow >= roomAbove then
      y = belowY
    end
  else
    y = util.bound(SCREEN_EDGE_ROOM, belowY, screenHeight - SCREEN_EDGE_ROOM - height)
  end
  local x = util.bound(SCREEN_EDGE_ROOM, pickerX, screenWidth - SCREEN_EDGE_ROOM - width)

  local list = self.popup.list
  list:setFixedSize(width, height)
  list:setLayoutRule("floating", Layout.floatAt("leftTop", x, y))
  self.popup.placedOnWidth, self.popup.placedOnHeight = screenWidth, screenHeight
end

-- Opens the list over the picker's screen with the picked choice highlighted, giving it the source's presses from the element
-- that has them now; a picker without choices stays closed
---@param inputSource InputSource
function PopupPicker:open(inputSource)
  if self.isOpen or #self.choices == 0 then
    return
  end
  local screen = self:getScreen()
  self.isOpen = true
  self:placeList(screen)
  self.popup:highlight(self.selectedIndex)
  screen:addChild(self.popup)
  screen:getFocusedElement(inputSource):focusChild(self.popup, inputSource)
  self:playValidationSfx()
end

-- Closes the list, giving the presses back to the element they came from
function PopupPicker:close()
  if not self.isOpen then
    return
  end
  self.isOpen = false
  for inputSource in pairs(self.popup.focusedFrom) do
    self.popup:resignFocus(inputSource)
  end
  self.popup:detach()
  self:onHighlight(self.value)
end

-- A select or a tap opens the list
---@param inputSource InputSource
function PopupPicker:activate(inputSource)
  self:open(inputSource)
end

-- Left and right step to the choice beside the picked one
---@param inputSource InputSource
---@param dt number
---@return boolean
function PopupPicker:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.LEFT) then
    self:step(-1)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.RIGHT) then
    self:step(1)
  else
    return false
  end
  return true
end

-- Writes the names again in the current language, the list's too while it is closed and so not on screen
function PopupPicker:refreshLocalization()
  UiElement.refreshLocalization(self)
  if not self.isOpen then
    self.popup:refreshLocalization()
  end
end

return PopupPicker
