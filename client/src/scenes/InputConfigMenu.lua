local Scene = require("client.src.scenes.Scene")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local consts = require("common.engine.consts")
local inputManager = require("client.src.inputManager")
local class = require("common.lib.class")
local KeyBindingMenuItem = require("client.src.ui.KeyBindingMenuItem")
local InputSource = require("client.src.input.InputSource")
local Theme = require("client.src.mods.Theme")

-- Sometimes controllers register buttons as "pressed" even though they aren't. If they have been pressed longer than this they don't count.
local MAX_PRESS_DURATION = 0.5
-- the width of the menu of the configuration row, the key rows and the buttons under them
local MENU_WIDTH = 520
-- the height of that menu, which scrolls its rows in it, down to near the screen's bottom
local MENU_HEIGHT = 600
-- the room between two rows of the menu
local MENU_ROW_GAP = 6
-- the room above the description at the top of the screen
local TOP_MARGIN = 24
-- the height of the configuration row's group of choices
local CONFIGURATION_GROUP_HEIGHT = 40
-- the width and height of the mark on the choice of a configuration that has some of its keys bound but not all
local INCOMPLETE_MARK_SIZE = 14
-- what the configuration row says the picked configuration is when no device has it
local EMPTY_CONFIGURATION_NAME = "Empty Slot"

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
local KEY_SETTING_STATE = {
  NOT_SETTING = nil, SETTING_KEY_TRANSITION = 1, SETTING_KEY = 2, SETTING_ALL_KEYS_TRANSITION = 3, SETTING_ALL_KEYS = 4
}

-- A configuration the configuration row offers to pick
---@class ConfigurationChoice
---@field configIndex integer the configuration's index in inputManager.inputConfigurations
---@field image love.Texture the icon of its device, or the add icon for the next empty configuration
---@field isIncomplete boolean whether it has some of its keys bound but not all

