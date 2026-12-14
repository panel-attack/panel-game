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
local UIKeyPress = require("client.src.input.UIKeyPress")

-- Sometimes controllers register buttons as "pressed" even though they aren't. If they have been pressed longer than this they don't count.
local MAX_PRESS_DURATION = 0.5
local HEADING_ROOM_ABOVE = 16
local KEYS_LAYOUT_RULES = {
  sizing = {horizontal = Layout.GROW, vertical = Layout.GROW},
  padding = {left = 0, right = 0, top = 0, bottom = ui.MenuPage.ROOM_BELOW_ROWS},
  childGap = ui.MenuPage.ROW_GAP
}
local HEADER_LAYOUT_RULES = {
  sizing = {horizontal = Layout.GROW},
  layoutDirection = "topToBottom",
  childGap = ui.MenuPage.ROW_GAP,
  childAlignment = Layout.CENTER_HORIZONTALLY
}
-- the height of the configuration row's group of choices
local CONFIGURATION_GROUP_HEIGHT = 40
-- the width and height of the mark on the choice of a configuration that has some of its keys bound but not all
local INCOMPLETE_MARK_SIZE = 14
local INCOMPLETE_MARK_INSET = 3
local NEW_CONTROLLER_FONT_SIZE = 14
local EMPTY_CONFIGURATION_NAME = "input_config_empty_slot"

-- The key rows under each heading, in the order of consts.KEY_NAMES
local SECTIONS = {
  {heading = "input_section_moving", keyNames = {"Up", "Down", "Left", "Right"}},
  {heading = "input_section_actions", keyNames = {"Swap1", "Swap2", "TauntUp", "TauntDown"}},
  {heading = "input_section_other", keyNames = {"Raise1", "Raise2", "Start"}},
}
-- localization keys of what each input that does more than play also does, in menus or puzzles
local KEY_SUBTITLES = {
  Swap1 = "swap1_sub", Swap2 = "swap2_sub", TauntUp = "tauntup_sub", Raise1 = "raise1_sub", Raise2 = "raise2_sub",
}
-- the parts of the screen, from the top, which up and down move the presses between
local PARTS = {CONFIGURATION = 1, BUTTONS = 2, KEYS = 3}
local LAST_PART = PARTS.KEYS

-- Returns whether a key held for the given seconds was pressed recently enough to count
---@param pressDuration number
---@return boolean
local function isRecentPress(pressDuration)
  return pressDuration < MAX_PRESS_DURATION
end

