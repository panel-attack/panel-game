local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local Label = require(PATH .. ".Label")
local TextButton = require(PATH .. ".TextButton")
local Layout = require(PATH .. ".Layout")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local class = require("common.lib.class")

-- Lays out a row of the input configuration that binds a key to one of the game's inputs, showing the bound key at its right.
---@class KeyBindingMenuItem : MenuItem
local KeyBindingMenuItem = class(function(self, options)
  self.settingKey = false
  self.keyName = options and options.keyName or nil
  self.onActivate = options and options.onActivate or nil
end, MenuItem)

KeyBindingMenuItem.TYPE = "KeyBindingMenuItem"
KeyBindingMenuItem.uiStyle = "KeyBindingMenuItem"

--- Creates a KeyBindingMenuItem with key name label and binding button
---@param options table Options table with keyName, bindingText, onActivate
---@return KeyBindingMenuItem
function KeyBindingMenuItem.create(options)
  assert(options.keyName ~= nil)
  assert(options.bindingText ~= nil)

  local BUTTON_WIDTH = 120
  local SPACE_BETWEEN = 16

  local menuItem = KeyBindingMenuItem(options)

  local keyLabel = Label.createBody({
    text = string.lower(options.keyName),
    fontSize = 12,
    layoutRules = {sizing = {horizontal = Layout.fixed(224)}}
  })

  local bindingButton = TextButton({
    label = Label.createBody({
      text = options.bindingText,
      translate = false,
      fontSize = 12
    }),
    onClick = options.onActivate,
    layoutRules = {sizing = {horizontal = Layout.fixed(BUTTON_WIDTH)}}
  })

  menuItem.keyLabel = keyLabel
  menuItem.bindingButton = bindingButton

  menuItem:setLayoutRule("childGap", SPACE_BETWEEN)
  menuItem:setLayoutRule("childAlignment", {y = "center"})

  menuItem:addChild(keyLabel)
  menuItem:addChild(bindingButton)

  return menuItem
end

--- Sets the binding text displayed on the button
---@param text string The binding text to display
function KeyBindingMenuItem:setBinding(text)
  if self.bindingButton and self.bindingButton.label then
    self.bindingButton.label:setText(text, nil, false)
  end
end

--- Sets whether this item is currently setting a key
---@param setting boolean True if actively setting a key
function KeyBindingMenuItem:setSettingKey(setting)
  self.settingKey = setting
end

-- Draws the row's UI style file, which shows whether the row is selected, and while the row waits for a key the pulsing box
-- around its binding button
function KeyBindingMenuItem:drawSelf()
  self:drawUIStyle()
  if self.settingKey then
    local baseOpacity = 0.15
    local settingKeyAdditionalOpacity = 0.5
    local fillOpacity = (math.cos(6 * love.timer.getTime()) + 1) / 16 + baseOpacity + settingKeyAdditionalOpacity
    local borderOpacity = (math.cos(6 * love.timer.getTime()) + 1) / 4 + baseOpacity + settingKeyAdditionalOpacity

    local buttonRect = self.bindingButton.layoutRect
    local bgColor = GAME.theme.colors.menuSelectedBackgroundColor
    local borderColor = GAME.theme.colors.menuSelectedBorderColor
    GraphicsUtil.drawRectangle("fill", buttonRect.x, buttonRect.y, buttonRect.width, buttonRect.height,
      bgColor[1], bgColor[2], bgColor[3], fillOpacity)
    GraphicsUtil.drawRectangle("line", buttonRect.x, buttonRect.y, buttonRect.width, buttonRect.height,
      borderColor[1], borderColor[2], borderColor[3], borderOpacity)
  end
end

-- The item focuses its binding button
---@return UiElement
function KeyBindingMenuItem:getControl()
  return self.bindingButton
end

return KeyBindingMenuItem
