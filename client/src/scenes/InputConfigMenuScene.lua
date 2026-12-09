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
-- how wide the column of the configuration row, the key rows and the buttons is at least, on a narrow screen, and at most
local COLUMN_LEAST_WIDTH = 340
local COLUMN_MOST_WIDTH = 470
-- the room between the screen's edge and what is on a bar, and between that and the bar's edge the key rows pass under
local SCREEN_MARGIN = 24
local BAR_PADDING = 16
-- the room between the new controller notice and the configuration row, and between two key rows
local ROW_GAP = 8
-- the room above a section's heading on top of the room between rows, and left of it
local HEADING_PADDING_TOP = 16
local HEADING_PADDING_LEFT = 4
local HEADING_FONT_SIZE = 15
-- the room between the last key row and the bottom bar while the rows are scrolled to their end
local KEYS_PADDING_BOTTOM = 16
-- the height of the configuration row's group of choices
local CONFIGURATION_GROUP_HEIGHT = 40
-- the width and height of the mark on the choice of a configuration that has some of its keys bound but not all
local INCOMPLETE_MARK_SIZE = 14
-- what the configuration row says the picked configuration is when no device has it
local EMPTY_CONFIGURATION_NAME = "Empty Slot"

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
local PARTS = {CONFIGURATION = 1, KEYS = 2, BUTTONS = 3}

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
---@class InputConfigMenuScene : Scene
---@field configurationGroup MenuButtonGroup the configurations to pick from, the picked one the one the key rows bind
---@field configurationRow ButtonGroupMenuItem the row of the configurations, with the picked one's device name under its title
---@field configurationChoices ConfigurationChoice[] the configurations the group offers, in its choices' order
---@field keysMenu Menu the key rows under their section headings, which scroll between the bars, passing under them
---@field buttonRow ButtonRowMenuItem the buttons under the key rows
---@field topBar ScreenBar the bar across the screen's top holding the configuration row
---@field bottomBar ScreenBar the bar across the screen's bottom holding the buttons
---@field screen UiElement the top bar, the key rows and the bottom bar, top to bottom, which passes presses to the focused part
---@field focusedPart integer the one of PARTS the presses go to, the only one drawn with the selection on it
---@field backButton ButtonMenuItem leaves the screen, warning while a configuration is incomplete
local InputConfigMenuScene = class(
  function (self, sceneParams)
    self.music = "main"
    self.settingKey = false
    self.focusedPart = PARTS.CONFIGURATION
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

InputConfigMenuScene.name = "InputConfigMenuScene"

function InputConfigMenuScene:setSettingKeyState(keySettingState)
  self.settingKey = keySettingState ~= KEY_SETTING_STATE.NOT_SETTING
  self.settingKeyState = keySettingState
  self.screen:setEnabled(not self.settingKey)
end

function InputConfigMenuScene:allInputConfigurationsValid()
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
    translateSubtitle = false,
    leastWidth = COLUMN_LEAST_WIDTH,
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
function InputConfigMenuScene:createButtonRow()
  self.backButton = createButton("back", function() self:exit() end)
  self.buttonRow = ui.ButtonRowMenuItem({buttons = {
    createButton("op_all_keys", function() self:setAllKeysStart() end),
    createButton("input_clear_all", function() self:clearAllInputs() end),
    createButton("input_reset_to_default", function() self:resetToDefault() end),
    self.backButton
  }})
  self.buttonRow:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)})
  return self.buttonRow
end

-- Returns the heading over a section of key rows
---@param title string localization key
---@return UiElement
local function createSectionHeading(title)
  local heading = ui.UiElement({layoutRules = {padding = {left = HEADING_PADDING_LEFT, right = 0, top = HEADING_PADDING_TOP, bottom = 0}}})
  heading:addChild(ui.Label({text = title, fontName = Theme.FONT_NAMES.STRONG, fontSize = HEADING_FONT_SIZE,
                             textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE}))
  return heading
end

-- Returns the row that binds the key, which waits for its key when run
---@param key string one of consts.KEY_NAMES
---@return KeyBindingMenuItem
function InputConfigMenuScene:createKeyBindingRow(key)
  return KeyBindingMenuItem({
    keyName = key,
    subtitle = KEY_SUBTITLES[key],
    bindingText = self:getKeyDisplayName(inputManager.inputConfigurations[self.configIndex][key]),
    leastWidth = COLUMN_LEAST_WIDTH,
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
    layoutRules = {
      sizing = {horizontal = Layout.grow(COLUMN_LEAST_WIDTH, COLUMN_MOST_WIDTH), vertical = Layout.GROW},
      padding = {left = 0, right = 0, top = 0, bottom = KEYS_PADDING_BOTTOM},
      childGap = ROW_GAP
    }
  })
  local index = 1
  for _, section in ipairs(SECTIONS) do
    self.keysMenu:addElementAbove(createSectionHeading(section.heading), rows[index])
    index = index + #section.keyNames
  end
  -- a touch or the wheel on the key rows brings the presses to them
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
  elseif part == PARTS.KEYS then
    return self.keysMenu
  end
  return self.buttonRow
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
  for inputSource in pairs(self.screen.focusedFrom) do
    self.screen:focusChild(partElement, inputSource)
  end