-- Represents the state of the InputConfigMenuScene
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
        floating = Layout.floatAt("rightBottom", -INCOMPLETE_MARK_INSET, -INCOMPLETE_MARK_INSET)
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
---@class InputConfigMenuScene : Scene
---@field configurationGroup MenuButtonGroup the configurations to pick from, the picked one the one the key rows bind
---@field configurationRow ButtonGroupMenuItem the row of the configurations, with the picked one's device name under its title
---@field configurationChoices ConfigurationChoice[] the configurations the group offers, in its choices' order
---@field keysMenu Menu the key rows under their section headings, which scroll between the bars, passing under them
---@field buttonRow ButtonRowMenuItem the buttons under the configuration row
---@field page MenuPage the configuration row and the buttons on the bar across the screen's top under the top bar naming the
--- screen in Settings, over the key rows; it passes presses to the focused part
---@field focusedPart integer the one of PARTS the presses go to, the only one drawn with the selection on it
local InputConfigMenuScene = class(
  function (self, sceneParams)
    self.music = {"main"}
    self.settingKey = false
    self.focusedPart = PARTS.CONFIGURATION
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

InputConfigMenuScene.name = "InputConfigMenuScene"

---@return string
function InputConfigMenuScene:getTitle()
  return loc("menu_controls")
end

function InputConfigMenuScene:setSettingKeyState(keySettingState)
  self.settingKey = keySettingState ~= KEY_SETTING_STATE.NOT_SETTING
  self.settingKeyState = keySettingState
  self.page:setEnabled(not self.settingKey)
end

function InputConfigMenuScene:getKeyDisplayName(key)
  local config = inputManager.inputConfigurations[self.configIndex]
  return config:getButtonDisplayName(key)
end

function InputConfigMenuScene:updateInputConfigMenuLabels()
  for i, key in ipairs(consts.KEY_NAMES) do
    local keyDisplayName = self:getKeyDisplayName(inputManager.inputConfigurations[self.configIndex][key])
    self:keyBindingRowForIndex(i):setBinding(keyDisplayName)
  end
end

-- The key binding row of the key at the index of consts.KEY_NAMES
---@param index integer
---@return KeyBindingMenuItem
function InputConfigMenuScene:keyBindingRowForIndex(index)
  return self.keysMenu.menuItems[index]
end

-- Has the key binding row of the key at the index of consts.KEY_NAMES wait for its key with the selection on it, and the menu
-- wait for the key in the state
---@param index integer
---@param keySettingState integer KEY_SETTING_STATE.SETTING_KEY_TRANSITION or KEY_SETTING_STATE.SETTING_ALL_KEYS_TRANSITION
function InputConfigMenuScene:waitForKeyAt(index, keySettingState)
  self:keyBindingRowForIndex(index):setWaitingForKey(true)
  self.keysMenu:setSelectedIndex(index)
  self:focusPart(PARTS.KEYS)
  self:setSettingKeyState(keySettingState)
end

function InputConfigMenuScene:updateKey(key, pressedKey, index)
  self:playValidationSfx()
  local config = inputManager.inputConfigurations[self.configIndex]
  inputManager:changeKeyBindingOnInputConfiguration(config, key, pressedKey)

  self:keyBindingRowForIndex(index):setWaitingForKey(false)

  self:refreshUI()
end

function InputConfigMenuScene:setKey(key, index)
  local pressedKey = next(inputManager.allKeys.isDown)
  if pressedKey then
    self:updateKey(key, pressedKey, index)
    self:setSettingKeyState(KEY_SETTING_STATE.NOT_SETTING)
  end
end

function InputConfigMenuScene:setAllKeys()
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

function InputConfigMenuScene:setKeyStart(key)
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

function InputConfigMenuScene:setAllKeysStart()
  self:playValidationSfx()
  self.index = 1
  self:waitForKeyAt(self.index, KEY_SETTING_STATE.SETTING_ALL_KEYS_TRANSITION)
end

function InputConfigMenuScene:clearAllInputs()
  self:playValidationSfx()
  local config = inputManager.inputConfigurations[self.configIndex]
  inputManager:clearKeyBindingsOnInputConfiguration(config)
  self:refreshUI()
  self:setSettingKeyState(KEY_SETTING_STATE.NOT_SETTING)
end

function InputConfigMenuScene:resetToDefault()
  self:playValidationSfx()
  inputManager:setupDefaultKeyConfigurations()
  self:playMoveSfx()
  self.configIndex = 1
  self:refreshUI()
  self:setSettingKeyState(KEY_SETTING_STATE.NOT_SETTING)
end

function InputConfigMenuScene:autoConfigureJoysticks()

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
function InputConfigMenuScene:onUnconfiguredJoystickAdded(joystick)
  local configIndex = inputManager:autoConfigureJoystick(joystick, true)

  if configIndex then
    self.newInputsConfigured = true

    self.configIndex = configIndex
    self:refreshUI()
  end
end

-- Leaves the screen, saving the configurations if they changed, unless the picked configuration has some of its keys bound
-- but not all
function InputConfigMenuScene:exit()
  local currentConfig = inputManager.inputConfigurations[self.configIndex]

  if not currentConfig:isEmpty() and not currentConfig:isFullyConfigured() then
    self:playCancelSfx()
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
function InputConfigMenuScene:createConfigurationRow()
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
    leastWidth = 0,
    buttonGroup = self.configurationGroup
  })
  return self.configurationRow
