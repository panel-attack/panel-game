local class = require("common.lib.class")
local UiElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local UIKeyPress = require("client.src.input.UIKeyPress")
local HoldPrompt = require("client.src.scenes.characterSelect.HoldPrompt")

local HOLD_SECONDS = 0.5
local DRAIN_SECONDS = 0.15
local SECONDS_SHOWN_FULL = 0.1
local PROMPT_SECONDS_AFTER_RELEASE = 1.5
local RING_SIZE = 46
local RING_LINE_WIDTH = 4
local RING_COLOR = {0.839, 0.659, 0.235}
local RING_SEGMENTS = 64

-- A ring about the top bar's back arrow, filled clockwise from the top as far as a hold has come.
---@class LeaveRing : UiElement
---@field progress number? how far the hold has come, from 0 to 1, nil while there is none
local LeaveRing = class(function(self)
  self:setLayoutRule("sizing", Layout.fixedSize(RING_SIZE, RING_SIZE))
  self:setLayoutRule("floating", Layout.floatAt("centerCenter"))
end, UiElement)
LeaveRing.TYPE = "LeaveRing"

function LeaveRing:drawSelf()
  if not self.progress then
    return
  end
  local middle, radius = RING_SIZE / 2, RING_SIZE / 2 + 1
  love.graphics.setLineWidth(RING_LINE_WIDTH)
  love.graphics.setColor(RING_COLOR[1], RING_COLOR[2], RING_COLOR[3], 0.3)
  love.graphics.circle("line", middle, middle, radius, RING_SEGMENTS)
  if self.progress > 0 then
    local top = -math.pi / 2
    love.graphics.setColor(RING_COLOR)
    love.graphics.arc("line", "open", middle, middle, radius, top, top + 2 * math.pi * self.progress, RING_SEGMENTS)
  end
  love.graphics.setLineWidth(1)
  love.graphics.setColor(1, 1, 1, 1)
end

---@class HoldToLeaveOptions
---@field topBar TopBar
---@field animator Animator
---@field leave fun()

-- Leaves a scene once back, or its top bar's arrow, is held for half a second, so no single press leaves by accident. A prompt
-- over the bar's path says so and fills up with the hold, and a hold let go early drains.
---@class HoldToLeave
---@field topBar TopBar
---@field animator Animator
---@field leave fun()
---@field ring LeaveRing
---@field prompt HoldPrompt
---@field inputSource InputSource? whose back is held, nil while the arrow is
---@field isShown boolean whether the prompt is in place of the path
---@field isHeld boolean
---@field isArrowHeld boolean whether the arrow was held at the last update
---@field progress number how far the hold has come, from 0 to 1
---@field idleSeconds number how long the prompt has shown since the hold was let go
---@field fullSeconds number? how long the hold has been full, nil until it is
---@overload fun(options: HoldToLeaveOptions): HoldToLeave
local HoldToLeave = class(
---@param self HoldToLeave
---@param options HoldToLeaveOptions
function(self, options)
  self.topBar = options.topBar
  self.animator = options.animator
  self.leave = options.leave
  self.isShown = false
  self.isHeld = false
  self.isArrowHeld = false
  self.progress = 0
  self.idleSeconds = 0
  -- the arrow leaves by being held rather than tapped
  self.topBar.backButton.onClick = function()
  end
  self.ring = LeaveRing({})
  self.topBar.backButton:addChild(self.ring)
  self.prompt = HoldPrompt({press = UIKeyPress.BACK, text = "hint_leave"})
  self.prompt:setHiddenAndFloating(true)
  self.topBar:addChild(self.prompt)
end)

HoldToLeave.HOLD_SECONDS = HOLD_SECONDS

---@param isShown boolean
function HoldToLeave:showPrompt(isShown)
  self.isShown = isShown
  self.topBar.pathRow:setHiddenAndFloating(isShown)
  self.prompt:setHiddenAndFloating(not isShown)
  self:showProgress(0)
end

---@param progress number
function HoldToLeave:showProgress(progress)
  self.progress = progress
  self.prompt.progress = progress
  if self.isShown then
    self.ring.progress = progress
  else
    self.ring.progress = nil
  end
end

-- Starts a hold of the source's back, or of the arrow for no source, unless another one is under way
---@param inputSource InputSource?
---@param configuration InputConfiguration? the device whose button the prompt names
---@param playerName string? whose hold it is, nil where only one player can hold
function HoldToLeave:start(inputSource, configuration, playerName)
  if self.fullSeconds or self:isUnderWay() then
    return
  end
  self:showPrompt(true)
  self.inputSource = inputSource
  self.prompt:showPlayer(configuration, playerName)
  self.isHeld = true
  self.idleSeconds = 0
  self.topBar:playMoveSfx()
  self.prompt:popIn(self.animator)
end

-- Ends the hold and shows the path again
function HoldToLeave:cancel()
  self.isHeld = false
  self.inputSource = nil
  self.fullSeconds = nil
  if self.isShown then
    self:showPrompt(false)
  end
end

---@return boolean
function HoldToLeave:isUnderWay()
  return self.isHeld and self:isStillHeld()
end

---@return boolean
function HoldToLeave:isStillHeld()
  local inputSource = self.inputSource
  if not inputSource then
    return self.isArrowHeld
  end
  local startedThisFrame, secondsHeld = inputSource:readPress(UIKeyPress.BACK)
  return startedThisFrame or secondsHeld ~= nil
end

-- Fills the prompt while the hold lasts and leaves once it is full
---@param dt number
function HoldToLeave:update(dt)
  local arrow = self.topBar.backButton
  local isArrowHeld = arrow.isPressed and arrow:inBounds(GAME.input.mouse.x, GAME.input.mouse.y)
  if isArrowHeld and not self.isArrowHeld then
    self:start(nil, nil, nil)
  end
  self.isArrowHeld = isArrowHeld
  if not self.isShown then
    return
  end
  if self.fullSeconds then
    self:updateFullHold(dt)
    return
  end
  self.isHeld = self:isUnderWay()
  if self.isHeld then
    self:showProgress(math.min(1, self.progress + dt / HOLD_SECONDS))
    if self.progress >= 1 then
      self.fullSeconds = 0
      self.topBar:playCancelSfx()
    end
    return
  end
  self:showProgress(math.max(0, self.progress - dt / DRAIN_SECONDS))
  self.idleSeconds = self.idleSeconds + dt
  if self.idleSeconds >= PROMPT_SECONDS_AFTER_RELEASE then
    self:cancel()
  end
end

-- Shows the full hold for a moment, then leaves once
---@param dt number
function HoldToLeave:updateFullHold(dt)
  local isShownLongEnough = self.fullSeconds + dt >= SECONDS_SHOWN_FULL
  if isShownLongEnough and self.fullSeconds < SECONDS_SHOWN_FULL then
    self.leave()
  end
  self.fullSeconds = self.fullSeconds + dt
end

return HoldToLeave