end

-- Moves the presses to the part above or below the focused one, onto the key row next to the part it leaves
---@param part integer one of PARTS
function InputConfigMenuScene:moveToPart(part)
  if part == PARTS.KEYS then
    self:showPartSelected(PARTS.KEYS, false)
    self.keysMenu:setSelectedIndex(self.focusedPart == PARTS.CONFIGURATION and 1 or #self.keysMenu.menuItems)
  end
  self:focusPart(part)
  self:playMoveSfx()
end

-- Up and down past the ends of a part move to the part above or below, which don't wrap around
---@param inputSource InputSource
---@param dt number
---@return boolean
function InputConfigMenuScene:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.UP) and self.focusedPart > PARTS.CONFIGURATION then
    self:moveToPart(self.focusedPart - 1)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN) and self.focusedPart < PARTS.BUTTONS then
    self:moveToPart(self.focusedPart + 1)
  else
    return false
  end
  return true
end

-- Returns a column as wide as the key rows for the bar, which centers it
---@return UiElement
local function createBarColumn()
  return ui.UiElement({layoutRules = {
    sizing = {horizontal = Layout.grow(COLUMN_LEAST_WIDTH, COLUMN_MOST_WIDTH)},
    layoutDirection = "topToBottom",
    childGap = ROW_GAP,
    childAlignment = {x = "center"}
  }})
end

-- Returns a bar across the screen holding the column, with the room between the screen's edge and the column and between the
-- column and the edge the key rows pass under
---@param column UiElement
---@param paddingTop number
---@param paddingBottom number
---@return ScreenBar
local function createBar(column, paddingTop, paddingBottom)
  local bar = ui.ScreenBar({layoutRules = {
    sizing = {horizontal = Layout.GROW},
    padding = {left = 0, right = 0, top = paddingTop, bottom = paddingBottom},
    childAlignment = {x = "center"}
  }})
  bar:addChild(column)
  return bar
end

-- Returns whether the element is the ancestor or the ancestor's descendant
---@param element UiElement
---@param ancestor UiElement
---@return boolean
local function isWithin(element, ancestor)
  while element do
    if element == ancestor then
      return true
    end
    element = element.parent
  end
  return false
end

function InputConfigMenuScene:loadUI()
  self.backgroundImg = themes[config.theme].images.bg_main

  self.screen = ui.UiElement({layoutRules = {
    sizing = {horizontal = Layout.GROW, vertical = Layout.GROW},
    layoutDirection = "topToBottom",
    childAlignment = {x = "center"}
  }})

  local topColumn = createBarColumn()
  self.newControllerLabel = ui.Label({
    text = "input_config_new_controller",
    fontName = Theme.FONT_NAMES.BODY,
    textColorName = Theme.TEXT_COLOR_NAMES.HIGHLIGHTED,
    fontSize = 14
  })
  topColumn:addChild(self.newControllerLabel)
  local configurationRow = self:createConfigurationRow()
  configurationRow:fillMenuWidth()
  topColumn:addChild(configurationRow)
  self.topBar = createBar(topColumn, SCREEN_MARGIN, BAR_PADDING)
  self.screen:addChild(self.topBar)

  self.screen:addChild(self:createKeysMenu())

  local bottomColumn = createBarColumn()
  bottomColumn:addChild(self:createButtonRow())
  self.bottomBar = createBar(bottomColumn, BAR_PADDING, SCREEN_MARGIN)
  self.screen:addChild(self.bottomBar)

  -- a touch on a part brings the presses to it
  self.screen.selectChild = function(screen, child)
    for part = PARTS.CONFIGURATION, PARTS.BUTTONS do
      if isWithin(self:getPart(part), child) then
        self:focusPart(part)
      end
    end
  end
  self.screen.onFocus = function(screen, inputSource)
    screen:focusChild(self:getPart(self.focusedPart), inputSource)
  end
  self.screen.back = function()
    self:exit()
  end
  self.uiRoot:addChild(self.screen)

  self.uiRoot:focusChild(self.screen, InputSource.anyPlayer)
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
    group:buttonClicked(group.buttons[pickedIndex])
  end

  local configuration = inputManager.inputConfigurations[self.configIndex]
  local deviceName = not configuration:isEmpty() and configuration.deviceName or EMPTY_CONFIGURATION_NAME
  self.configurationRow.subtitle:setText(deviceName, nil, false)
end

-- Shows the configurations and the bindings of the one picked as they are now, and has Back warn while one is incomplete;
-- called on each change to them, and when a joystick connects or disconnects, which renames the bindings to its buttons
function InputConfigMenuScene:refreshUI()
  self:refreshConfigurationChoices()
  self.newControllerLabel:setVisibility(self.newInputsConfigured)
  self.newControllerLabel:setLayoutRule("floating", not self.newInputsConfigured and Layout.OUT_OF_FLOW or nil)
  self:updateInputConfigMenuLabels()
  self.backButton:setWarning(not self:allInputConfigurationsValid())
end

function InputConfigMenuScene:draw()
  themes[config.theme].images.bg_main:draw()
  self.uiRoot:draw()
end

return InputConfigMenuScene