-- Returns the configurations to offer, in their order: each that a device other than touch has, and the first empty one to add
---@return ConfigurationChoice[]
local function getConfigurationChoices()
  local choices = {}
  local hasEmptyChoice = false
  for configIndex, configuration in ipairs(inputManager.inputConfigurations) do
    if configuration:isEmpty() then
      if not hasEmptyChoice then
        hasEmptyChoice = true
        choices[#choices + 1] = {configIndex = configIndex, image = GAME.theme:getInputPromptIcon("controller_add"), isIncomplete = false}
      end
    elseif configuration.deviceType and configuration.deviceType ~= "touch" then
      local image = GAME.theme:getSpecificInputIcon(configuration.deviceType, configuration.controllerImageVariant)
      if image then
        choices[#choices + 1] = {configIndex = configIndex, image = image, isIncomplete = not configuration:isFullyConfigured()}
      end
    end
  end
  return choices
end

-- Returns whether the two lists offer the same configurations drawn the same way
---@param choices ConfigurationChoice[]
---@param otherChoices ConfigurationChoice[]
---@return boolean
local function isSameChoices(choices, otherChoices)
  if #choices ~= #otherChoices then
    return false
  end
  for i, choice in ipairs(choices) do
    local other = otherChoices[i]
    if choice.configIndex ~= other.configIndex or choice.image ~= other.image or choice.isIncomplete ~= other.isIncomplete then
      return false
    end
  end
  return true
end

-- Returns the button group choice drawn as the configuration's icon, marked when the configuration is incomplete
---@param choice ConfigurationChoice
---@return MenuButtonGroupChoice
local function createConfigurationChoiceButton(choice)
  local button = ui.MenuButtonGroupChoice({image = choice.image})
  if choice.isIncomplete then
    button:addChild(ui.ImageContainer({
      image = GAME.theme:getInputPromptIcon("controller_error"),
      layoutRules = {
        sizing = Layout.fixedSize(INCOMPLETE_MARK_SIZE, INCOMPLETE_MARK_SIZE),
        floating = Layout.floatAt("rightBottom", -3, -3)
      }
    }))
  end
  return button
end

-- Returns a button group choice for each of the configurations, and the index of each in inputManager.inputConfigurations
---@param choices ConfigurationChoice[]
---@return MenuButtonGroupChoice[] buttons
---@return integer[] values
local function createConfigurationChoiceButtons(choices)
  local buttons, values = {}, {}
  for i, choice in ipairs(choices) do
    buttons[i] = createConfigurationChoiceButton(choice)
    values[i] = choice.configIndex
  end
  return buttons, values
end

-- Returns the place among the choices of the configuration at the index, the first choice's when none is
---@param choices ConfigurationChoice[]
---@param configIndex integer
---@return integer
local function findChoiceOf(choices, configIndex)
  for i, choice in ipairs(choices) do
    if choice.configIndex == configIndex then
      return i
    end
  end
  return 1
end

-- Scene for configuring input
---@class InputConfigMenu : Scene
---@field configurationGroup MenuButtonGroup the configurations to pick from, the picked one the one the key rows bind
---@field configurationRow ButtonGroupMenuItem the row of the configurations, with the picked one's device name under its title
---@field configurationChoices ConfigurationChoice[] the configurations the group offers, in its choices' order
---@field buttonRow ButtonRowMenuItem the buttons under the key rows
---@field backButton ButtonMenuItem leaves the screen, warning while a configuration is incomplete
local InputConfigMenu = class(
  function (self, sceneParams)
    self.music = "main"
    self.settingKey = false
    self.menu = nil
    self.backgroundImg = nil
    self.newInputsConfigured = inputManager.hasUnsavedChanges
    self.configIndex = 1
    self.configurationChoices = {}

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

-- The key binding row of the key at the index of consts.KEY_NAMES, after the configuration row at the menu's index 1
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

function InputConfigMenu:resetToDefault()
  self:playValidationSfx()
  inputManager:setupDefaultKeyConfigurations()
  self:playMoveSfx()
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
    self:refreshUI()
  end
end

-- Leaves the screen, saving the configurations if they changed, unless the picked configuration has some of its keys bound
-- but not all
function InputConfigMenu:exit()
  local currentConfig = inputManager.inputConfigurations[self.configIndex]

  if not currentConfig:isEmpty() and not currentConfig:isFullyConfigured() then
    return
  end

  self:playValidationSfx()
  if inputManager.hasUnsavedChanges then
    inputManager:saveInputConfigurationMappings()
  end

  GAME.navigationStack:pop()
end

-- Returns the row of the configurations to pick from, with the picked one's device name under its title
---@return ButtonGroupMenuItem
function InputConfigMenu:createConfigurationRow()
  self.configurationChoices = getConfigurationChoices()
  local pickedIndex = findChoiceOf(self.configurationChoices, self.configIndex)
  self.configIndex = self.configurationChoices[pickedIndex].configIndex
  local buttons, values = createConfigurationChoiceButtons(self.configurationChoices)
  self.configurationGroup = ui.MenuButtonGroup({
    buttons = buttons,
    values = values,
    selectedIndex = pickedIndex,
    height = CONFIGURATION_GROUP_HEIGHT,
    onChange = function(group, configIndex)
      self.configIndex = configIndex
      self:refreshUI()
    end
  })
  self.configurationRow = ui.ButtonGroupMenuItem({
    title = "configuration",
    subtitle = EMPTY_CONFIGURATION_NAME,
    translateSubtitle = false,
    buttonGroup = self.configurationGroup
  })
  return self.configurationRow
end

-- Returns a button for the row under the key rows
---@param title string localization key of the button's title
---@param onClick fun()
---@return ButtonMenuItem
local function createButton(title, onClick)
  return ui.ButtonMenuItem.createForButtonRow({title = title, onClick = onClick})
end

-- Returns the row of the buttons under the key rows
---@return ButtonRowMenuItem
function InputConfigMenu:createButtonRow()
  self.backButton = createButton("back", function() self:exit() end)
  self.buttonRow = ui.ButtonRowMenuItem({buttons = {
    createButton("op_all_keys", function() self:setAllKeysStart() end),
    createButton("input_clear_all", function() self:clearAllInputs() end),
    createButton("input_reset_to_default", function() self:resetToDefault() end),
    self.backButton
  }})
  return self.buttonRow
end

function InputConfigMenu:loadUI()

  self.backgroundImg = themes[config.theme].images.bg_main

  local contentStack = ui.StackPanel({
    alignment = "top",
    layoutRules = {
      sizing = {horizontal = Layout.fixed(consts.CANVAS_WIDTH)},
      childAlignment = {x = "center"},
      floating = Layout.floatAt("centerTop", 0, TOP_MARGIN)
    }
  })

  local headerText = ui.Label({
    text = "config_input_welcome",
    fontName = Theme.FONT_NAMES.BODY,
    textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE,
    fontSize = 18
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

  ---@type MenuItem[]
  local menuItems = {self:createConfigurationRow()}

  for _, key in ipairs(consts.KEY_NAMES) do
    local keyDisplayName = self:getKeyDisplayName(inputManager.inputConfigurations[self.configIndex][key])
    menuItems[#menuItems + 1] = KeyBindingMenuItem({
      keyName = key,
      bindingText = keyDisplayName,
      onActivate = function()
        if not self.settingKey then
          self:setKeyStart(key)
        end
      end
    })
  end

  menuItems[#menuItems + 1] = self:createButtonRow()

  self.menu = ui.Menu({
    menuItems = menuItems,
    supportsBackButton = false,
    layoutRules = {sizing = {horizontal = Layout.fixed(MENU_WIDTH), vertical = Layout.fixed(MENU_HEIGHT)}, childGap = MENU_ROW_GAP}
  })
  self.menu.back = function()
    self:exit()
  end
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

-- Offers the configurations as they are now, building the choices again only when what they offer changed, and picks the one
-- the key rows bind, or the first when that is no longer offered
function InputConfigMenu:refreshConfigurationChoices()
  local choices = getConfigurationChoices()
  local pickedIndex = findChoiceOf(choices, self.configIndex)
  self.configIndex = choices[pickedIndex].configIndex

  local group = self.configurationGroup
  if not isSameChoices(choices, self.configurationChoices) then
    self.configurationChoices = choices
    local buttons, values = createConfigurationChoiceButtons(choices)
    group:setButtons(buttons, values, pickedIndex)
  elseif group.selectedIndex ~= pickedIndex then
    group:buttonClicked(group.buttons[pickedIndex])
  end

  local configuration = inputManager.inputConfigurations[self.configIndex]
  local deviceName = not configuration:isEmpty() and configuration.deviceName or EMPTY_CONFIGURATION_NAME
  self.configurationRow.subtitle:setText(deviceName, nil, false)
end

-- Shows the configurations and the bindings of the one picked as they are now, and has Back warn while one is incomplete;
-- called on each change to them, and when a joystick connects or disconnects, which renames the bindings to its buttons
function InputConfigMenu:refreshUI()
  self:refreshConfigurationChoices()
  self.newControllerLabel.isVisible = self.newInputsConfigured
  self:updateInputConfigMenuLabels()
  self.backButton:setWarning(not self:allInputConfigurationsValid())
end

function InputConfigMenu:draw()
  themes[config.theme].images.bg_main:draw()
  self.uiRoot:draw()
end

return InputConfigMenu
