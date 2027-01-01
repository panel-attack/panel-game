local class = require("common.lib.class")
local UiElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local ImageContainer = require("client.src.ui.ImageContainer")
local inputManager = require("client.src.inputManager")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local InputPromptRenderer = require("client.src.graphics.InputPromptRenderer")

local WIDTH_SIZING = Layout.grow(100, 150)
local HEIGHT = 150
local DEVICE_ICON_SIZE = 64
local BORDER_WIDTH = 2

-- Visual UI element representing one player's input device assignment status
---@class PlayerInputDeviceSlot : UiElement
---@field playerNumber number Visual player index (1, 2, etc.)
---@field assignedDevice InputConfiguration? Input configuration if assigned, nil otherwise
---@field holdProgress number Current hold progress from 0-1
---@field pendingDeviceType string? Device type being held during assignment (keyboard/controller/touch)
---@field playerImage ImageContainer? Player number icon from theme
---@field deviceIcon UiElement Device icon showing keyboard/controller/touch type, hidden while no device is assigned or held
---@field deviceType string? Device type the icon shows
---@field isTargetedForTouch boolean True when mouse is hovering over this slot for touch assignment
---@field parentOverlay InputDeviceOverlay? Reference to parent overlay for accessing device configs
---@field popScale number Current scale for pop animation (1.0 = normal, >1.0 = enlarged)
---@field popAnimationSpeed number Speed of pop animation decay per second

---@param options {playerNumber: number, parentOverlay: InputDeviceOverlay, height: number?} 150 high when nil
local PlayerInputDeviceSlot = class(function(self, options)
  local playerNumber = options.playerNumber or options
  self.playerNumber = playerNumber
  self.assignedDevice = nil
  self.holdProgress = 0
  self.pendingDeviceType = nil
  self.isTargetedForTouch = false
  self.parentOverlay = options.parentOverlay
  self.popScale = 1.0
  self.maxPopScale = 1.12
  self.popAnimationSpeed = 1

  self:setLayoutRule("sizing", {horizontal = WIDTH_SIZING, vertical = Layout.fixed(options.height or HEIGHT)})

  self:createPlayerNumberImage()
  self:createDeviceIcon()
end, UiElement)

-- Sets the drawing color the progress of the way from one color to the other, without making a table each frame
---@param fromColor number[] red, green, blue and alpha at no progress
---@param toColor number[] red, green, blue and alpha at full progress
---@param progress number from 0 to 1
local function setColorBetween(fromColor, toColor, progress)
  GraphicsUtil.setColor(fromColor[1] + (toColor[1] - fromColor[1]) * progress, fromColor[2] + (toColor[2] - fromColor[2]) * progress,
                        fromColor[3] + (toColor[3] - fromColor[3]) * progress, fromColor[4] + (toColor[4] - fromColor[4]) * progress)
end

function PlayerInputDeviceSlot:drawSelf()
  love.graphics.push()

  if self.popScale ~= 1.0 then
    local centerX = self.layoutRect.width / 2
    local centerY = self.layoutRect.height / 2
    love.graphics.translate(centerX, centerY)
    love.graphics.scale(self.popScale, self.popScale)
    love.graphics.translate(-centerX, -centerY)
  end

  self:drawSlotBackground(self)
  self:drawSlotBorder(self)

  love.graphics.pop()
end

-- Draws the slot's shape along the middle of its border, which covers the edge of the fill as only lines are drawn smoothly
---@param slot PlayerInputDeviceSlot
---@param mode "fill"|"line"
local function drawSlotShape(slot, mode)
  local inset = BORDER_WIDTH / 2
  local cornerRadius = Layout.CORNER_RADIUS - inset
  love.graphics.rectangle(mode, inset, inset, slot.layoutRect.width - BORDER_WIDTH, slot.layoutRect.height - BORDER_WIDTH, cornerRadius,
                          cornerRadius)
end

-- Draws slot background with progress-based color transitions
---@param slot PlayerInputDeviceSlot
function PlayerInputDeviceSlot:drawSlotBackground(slot)
  local colors = GAME.theme.colors
  if self.assignedDevice then
    local color = colors.activeBackgroundColor
    GraphicsUtil.setColor(color[1], color[2], color[3], color[4])
  else
    setColorBetween(colors.inputSlotDefaultBackgroundColor, colors.inputSlotSelectedBackgroundColor, self.holdProgress or 0)
  end
  drawSlotShape(slot, "fill")
  GraphicsUtil.setColor(1, 1, 1, 1)
end

-- Draws slot border with progress-based color transitions
---@param slot PlayerInputDeviceSlot
function PlayerInputDeviceSlot:drawSlotBorder(slot)
  local colors = GAME.theme.colors
  local progress = self.holdProgress or 0
  if self.assignedDevice then
    progress = 1
  end
  setColorBetween(colors.inputSlotDefaultBorderColor, colors.inputSlotSelectedBorderColor, progress)
  love.graphics.setLineWidth(BORDER_WIDTH)
  drawSlotShape(slot, "line")
  love.graphics.setLineWidth(1)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

