local class = require("common.lib.class")
local UiElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local Label = require("client.src.ui.Label")
local PillMenuItem = require("client.src.ui.PillMenuItem")
local PlayerInputDeviceSlot = require("client.src.scenes.components.PlayerInputDeviceSlot")
local inputManager = require("client.src.inputManager")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")
local UIKeyPress = require("client.src.input.UIKeyPress")
local Theme = require("client.src.mods.Theme")

local HOLD_THRESHOLD = 0.25
local AUTO_CLOSE_DELAY = 0.25
---@class InputDeviceCardSizes
---@field padding number
---@field gap number
---@field titleFontSize integer
---@field slotHeight number
---@type InputDeviceCardSizes
local CARD_SIZES = {padding = 26, gap = 18, titleFontSize = 28, slotHeight = 150}
---@type InputDeviceCardSizes
local SHORT_CARD_SIZES = {padding = 14, gap = 10, titleFontSize = 20, slotHeight = 110}
local LEAST_CANVAS_HEIGHT_FOR_FULL_CARD = 440
local SLOT_GAP = 20
local LEAST_CARD_MARGIN = 12
local MOST_CARD_WIDTH = 712
local LINE_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}

-- Modal overlay that blocks game start until all local players have assigned input devices using hold-to-confirm interaction
---@class InputDeviceOverlay : UiElement
---@field players Player[] Reference to players that can reassign their input device with this overlay
---@field holdThreshold number Duration in seconds required to confirm assignment (default 0.25)
---@field active boolean True when overlay is open and processing input
---@field playerSlots PlayerInputDeviceSlot[] Array of player slot UI elements
---@field deviceState table<string, {confirmTriggered:boolean, holdTime:number}> Tracks hold state per device
---@field touchTargetSlot PlayerInputDeviceSlot? Slot where touch started (locked for duration of touch)
---@field autoCloseTimer number Timer for auto-closing after all assignments complete
---@field escapeHoldTime number Duration escape key has been held
---@field onClose fun()? Callback invoked when overlay closes
---@field onCancel fun()? Callback invoked when user cancels overlay
---@field titleLabel Label Title text element
---@field subtitleLabel Label Subtitle text element
---@field slotsContainer UiElement Container for player slots
---@field backButton PillMenuItem Button to exit input configuration
---@field card UiElement holds everything the overlay shows
---@field cardSizes InputDeviceCardSizes those the card is made in
---@field cancelHintLabel Label Hint text for escape key to cancel

---@class InputDeviceOverlayOptions
---@field players Player[] Reference to players that may be eligible for reassigning their input device with this overlay
---@field holdThreshold number?
---@field onClose fun()?
---@field onCancel fun()? Callback when user presses back/cancel

---@class InputDeviceOverlay
---@operator call(InputDeviceOverlayOptions): InputDeviceOverlay
local InputDeviceOverlay = class(
---@param self InputDeviceOverlay
---@param options InputDeviceOverlayOptions
function(self, options)
  options = options or {}
  self.players = {}

  for _, player in ipairs(options.players) do
    if player.isLocal and player.human then
      self.players[#self.players+1] = player
    end
  end

  self.holdThreshold = options.holdThreshold or HOLD_THRESHOLD
  self.onClose = options.onClose
  self.onCancel = options.onCancel

  self.active = false
  self.playerSlots = {}
  self.deviceState = {}
  self.touchTargetSlot = nil
  self.autoCloseTimer = 0
  self.escapeHoldTime = 0
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.GROW})
  self:setLayoutRule("floating", Layout.floatAt("leftTop"))
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self:setLayoutRule("padding", Layout.padding(LEAST_CARD_MARGIN))
  self:setVisibility(false)

  self:fitCanvas()
end, UiElement, "InputDeviceOverlay")

---@param config InputConfiguration Input configuration object
---@return number? maxDuration Maximum hold duration across all checked keys
local function getHoldDurationForInputConfiguration(config)
  local maxDuration = 0

  for _, alias in ipairs(consts.KEY_NAMES) do
    local duration = config.isPressed[alias]
    if duration and duration > maxDuration then
      maxDuration = duration
    end
  end

  return maxDuration
end


-- Makes the card in the sizes that fit the canvas's height, in place of one made for another, showing the same devices
function InputDeviceOverlay:fitCanvas()
  local _, canvasHeight = GAME:getCanvasSize()
  local sizes = CARD_SIZES
  if canvasHeight < LEAST_CANVAS_HEIGHT_FOR_FULL_CARD then
    sizes = SHORT_CARD_SIZES
  end
  if sizes == self.cardSizes then
    return
  end
  self.cardSizes = sizes
  while #self.children > 0 do
    self.children[1]:detach()
  end
  self:buildUi()
  if self.active then
    self:clearTouchTarget()
    self:buildPlayerSlots()
  end
