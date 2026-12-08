local Scene = require("client.src.scenes.Scene")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local consts = require("common.engine.consts")
local inputManager = require("client.src.inputManager")
local class = require("common.lib.class")
local InputConfigSlider = require("client.src.ui.InputConfigSlider")
local KeyBindingMenuItem = require("client.src.ui.KeyBindingMenuItem")
local InputSource = require("client.src.input.InputSource")
local Theme = require("client.src.mods.Theme")

-- Sometimes controllers register buttons as "pressed" even though they aren't. If they have been pressed longer than this they don't count.
local MAX_PRESS_DURATION = 0.5

-- Returns whether a key held for the given seconds was pressed recently enough to count
---@param pressDuration number
---@return boolean
local function isRecentPress(pressDuration)
  return pressDuration < MAX_PRESS_DURATION
end

-- Represents the state of the InputConfigMenu
-- NOT_SETTING: when we are not polling for a new key
-- SETTING_KEY_TRANSITION: skip a frame so we don't use the button activation key as the configured key
-- SETTING_KEY: currently polling for a single key
-- SETTING_ALL_KEYS: currently polling for all keys
local KEY_SETTING_STATE = { NOT_SETTING = nil, SETTING_KEY_TRANSITION = 1, SETTING_KEY = 2, SETTING_ALL_KEYS_TRANSITION = 3, SETTING_ALL_KEYS = 4 }

-- Scene for configuring input
---@class InputConfigMenu : Scene
local InputConfigMenu = class(
  function (self, sceneParams)
    self.music = "main"
    self.settingKey = false
    self.menu = nil
    self.backgroundImg = nil
    self.newInputsConfigured = inputManager.hasUnsavedChanges
    self.configIndex = 1

    self:loadUI()

    self:autoConfigureJoysticks()
    self:refreshUI()

    self:setSettingKeyState(KEY_SETTING_STATE.NOT_SETTING)

    inputManager:connectSignal("unconfiguredJoystickAdded", self, self.onUnconfiguredJoystickAdded)
    inputManager:connectSignal("joystickAddedOrRemoved", self, self.refreshUI)
  end,
  Scene
)

InputConfigMenu.name = "InputConfigMenu"

function InputConfigMenu:setSettingKeyState(keySettingState)
  self.settingKey = keySettingState ~= KEY_SETTING_STATE.NOT_SETTING
  self.settingKeyState = keySettingState
  self.menu:setEnabled(not self.settingKey)

  if self.backMenuItem then
    if self:allInputConfigurationsValid() then
      self.backMenuItem.backgroundColor = nil
    else
      self.backMenuItem.backgroundColor = GAME.theme.colors.incompleteConfigBackgroundColor
    end
  end
end

function InputConfigMenu:allInputConfigurationsValid()
  local result = true

  for _, config in ipairs(inputManager.inputConfigurations) do
    
    local isIncomplete = not config:isEmpty() and not config:isFullyConfigured()
    if isIncomplete then
      result = false
      break
    end
  end

  return result
end

function InputConfigMenu:getKeyDisplayName(key)
  local config = inputManager.inputConfigurations[self.configIndex]
  return config:getButtonDisplayName(key)
end

function InputConfigMenu:updateInputConfigMenuLabels()
  for i, key in ipairs(consts.KEY_NAMES) do
    local keyDisplayName = self:getKeyDisplayName(inputManager.inputConfigurations[self.configIndex][key])
    self:keyBindingRowForIndex(i):setBinding(keyDisplayName)
  end
end

-- The key binding row of the key at the index of consts.KEY_NAMES, after the slider at the menu's index 1
---@param index integer
---@return KeyBindingMenuItem
function InputConfigMenu:keyBindingRowForIndex(index)
  return self.menu.menuItems[index + 1]
end

-- Has the key binding row of the key at the index of consts.KEY_NAMES wait for its key with the selection on it, and the menu
-- wait for the key in the state
---@param index integer
---@param keySettingState integer KEY_SETTING_STATE.SETTING_KEY_TRANSITION or KEY_SETTING_STATE.SETTING_ALL_KEYS_TRANSITION
function InputConfigMenu:waitForKeyAt(index, keySettingState)
  self:keyBindingRowForIndex(index):setWaitingForKey(true)
  self.menu:setSelectedIndex(index + 1)
  self:setSettingKeyState(keySettingState)