-- Creates the player number image from theme
function PlayerInputDeviceSlot:createPlayerNumberImage()
  local playerIcon = GAME.theme:getPlayerNumberIcon(self.playerNumber)
  assert(playerIcon, string.format("Missing player %d icon in current theme", self.playerNumber))

  self.playerImage = ImageContainer({
    image = playerIcon,
    layoutRules = {sizing = Layout.fixedSize(27, 21), floating = Layout.floatAt("centerTop", 0, 14)}
  })
  self:addChild(self.playerImage)
end

-- Sets the assigned device for this player slot
---@param config InputConfiguration? Input configuration or nil
function PlayerInputDeviceSlot:setAssignedDevice(config)
  self.assignedDevice = config
end

-- Creates the device icon, hidden until a device is assigned or held
function PlayerInputDeviceSlot:createDeviceIcon()
  local iconElement = UiElement({
    layoutRules = {
      sizing = Layout.fixedSize(DEVICE_ICON_SIZE, DEVICE_ICON_SIZE),
      floating = Layout.floatAt("centerCenter")
    }
  })

  -- Intentional override
  ---@diagnostic disable-next-line: duplicate-set-field
  iconElement.drawSelf = function(icon)
    -- a held device's icon fades in from 40% opacity with the hold, an assigned one is opaque
    local progress = self.holdProgress or 0
    local alpha
    if self.assignedDevice then
      alpha = 1
    else
      alpha = 0.4 + progress * 0.6
    end

    local centerX = icon.layoutRect.width / 2
    local centerY = icon.layoutRect.height / 2

    local controllerImageVariant = nil
    local deviceNumber = nil

    local assignedDevice = self.assignedDevice
    if assignedDevice then
      controllerImageVariant = assignedDevice.controllerImageVariant
      deviceNumber = assignedDevice.deviceNumber
    elseif self.pendingDeviceType and self.parentOverlay then
      for _, config in ipairs(inputManager:getAssignableDevices()) do
        if config.deviceType == self.pendingDeviceType then
          local state = self.parentOverlay.deviceState[config.id]
          if state and state.holdTime > 0 then
            controllerImageVariant = config.controllerImageVariant
            deviceNumber = config.deviceNumber
            break
          end
        end
      end
    end

    InputPromptRenderer.renderIconWithNumber(self.deviceType, centerX, centerY, DEVICE_ICON_SIZE, alpha, controllerImageVariant,
                                             deviceNumber)
  end

  iconElement:setVisibility(false)
  self.deviceIcon = iconElement
  self:addChild(iconElement)
end

-- Shows the device icon for the assigned device, or the one being held, and hides it while there is neither
function PlayerInputDeviceSlot:updateDeviceIcon()
  local deviceType = nil
  local assignedDevice = self.assignedDevice
  if assignedDevice and assignedDevice.deviceType then
    deviceType = assignedDevice.deviceType
  elseif self.pendingDeviceType and self.holdProgress > 0 then
    deviceType = self.pendingDeviceType
  end

  self.deviceType = deviceType
  self.deviceIcon:setVisibility(deviceType ~= nil)
end

-- Sets hold progress and pending device type for visual feedback
---@param progress number Hold progress from 0-1
---@param pendingDeviceType string? Device type being held (keyboard/controller/touch)
function PlayerInputDeviceSlot:setHoldProgress(progress, pendingDeviceType)
  self.holdProgress = math.max(0, math.min(1, progress))
  self.pendingDeviceType = pendingDeviceType
end

---@param isTarget boolean True when mouse is hovering over this slot
function PlayerInputDeviceSlot:setTouchTarget(isTarget)
  self.isTargetedForTouch = isTarget
end

---@param dt number Delta time in seconds
function PlayerInputDeviceSlot:updateSelf(dt)
  self:updateDeviceIcon()

  if self.popScale > 1.0 then
    self.popScale = self.popScale - (self.popAnimationSpeed * dt)
    if self.popScale < 1.0 then
      self.popScale = 1.0
    end
  end
end

-- Triggers pop animation when assignment completes
function PlayerInputDeviceSlot:triggerPopAnimation()
  self.popScale = self.maxPopScale
end

-- Checks if mouse cursor is over this player slot
---@return boolean True if mouse is over this slot
function PlayerInputDeviceSlot:isMouseOver()
  local mx, my = inputManager.mouse.x, inputManager.mouse.y
  local x, y = self:getScreenPos()
  return mx >= x and mx <= x + self.layoutRect.width and my >= y and my <= y + self.layoutRect.height
end

return PlayerInputDeviceSlot