end

-- Builds the main UI elements for the overlay
function InputDeviceOverlay:buildUi()
  local sizes = self.cardSizes
  self.titleLabel = Label({text = "hold_button_device", fontSize = sizes.titleFontSize, wraps = true, textAlign = "center",
                           layoutRules = {sizing = LINE_SIZING}}, Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL)
  self.subtitleLabel = Label({text = "or_touch_player_slot", fontSize = 17, wraps = true, textAlign = "center",
                              layoutRules = {sizing = LINE_SIZING}}, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  self.slotsContainer = UiElement({layoutRules = {sizing = LINE_SIZING, childGap = SLOT_GAP, childAlignment = Layout.CENTER}})
  self.backButton = PillMenuItem.create(loc("leave"), function()
    self:onBackPressed()
  end)
  self.card = UiElement({layoutRules = {
    layoutDirection = "topToBottom", childAlignment = Layout.CENTER_HORIZONTALLY, childGap = sizes.gap,
    padding = Layout.padding(sizes.padding), sizing = {horizontal = Layout.grow(nil, MOST_CARD_WIDTH), vertical = Layout.FIT}
  }})
  self.card.uiStyle = "InputDeviceCard"
  for _, element in ipairs({self.titleLabel, self.subtitleLabel, self.slotsContainer, self.backButton}) do
    self.card:addChild(element)
  end
  self:addChild(self.card)
end

---@return Player[] localHumanPlayers Array of local human players
function InputDeviceOverlay:getLocalPlayers()
  return self.players
end

-- Gets the next player that needs device assignment
---@return Player? player Next unassigned player or nil if all assigned
function InputDeviceOverlay:getNextUnassignedPlayer()
  for _, player in ipairs(self:getLocalPlayers()) do
    if not player:hasInputConfiguration() then
      return player
    end
  end
  return nil
end

---@return PlayerInputDeviceSlot? slot Player slot under mouse cursor or nil
function InputDeviceOverlay:getPlayerSlotForTouch()
  for _, slot in ipairs(self.playerSlots) do
    if slot:isMouseOver() then
      return slot
    end
  end
  return nil
end

function InputDeviceOverlay:buildPlayerSlots()
  self.playerSlots = {}
  while #self.slotsContainer.children > 0 do
    self.slotsContainer.children[1]:detach()
  end

  local players = self:getLocalPlayers()
  for i, player in ipairs(players) do
    local slot = PlayerInputDeviceSlot({playerNumber = i, parentOverlay = self, height = self.cardSizes.slotHeight})
    self.playerSlots[i] = slot
    self.slotsContainer:addChild(slot)

    local assignedInputConfig = player.inputConfiguration
    if assignedInputConfig then
      slot:setAssignedDevice(assignedInputConfig)
    end
  end
end

function InputDeviceOverlay:updatePlayerSlots()
  if not self.playerSlots then
    return
  end

  for i, slot in ipairs(self.playerSlots) do
    if slot and slot.setAssignedDevice then
      local players = self:getLocalPlayers()
      if players then
        local player = players[i]
        if player then
          local assignedInputConfig = player.inputConfiguration
          slot:setAssignedDevice(assignedInputConfig)
        end
      end
    end
  end
end




-- Assigns a device to a player and plays feedback
---@param inputConfig InputConfiguration Input configuration to assign
---@param targetPlayer Player? Player to assign to, or nil to assign to next unassigned player
function InputDeviceOverlay:assignDevice(inputConfig, targetPlayer)
  assert(inputConfig, "config is required")

  if not targetPlayer then
    targetPlayer = self:getNextUnassignedPlayer()
  end

  if not targetPlayer then
    return
  end

  if targetPlayer.inputConfiguration ~= inputConfig then
    targetPlayer:unrestrictInputs()
    targetPlayer:restrictInputs(inputConfig)
  end

  self:playValidationSfx()
  self:updatePlayerSlots()

  for i, player in ipairs(self.players) do
    if player == targetPlayer and self.playerSlots[i] then
      self.playerSlots[i]:triggerPopAnimation()
      break
    end
  end

  if self:allPlayersAssigned() then
    self.autoCloseTimer = AUTO_CLOSE_DELAY
  end
end

---@return boolean # true if all players are assigned, false otherwise
function InputDeviceOverlay:allPlayersAssigned()
  for _, player in ipairs(self.players) do
    if not player:hasInputConfiguration() then
      return false
    end
  end

  return true
end

-- Processes hold input for a configuration device
---@param config InputConfiguration Input configuration for controller/keyboard
---@param dt number Delta time in seconds
function InputDeviceOverlay:processConfigHold(config, dt)
  assert(config, "Config is required")
  assert(type(dt) == "number", "dt must be numeric")

  if config.claimed == true then
    return
  end

  local state = self.deviceState[config.id]
  if not state then
    state = {confirmTriggered = false, holdTime = 0}
    self.deviceState[config.id] = state
  end

  local confirmDuration = getHoldDurationForInputConfiguration(config)
  if confirmDuration and confirmDuration > 0 then
    state.holdTime = confirmDuration
  else
    state.holdTime = 0
  end

  -- the next open slot shows the hold progress, and holding to join resets the hold to leave
  local progress = math.min(state.holdTime / self.holdThreshold, 1)
  for i, slot in ipairs(self.playerSlots) do
    if not slot.assignedDevice and progress > 0 then
      self.escapeHoldTime = 0
      slot:setHoldProgress(progress, config.deviceType)
      break
    end
  end

  if state.holdTime >= self.holdThreshold and not state.confirmTriggered then
    self:assignDevice(config)
    state.confirmTriggered = true
  elseif state.holdTime < self.holdThreshold then
    state.confirmTriggered = false
  end
end


-- Updates touch hold state and visual feedback
---@param dt number Delta time in seconds
function InputDeviceOverlay:updateTouchHold(dt)
  local touchDescriptor = self:getTouchDescriptor()
  local holding = self:isMouseHolding()
  if holding then
    self:processTouchHold(dt, touchDescriptor)
  else
    self:clearTouchTarget()
  end
end

-- Checks if mouse is currently being held down
---@return boolean # True if mouse button 1 is held
function InputDeviceOverlay:isMouseHolding()
  local mousePressed = inputManager.mouse.isPressed[1]
  local mouseDown = inputManager.mouse.isDown[1]
  return (type(mousePressed) == "number" and mousePressed > 0) or type(mouseDown) == "number"
end

-- Checks if touch device is already assigned to any player
---@param touchConfig InputConfiguration Touch input configuration
---@return boolean # True if touch is already assigned
function InputDeviceOverlay:isTouchAlreadyAssigned(touchConfig)
  assert(touchConfig.deviceType == "touch", "Checked device is not a touch device")

  if touchConfig.claimed then
    for _, player in ipairs(self.players) do
      if touchConfig.player == player and player.inputConfiguration == touchConfig then
        return true
      end
    end
  end

  return false
end

-- Processes touch hold logic when mouse is held down
---@param dt number Delta time in seconds
---@param touchConfig InputConfiguration Touch input configuration
function InputDeviceOverlay:processTouchHold(dt, touchConfig)
  if self:isTouchAlreadyAssigned(touchConfig) then
    self:clearTouchTarget()
    return
  end

  -- Lock to initial slot where touch started
  local touchTargetSlot = self.touchTargetSlot
  if not touchTargetSlot then
    local slotUnderMouse = self:getPlayerSlotForTouch()
    if not slotUnderMouse then
      self:clearTouchTarget()
      return
    end
    touchTargetSlot = slotUnderMouse
    self.touchTargetSlot = touchTargetSlot
    touchTargetSlot:setTouchTarget(true)
  end

  local state = self.deviceState[touchConfig.id]
  if not state then
    state = {confirmTriggered = false, holdTime = 0}
    self.deviceState[touchConfig.id] = state
  end

  state.holdTime = state.holdTime + dt
  self.escapeHoldTime = 0

  local progress = math.min(state.holdTime / self.holdThreshold, 1)
  touchTargetSlot:setHoldProgress(progress, "touch")

  if state.holdTime >= self.holdThreshold and not state.confirmTriggered then
    self:assignTouchToSlot(touchConfig, touchTargetSlot)
    state.confirmTriggered = true
  elseif state.holdTime < self.holdThreshold then
    state.confirmTriggered = false
  end
end



-- Assigns touch device to specific slot
---@param touchConfig InputConfiguration Touch input configuration
---@param targetSlot PlayerInputDeviceSlot Slot to assign touch to
function InputDeviceOverlay:assignTouchToSlot(touchConfig, targetSlot)
  local players = self:getLocalPlayers()
  for i, slot in ipairs(self.playerSlots) do
    if slot == targetSlot then
      local targetPlayer = players[i]
      if targetPlayer then
        self:assignDevice(touchConfig, targetPlayer)
      end
      break
    end
  end
end

function InputDeviceOverlay:clearTouchTarget()
  local touchTargetSlot = self.touchTargetSlot
  if touchTargetSlot then
    touchTargetSlot:setTouchTarget(false)
    touchTargetSlot:setHoldProgress(0, nil)
    self.touchTargetSlot = nil
  end
  local state = self.deviceState[self:getTouchDescriptor().id]
  if state then
    state.holdTime = 0
    state.confirmTriggered = false
  end
end

-- Returns the touch configuration, which is always assignable
---@return InputConfiguration touchInputConfig
function InputDeviceOverlay:getTouchDescriptor()
  return inputManager.getTouchInputConfiguration()
end

---@param dt number Delta time in seconds
function InputDeviceOverlay:updateSelf(dt)
  for _, slot in ipairs(self.playerSlots) do
    if not slot.assignedDevice then
      slot:setHoldProgress(0, nil)
    end
  end

  for _, config in ipairs(inputManager.inputConfigurations) do
    if not config:isEmpty() then
      self:processConfigHold(config, dt)
    end
  end

  self:updateTouchHold(dt)

  if self.autoCloseTimer > 0 then
    self.autoCloseTimer = self.autoCloseTimer - dt
    if self.autoCloseTimer <= 0 then
      self:close()
    end
  end
end

function InputDeviceOverlay:openInputDeviceOverlayIfNeeded()
  if self.active then
    return
  end

  if #self.players == 0 then
    return
  end

  if not self:allPlayersAssigned() then
    self:open()
  end
end

-- Opens the overlay with every assignment released when a device no local player has is used,
-- for scenes where only a player's own device does anything
function InputDeviceOverlay:openIfUnassignedDeviceUsed()
  if self.active then
    return
  end

  if inputManager:checkForUnassignedConfigurationInputs(self.players) then
    self:openWithAssignmentsReleased()
  end
end

-- Releases every local player's input device and opens the overlay to pick them again
function InputDeviceOverlay:openWithAssignmentsReleased()
  for _, player in ipairs(self.players) do
    player:unrestrictInputs()
  end
  self:open()
end

function InputDeviceOverlay:drawSelf()
  if not self.active then
    return
  end

  local bgColor = GAME.theme.colors.darkTransparentBackgroundColor
  GraphicsUtil.setColor(bgColor[1], bgColor[2], bgColor[3], bgColor[4])
  GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

function InputDeviceOverlay:open()
  self.deviceState = {}
  self.touchTargetSlot = nil
  self.autoCloseTimer = 0
  self.active = true
  self:setVisibility(true)
  self:takePressesOver(self.parent)

  self:buildPlayerSlots()
end

function InputDeviceOverlay:close()
  if not self.active then
    return
  end

  self.active = false
  self:setVisibility(false)
  self:clearTouchTarget()
  self.autoCloseTimer = 0
  self:givePressesBack()
  inputManager:ignoreHeldKeysUntilReleased()

  local onClose = self.onClose
  if onClose then
    onClose()
  end
end

---@return boolean # True if overlay is currently active
function InputDeviceOverlay:isActive()
  return self.active
end

-- Handles back button press - closes overlay and invokes cancel callback
function InputDeviceOverlay:onBackPressed()
  self:playCancelSfx()
  self:close()
  local onCancel = self.onCancel
  if onCancel then
    onCancel()
  end
end

---@return boolean? # True to block touch event propagation
function InputDeviceOverlay:onTouch()
  if self.active then
    return true
  end
end

---@return boolean? # True to block release event propagation
function InputDeviceOverlay:onRelease()
  if self.active then
    return true
  end
end

---Holding back for the hold threshold cancels the overlay. While it is open no press goes past it.
---@param inputSource InputSource
---@param dt number
---@return boolean
function InputDeviceOverlay:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.BACK) then
    self.escapeHoldTime = self.escapeHoldTime + dt
  elseif inputSource:isHeld(UIKeyPress.BACK) and self.escapeHoldTime > 0 then
    self.escapeHoldTime = self.escapeHoldTime + dt
    if self.escapeHoldTime >= self.holdThreshold then
      self:onBackPressed()
      self.escapeHoldTime = 0
    end
  else
    self.escapeHoldTime = 0
  end
  return true
end

return InputDeviceOverlay