end

function InputConfigMenu:updateKey(key, pressedKey, index)
  self:playValidationSfx()
  local config = inputManager.inputConfigurations[self.configIndex]
  inputManager:changeKeyBindingOnInputConfiguration(config, key, pressedKey)

  self:keyBindingRowForIndex(index):setWaitingForKey(false)

  self:refreshUI()
end

function InputConfigMenu:setKey(key, index)
  local pressedKey = next(inputManager.allKeys.isDown)
  if pressedKey then
    self:updateKey(key, pressedKey, index)
    self:setSettingKeyState(KEY_SETTING_STATE.NOT_SETTING)
  end
end

function InputConfigMenu:setAllKeys()
  local pressedKey = next(inputManager.allKeys.isDown)
  if pressedKey then
    self:updateKey(consts.KEY_NAMES[self.index], pressedKey, self.index)
    if self.index < #consts.KEY_NAMES then
      self.index = self.index + 1
      self:waitForKeyAt(self.index, KEY_SETTING_STATE.SETTING_ALL_KEYS_TRANSITION)
    else
      self:setSettingKeyState(KEY_SETTING_STATE.NOT_SETTING)
    end
  end
end

function InputConfigMenu:setKeyStart(key)
  self:playValidationSfx()
  self.key = key
  self.index = nil
  for i, k in ipairs(consts.KEY_NAMES) do
    if k == key then
      self.index = i
      break
    end
  end
  self:waitForKeyAt(self.index, KEY_SETTING_STATE.SETTING_KEY_TRANSITION)
end

function InputConfigMenu:setAllKeysStart()
  self:playValidationSfx()
  self.index = 1
  self:waitForKeyAt(self.index, KEY_SETTING_STATE.SETTING_ALL_KEYS_TRANSITION)
end

function InputConfigMenu:clearAllInputs()
  self:playValidationSfx()
  local config = inputManager.inputConfigurations[self.configIndex]
  inputManager:clearKeyBindingsOnInputConfiguration(config)
  self:refreshUI()
  self:setSettingKeyState(KEY_SETTING_STATE.NOT_SETTING)
end

function InputConfigMenu:resetToDefault(menuOptions)
  self:playValidationSfx()
  inputManager:setupDefaultKeyConfigurations()
  self:playMoveSfx()
  self.slider:setValue(1)
  self.configIndex = 1
  self:refreshUI()
  self:setSettingKeyState(KEY_SETTING_STATE.NOT_SETTING)
end

function InputConfigMenu:autoConfigureJoysticks()

  for _, joystick in ipairs(inputManager:getUnconfiguredJoysticks()) do
    local configIndex = inputManager:autoConfigureJoystick(joystick, true)

    if configIndex then
      self.newInputsConfigured = true

      self.configIndex = configIndex
      self.slider:setValue(configIndex)
      self:refreshUI()
    end
  end
end

-- Signal handler called when an unconfigured joystick is added
function InputConfigMenu:onUnconfiguredJoystickAdded(joystick)
  local configIndex = inputManager:autoConfigureJoystick(joystick, true)

  if configIndex then
    self.newInputsConfigured = true

    self.configIndex = configIndex
    self.slider:setValue(configIndex)
    self:refreshUI()
  end
end

function InputConfigMenu:createExitMenuFunction()
  return function ()
    local currentConfig = inputManager.inputConfigurations[self.configIndex]

    -- Check if current configuration is half-configured
    if not currentConfig:isEmpty() and not currentConfig:isFullyConfigured() then
      return
    end

    self:playValidationSfx()
    if inputManager.hasUnsavedChanges then
      inputManager:saveInputConfigurationMappings()
    end

    GAME.navigationStack:pop()
  end
end

