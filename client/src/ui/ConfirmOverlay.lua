local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local OverlayContainer = require(PATH .. ".OverlayContainer")
local MenuCard = require(PATH .. ".MenuCard")
local ButtonRowMenuItem = require(PATH .. ".ButtonRowMenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")

local CANCEL_INDEX = 1
local COLUMN_RULES = {sizing = {horizontal = Layout.grow(nil, 640)}, layoutDirection = "topToBottom", childGap = 16}
local SCREEN_EDGE_ROOM = 12

---@class ConfirmOverlayOptions
---@field text string localization key of the question
---@field confirmTitle string localization key of the answer that goes ahead
---@field onConfirm fun() called after the overlay closed on the answer that goes ahead
---@field onCancel fun()? called after the overlay closed on Back, a back or a tap outside the card

-- Asks whether to go ahead over its screen, which it dims: a card with the question over two answers side by side, Back on
-- the left, selected first, and the answer that goes ahead on the right. Left and right move between them, a select or a tap
-- picks one, and a back or a tap outside the card picks Back.
---@class ConfirmOverlay : OverlayContainer
---@field answers ButtonRowMenuItem Back, then the answer that goes ahead
---@field onConfirm fun()
---@field onCancel fun()?
---@field isAnswered boolean whether an answer closed it
---@overload fun(options: ConfirmOverlayOptions): ConfirmOverlay
local ConfirmOverlay = class(
---@param self ConfirmOverlay
---@param options ConfirmOverlayOptions
function(self, options)
  self.onConfirm = options.onConfirm
  self.onCancel = options.onCancel
  self.isAnswered = false
  self:setLayoutRule("floating", Layout.floatAt("leftTop"))
  self:setLayoutRule("padding", Layout.padding(SCREEN_EDGE_ROOM))

  local card = MenuCard.createForText()
  card:addChild(MenuCard.createParagraph({text = options.text}))
  self.answers = ButtonRowMenuItem.createForQuestion({
    {title = "back", onClick = function()
      self:cancel()
    end},
    {title = options.confirmTitle, onClick = function()
      self:confirm()
    end},
  })
  self.answers:selectButton(CANCEL_INDEX)
  self.answers:setSelected(true)
  local column = UiElement({layoutRules = COLUMN_RULES})
  column:addChild(card)
  column:addChild(self.answers)
  self:setContent(column)
  -- a tap outside the card closes the overlay as Back does
  self.onClose = function()
    self:cancel()
  end
end, OverlayContainer, "ConfirmOverlay")

-- Puts the overlay over the screen and gives it the presses of the menus
---@param screen UiElement the root of the scene it asks over
function ConfirmOverlay:show(screen)
  screen:addChild(self)
  self:open()
  screen:getFocusedElement(InputSource.anyPlayer):focusChild(self, InputSource.anyPlayer)
  self:focusChild(self.answers, InputSource.anyPlayer)
end

-- A back picks Back; it uses every press the answers leave, so nothing under it acts while it asks
---@param inputSource InputSource
---@param dt number
---@return boolean
function ConfirmOverlay:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.BACK) then
    self:cancel()
  end
  return true
end

-- Closes the overlay, giving the presses back to the element they came from
function ConfirmOverlay:dismiss()
  self.isAnswered = true
  for inputSource in pairs(self.focusedFrom) do
    self:resignFocus(inputSource)
  end
  self.active = false
  self:detach()
end

-- Closes on the answer that goes ahead
function ConfirmOverlay:confirm()
  if self.isAnswered then
    return
  end
  self:dismiss()
  self.answers:playValidationSfx()
  self.onConfirm()
end

-- Closes on Back, changing nothing
function ConfirmOverlay:cancel()
  if self.isAnswered then
    return
  end
  self:dismiss()
  self.answers:playCancelSfx()
  if self.onCancel then
    self.onCancel()
  end
end

return ConfirmOverlay