end

-- Returns a button for the row under the configuration row
---@param title string localization key of the button's title
---@param onClick fun()
---@return ButtonMenuItem
local function createButton(title, onClick)
  return ui.ButtonMenuItem.createForButtonRow({title = title, onClick = onClick})
end

-- Returns the row of the buttons under the configuration row, which change all of its keys at once
---@return ButtonRowMenuItem
function InputConfigMenuScene:createButtonRow()
  self.buttonRow = ui.ButtonRowMenuItem({buttons = {
    createButton("input_reset_to_default", function() self:resetToDefault() end),
    createButton("input_clear_all", function() self:clearAllInputs() end),
    createButton("op_all_keys", function() self:setAllKeysStart() end),
  }})
  self.buttonRow:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)})
  return self.buttonRow
end

-- Returns the row that binds the key, which waits for its key when run
---@param key string one of consts.KEY_NAMES
---@return KeyBindingMenuItem
function InputConfigMenuScene:createKeyBindingRow(key)
  return KeyBindingMenuItem({
    keyName = key,
    subtitle = KEY_SUBTITLES[key],
    bindingText = self:getKeyDisplayName(inputManager.inputConfigurations[self.configIndex][key]),
    leastWidth = 0,
    onActivate = function()
      if not self.settingKey then
        self:setKeyStart(key)
      end
    end
  })
end

-- Returns the menu of the key rows under their section headings, as high as the room between the bars
---@return Menu
function InputConfigMenuScene:createKeysMenu()
  local rows = {}
  for _, key in ipairs(consts.KEY_NAMES) do
    rows[#rows + 1] = self:createKeyBindingRow(key)
  end
  self.keysMenu = ui.Menu({
    menuItems = rows,
    wrapsAround = false,
    supportsBackButton = false,
    layoutRules = KEYS_LAYOUT_RULES
  })
  local index = 1
  for _, section in ipairs(SECTIONS) do
    self.keysMenu:addElementAbove(ui.MenuSectionHeading({text = section.heading, roomAbove = HEADING_ROOM_ABOVE}), rows[index])
    index = index + #section.keyNames
  end
  -- a touch or the wheel on the key rows brings the presses to them
  self.keysMenu.selectChild = function(menu, child)
    ui.Menu.selectChild(menu, child)
    self:focusPart(PARTS.KEYS)
  end
  self.keysMenu.onScroll = function(menu, dx, dy)
    ui.Menu.onScroll(menu, dx, dy)
    self:focusPart(PARTS.KEYS)
  end
  return self.keysMenu
end

-- Returns the part of the screen, one of PARTS
---@param part integer
---@return UiElement
function InputConfigMenuScene:getPart(part)
  if part == PARTS.CONFIGURATION then
    return self.configurationRow
  elseif part == PARTS.BUTTONS then
    return self.buttonRow
  end
  return self.keysMenu
end

-- Shows whether the selection is on the part, which for the key rows is on their selected row
---@param part integer one of PARTS
---@param isSelected boolean
function InputConfigMenuScene:showPartSelected(part, isSelected)
  if part == PARTS.KEYS then
    self.keysMenu.menuItems[self.keysMenu.selectedIndex]:setSelected(isSelected)
  else
    self:getPart(part):setSelected(isSelected)
  end
end

-- Moves the presses, and the selection with them, to the part of the screen
---@param part integer one of PARTS
function InputConfigMenuScene:focusPart(part)
  self:showPartSelected(self.focusedPart, false)
  self.focusedPart = part
  self:showPartSelected(part, true)
  local partElement = self:getPart(part)
  for inputSource in pairs(self.page.focusedFrom) do
    self.page:focusChild(partElement, inputSource)
  end
end

-- Moves the presses to the part above or below the focused one, onto the first key row on reaching the keys, the last part
---@param part integer one of PARTS
function InputConfigMenuScene:moveToPart(part)
  if part == PARTS.KEYS then
    self:showPartSelected(PARTS.KEYS, false)
    self.keysMenu:setSelectedIndex(1)
  end
  self:focusPart(part)
  self:playMoveSfx()
end

-- Up and down past the ends of a part move to the part above or below, which don't wrap around, and a back leaves
---@param inputSource InputSource
---@param dt number
---@return boolean
function InputConfigMenuScene:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.BACK) then
    self:exit()
  elseif inputSource:isPressedOrRepeating(UIKeyPress.UP) and self.focusedPart > PARTS.CONFIGURATION then
    self:moveToPart(self.focusedPart - 1)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN) and self.focusedPart < LAST_PART then
    self:moveToPart(self.focusedPart + 1)
  else
    return false
  end
  return true