function InputConfigMenu:loadUI()

  self.backgroundImg = themes[config.theme].images.bg_main

  local contentStack = ui.StackPanel({
    alignment = "top",
    layoutRules = {
      sizing = {horizontal = Layout.fixed(consts.CANVAS_WIDTH)},
      childAlignment = {x = "center"},
      floating = Layout.floatAt("centerCenter")
    }
  })

  local headerText = ui.Label.createBody({
    text = "config_input_welcome",
    fontSize = 16
  })
  contentStack:addElement(headerText)

  contentStack:addElement(ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 10)}
  }))

  self.newControllerLabel = ui.Label({
    text = "input_config_new_controller",
    fontName = Theme.FONT_NAMES.BODY,
    textColorName = Theme.TEXT_COLOR_NAMES.HIGHLIGHTED,
    fontSize = 14
  })
  self.newControllerLabel.isVisible = false
  contentStack:addElement(self.newControllerLabel)

  contentStack:addElement(ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 10)}
  }))

  local menuOptions = {}

  self.slider = InputConfigSlider({
    value = self.configIndex,
    onValueChange = function(slider)
      self.configIndex = slider.value
      self:refreshUI()
    end
  })
  menuOptions[1] = ui.SliderMenuItem({title = "configuration", slider = self.slider})

  for i, key in ipairs(consts.KEY_NAMES) do
    local keyDisplayName = self:getKeyDisplayName(inputManager.inputConfigurations[self.configIndex][key])
    local keyBindingItem = KeyBindingMenuItem({
      keyName = key,
      bindingText = keyDisplayName,
      onActivate = function()
        if not self.settingKey then
          self:setKeyStart(key)
        end
      end
    })
    menuOptions[#menuOptions + 1] = keyBindingItem
  end

  menuOptions[#menuOptions + 1] = ui.ButtonMenuItem({title = "op_all_keys", onClick = function() self:setAllKeysStart() end})
  menuOptions[#menuOptions + 1] = ui.ButtonMenuItem({title = "Clear All Inputs", translate = false,
                                                     onClick = function() self:clearAllInputs() end})
  menuOptions[#menuOptions + 1] = ui.ButtonMenuItem({title = "Reset Keys To Default", translate = false,
                                                     onClick = function() self:resetToDefault() end})

  self.backMenuItem = ui.ButtonMenuItem({title = "back", onClick = self:createExitMenuFunction()})
  menuOptions[#menuOptions + 1] = self.backMenuItem

  -- scrolls when its rows are taller than the room the screen leaves it
  self.menu = ui.Menu({
    menuItems = menuOptions,
    layoutRules = {sizing = {vertical = Layout.fixed(themes[config.theme].main_menu_max_height)}}
  })
  contentStack:addElement(self.menu)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)

  self.uiRoot:addChild(contentStack)
end

local NO_INPUT_SOURCES = {}

-- Nothing navigates the menu while it waits for the key to bind
---@return InputSource[]
function InputConfigMenu:getInputSources()
  if self.settingKey then
    return NO_INPUT_SOURCES
  end
  return Scene.getInputSources(self)
end

function InputConfigMenu:update(dt)

  if self.backgroundImg then
    self.backgroundImg:play(self.animator)
  end

  local noKeysHeld = tableUtils.first(inputManager.allKeys.isPressed, isRecentPress) == nil

  if self.settingKeyState == KEY_SETTING_STATE.SETTING_KEY_TRANSITION then
    if noKeysHeld then
      self:setSettingKeyState(KEY_SETTING_STATE.SETTING_KEY)
    end
  elseif self.settingKeyState == KEY_SETTING_STATE.SETTING_ALL_KEYS_TRANSITION then
    if noKeysHeld then
      self:setSettingKeyState(KEY_SETTING_STATE.SETTING_ALL_KEYS)
    end
  elseif self.settingKeyState == KEY_SETTING_STATE.SETTING_KEY then
    self:setKey(self.key, self.index)
  elseif self.settingKeyState == KEY_SETTING_STATE.SETTING_ALL_KEYS then
    self:setAllKeys()
  end
end

-- Shows the configurations and the bindings of the one picked as they are now; called on each change to them, and when a
-- joystick connects or disconnects, which renames the bindings to its buttons
function InputConfigMenu:refreshUI()
  self.slider:refresh()
  self.newControllerLabel.isVisible = self.newInputsConfigured
  self:updateInputConfigMenuLabels()
end

function InputConfigMenu:draw()
  themes[config.theme].images.bg_main:draw()
  self.uiRoot:draw()
end

return InputConfigMenu
