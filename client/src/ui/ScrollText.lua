local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")
local UIKeyPress = require("client.src.input.UIKeyPress")

-- technically this value should be derived from the font size set for the label
local SCROLL_STEP = 14
local VERTICAL_CLIP = {vertical = true}

-- Text that scrolls up and down inside its rect, by the keys and as every element that clips does. The label is in its flow.
---@class ScrollText : UiElement
---@field label Label
local ScrollText = class(function(self, options)
  assert(options.label, "ScrollText needs a self.label for display!")

  self.label = options.label
  self:addChild(self.label)
  self:setLayoutRule("clip", VERTICAL_CLIP)
end,
UiElement)

---Up and down scroll by a line, left and right by a page
---@param inputSource InputSource
---@param dt number
---@return boolean
function ScrollText:handlePress(inputSource, dt)
  local pageStep = self.layoutRect.height - SCROLL_STEP
  local scroll
  if inputSource:isPressedOrRepeating(UIKeyPress.UP, .25, 0.03) then
    scroll = SCROLL_STEP
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN, .25, 0.03) then
    scroll = -SCROLL_STEP
  elseif inputSource:isPressedOrRepeating(UIKeyPress.SCROLL_PAGE_UP) then
    scroll = pageStep
  elseif inputSource:isPressedOrRepeating(UIKeyPress.SCROLL_PAGE_DOWN) then
    scroll = -pageStep
  else
    return false
  end
  self:playMoveSfx()
  self:scrollBy(0, scroll)
  return true
end

---Leaves the text
---@param inputSource InputSource
function ScrollText:back(inputSource)
  self:playCancelSfx()
  self:resignFocus(inputSource)
end

return ScrollText