end

function InputConfigMenuScene:loadUI()
  self:setMenuBackground()

  local header = ui.UiElement({layoutRules = HEADER_LAYOUT_RULES})
  self.newControllerLabel = ui.Label({
    text = "input_config_new_controller",
    fontName = Theme.FONT_NAMES.BODY,
    textColorName = Theme.TEXT_COLOR_NAMES.HIGHLIGHTED,
    fontSize = NEW_CONTROLLER_FONT_SIZE
  })
  header:addChild(self.newControllerLabel)
  header:addChild(self:createConfigurationRow())
  header:addChild(self:createButtonRow())
  -- a touch on a part brings the presses to it
  header.selectChild = function(_, child)
    if child == self.configurationRow then
      self:focusPart(PARTS.CONFIGURATION)
    elseif child == self.buttonRow then
      self:focusPart(PARTS.BUTTONS)
    end
  end

  self.page = ui.MenuPage({header = header, content = self:createKeysMenu(), onBack = function()
    self:exit()
  end})
  self.page.onFocus = function(page, inputSource)
    page:focusChild(self:getPart(self.focusedPart), inputSource)
  end
  self:showPage()

  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)
  self:showPartSelected(PARTS.KEYS, false)
  self:focusPart(PARTS.CONFIGURATION)
end

local NO_INPUT_SOURCES = {}

-- Nothing navigates the menu while it waits for the key to bind
---@return InputSource[]
function InputConfigMenuScene:getInputSources()
  if self.settingKey then
    return NO_INPUT_SOURCES
  end
  return Scene.getInputSources(self)
end

function InputConfigMenuScene:update(dt)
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
function InputConfigMenuScene:refreshConfigurationChoices()
  local choices = getConfigurationChoices()
  local pickedIndex = findChoiceOf(choices, self.configIndex)
  self.configIndex = choices[pickedIndex].configIndex

  local group = self.configurationGroup
  if not isSameChoices(choices, self.configurationChoices) then
    self.configurationChoices = choices
    local buttons, values = createConfigurationChoiceButtons(choices)
    group:setButtons(buttons, values, pickedIndex)
  elseif group.selectedIndex ~= pickedIndex then
    group:setSelectedIndex(pickedIndex)
  end

  local configuration = inputManager.inputConfigurations[self.configIndex]
  if configuration:isEmpty() or not configuration.deviceName then
    self.configurationRow.subtitle:setText(EMPTY_CONFIGURATION_NAME, nil, true)
  else
    self.configurationRow.subtitle:setText(configuration.deviceName, nil, false)
  end
end

-- Shows the configurations and the bindings of the one picked as they are now; called on each change to them, and when a joystick
-- connects or disconnects, which renames the bindings to its buttons
function InputConfigMenuScene:refreshUI()
  self:refreshConfigurationChoices()
  self.newControllerLabel:setHiddenAndFloating(not self.newInputsConfigured)
  self:updateInputConfigMenuLabels()
end

return InputConfigMenuScene
