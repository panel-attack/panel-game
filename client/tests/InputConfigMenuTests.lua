local InputConfigMenu = require("client.src.scenes.InputConfigMenu")
local input = require("client.src.inputManager")
local joystickManager = require("common.lib.joystickManager")
local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")
local Player = require("client.src.Player")
local UIKeyPress = require("client.src.input.UIKeyPress")
local NavigationStack = require("client.src.NavigationStack")

local assertEqual = TestUtils.assertEqual

local JOYSTICK_GUID = "inputConfigMenuTestsGuid"
-- the button the stand-in gamepad maps its A button to
local A_BUTTON = 1

-- A stand-in for a connected love.Joystick that is a gamepad with only its A button mapped
local function createGamepad()
  return {
    getID = function() return 9201 end,
    getGUID = function() return JOYSTICK_GUID end,
    getName = function() return "Input Config Menu Tests Pad" end,
    isGamepad = function() return true end,
    getDeviceInfo = function() return 0, 0, 0 end,
    getGamepadMappingString = function() return "" end,
    getGamepadMapping = function(_, gamepadButton)
      if gamepadButton == "a" then
        return "button", A_BUTTON
      end
    end,
    getAxisCount = function() return 0 end,
    getAxis = function() return 0 end,
  }
end

-- The binding row of the key
---@param menu InputConfigMenu
---@param keyName string one of consts.KEY_NAMES
---@return KeyBindingMenuItem
local function rowOfKey(menu, keyName)
  local index = tableUtils.indexOf(consts.KEY_NAMES, keyName)
  if not index then
    error("no key named " .. keyName)
  end
  return menu:keyBindingRowForIndex(index)
end

-- A frame where nothing changes keeps the configuration choices rather than building them again
local function testAnIdleFrameKeepsTheConfigurationChoices()
  local menu = InputConfigMenu()
  local choices = {}
  for i, choice in ipairs(menu.configurationGroup.buttons) do
    choices[i] = choice
  end

  for _ = 1, 3 do
    menu:update(consts.FRAME_RATE)
  end

  assertEqual(#menu.configurationGroup.buttons, #choices, "The configuration choice count")
  for i, choice in ipairs(menu.configurationGroup.buttons) do
    assert(choice == choices[i], "an idle frame should keep the configuration choice " .. i)
  end
  logger.trace("passed test testAnIdleFrameKeepsTheConfigurationChoices")
end

-- Returns the keys of a device that has none of them down, for the test to press
local function createFakeInputs()
  return {isDown = {}, isPressed = {}, isUp = {}}
end

-- Returns the input source of a new player whose presses the test sets, focused on the menu's rows
---@param menu InputConfigMenu
---@return InputSource
local function focusAPlayerOn(menu)
  local player = Player("inputConfigMenuTester", -1, true)
  player.inputConfiguration = createFakeInputs()
  menu.uiRoot:focusChild(menu.screen, player.inputSource)
  return player.inputSource
end

-- Dispatches one frame of the menu in which the source makes the press
---@param menu InputConfigMenu
---@param source InputSource
---@param press UIKeyPress
local function dispatch(menu, source, press)
  local device = source:getDevice()
  device.isDown[press.keyName] = true
  menu.uiRoot:dispatchPresses(source, 0)
  device.isDown[press.keyName] = nil
end

-- The configuration row and the buttons are on the screen, the key rows between them scrolling in the room they leave
local function testTheKeyRowsScrollBetweenBarsHoldingTheConfigurationRowAndTheButtons()
  local menu = InputConfigMenu()
  menu.uiRoot:layOut()

  local topBarX, topBarY = menu.topBar:getScreenPos()
  local _, bottomBarY = menu.bottomBar:getScreenPos()
  local _, rowY = menu.configurationRow:getScreenPos()
  local _, keysY = menu.keysMenu:getScreenPos()
  local _, buttonsY = menu.buttonRow:getScreenPos()
  assertEqual(topBarX, 0, "The top bar's left")
  assertEqual(topBarY, 0, "The top bar's top")
  assertEqual(menu.topBar.layoutRect.width, consts.CANVAS_WIDTH, "The top bar's width")
  assertEqual(bottomBarY + menu.bottomBar.layoutRect.height, consts.CANVAS_HEIGHT, "The bottom bar's bottom")
  assertEqual(menu.bottomBar.layoutRect.width, consts.CANVAS_WIDTH, "The bottom bar's width")
  assert(rowY >= topBarY and rowY + menu.configurationRow.layoutRect.height <= topBarY + menu.topBar.layoutRect.height,
         "The configuration row should be on the top bar")
  assert(buttonsY >= bottomBarY, "The buttons should be on the bottom bar")
  assertEqual(keysY, topBarY + menu.topBar.layoutRect.height, "The key rows' top, the top bar's bottom")
  assertEqual(keysY + menu.keysMenu.layoutRect.height, bottomBarY, "The key rows' bottom, the bottom bar's top")
  assertEqual(menu.keysMenu.layoutRect.width, 470, "The key rows' width on the canvas")
  assertEqual(menu.configurationRow.layoutRect.width, 470, "The configuration row's width on the canvas")
  logger.trace("passed test testTheKeyRowsScrollBetweenBarsHoldingTheConfigurationRowAndTheButtons")
end

-- Down goes from the configuration row through every key row to the buttons, and up from the first key row back; only the
-- part the presses go to is drawn selected
local function testUpAndDownMoveBetweenTheConfigurationRowTheKeysAndTheButtons()
  local menu = InputConfigMenu()
  local source = focusAPlayerOn(menu)
  assert(menu.configurationRow.isSelected, "The configuration row should start selected")

  dispatch(menu, source, UIKeyPress.DOWN)
  assert(rowOfKey(menu, "Up").isSelected and not menu.configurationRow.isSelected, "Down should select the Up row alone")
  dispatch(menu, source, UIKeyPress.UP)
  assert(menu.configurationRow.isSelected and not rowOfKey(menu, "Up").isSelected, "Up should select the configuration row alone")
  dispatch(menu, source, UIKeyPress.UP)
  assert(menu.configurationRow.isSelected, "Up from the configuration row should stay on it")

  for _ = 1, #consts.KEY_NAMES do
    dispatch(menu, source, UIKeyPress.DOWN)
  end
  assert(rowOfKey(menu, "Start").isSelected, "Down through the key rows should reach Start")
  dispatch(menu, source, UIKeyPress.DOWN)
  assert(menu.buttonRow.isSelected and not rowOfKey(menu, "Start").isSelected, "Down from Start should select the buttons alone")
  assertEqual(menu.buttonRow:getControl().title.text, "op_all_keys", "The button selected on reaching the row")
  dispatch(menu, source, UIKeyPress.LEFT)
  assertEqual(menu.buttonRow:getControl().title.text, "op_all_keys", "The button selected after left from the first, which doesn't wrap")
  dispatch(menu, source, UIKeyPress.RIGHT)
  assertEqual(menu.buttonRow:getControl().title.text, "input_clear_all", "The button selected after right")
  dispatch(menu, source, UIKeyPress.DOWN)
  assert(menu.buttonRow.isSelected, "Down from the buttons should stay on them")
  dispatch(menu, source, UIKeyPress.UP)
  assert(rowOfKey(menu, "Start").isSelected and not menu.buttonRow.isSelected, "Up from the buttons should select Start alone")
  logger.trace("passed test testUpAndDownMoveBetweenTheConfigurationRowTheKeysAndTheButtons")
end

-- Selecting a key row the screen's room cuts off scrolls it, with its section heading over it, wholly into view
local function testSelectingAKeyRowScrollsItIntoView()
  local menu = InputConfigMenu()
  local source = focusAPlayerOn(menu)
  menu.uiRoot:layOut()
  for _ = 1, #consts.KEY_NAMES do
    dispatch(menu, source, UIKeyPress.DOWN)
  end
  menu.uiRoot:layOut()

  local keys = menu.keysMenu
  local start = rowOfKey(menu, "Start").layoutRect
  local startBottom = start.y + start.height + keys.scrollY
  assert(startBottom <= keys.layoutRect.height, "Start should end in the key rows' room, it ends at " .. startBottom)
  logger.trace("passed test testSelectingAKeyRowScrollsItIntoView")
end

-- Left and right on the configuration row pick the configuration beside the picked one
local function testRightOnTheConfigurationRowPicksTheNextConfiguration()
  local menu = InputConfigMenu()
  local source = focusAPlayerOn(menu)
  local group = menu.configurationGroup
  if #group.buttons < 2 then
    error("the test needs two configuration choices, there are " .. #group.buttons)
  end

  dispatch(menu, source, UIKeyPress.RIGHT)

  assertEqual(menu.configIndex, group.values[2], "The configuration picked after right")
  dispatch(menu, source, UIKeyPress.LEFT)
  assertEqual(menu.configIndex, group.values[1], "The configuration picked after left")
  logger.trace("passed test testRightOnTheConfigurationRowPicksTheNextConfiguration")
end

-- Back warns while a configuration has some of its keys bound but not all, and stops once it has all
local function testBackWarnsWhileAConfigurationIsIncomplete()
  local configuration = input.inputConfigurations[1]
  local swap1 = configuration.Swap1
  local ok, err = pcall(function()
    local menu = InputConfigMenu()
    assert(not menu.backButton.isWarning, "Back should not warn while every configuration is complete")

    configuration.Swap1 = nil
    menu:refreshUI()
    assert(menu.backButton.isWarning, "Back should warn while a configuration misses a key")

    configuration.Swap1 = swap1
    menu:refreshUI()
    assert(not menu.backButton.isWarning, "Back should stop warning once the configuration is complete again")
  end)
  configuration.Swap1 = swap1
  if not ok then
    error(err, 0)
  end
  logger.trace("passed test testBackWarnsWhileAConfigurationIsIncomplete")
end

-- Runs the test with the first configuration's Swap1 bound to the stand-in gamepad's A button and the gamepad connected,
-- putting the binding, the connected joysticks and the joystick registry back afterwards
---@param test fun(gamepad: table, setConnected: fun(isConnected: boolean))
local function withSwap1OnAConnectedGamepad(test)
  local gamepad = createGamepad()
  local configuration = input.inputConfigurations[1]
  local swap1 = configuration.Swap1
  local joystickModule = love.joystick
  local getJoysticks = joystickModule.getJoysticks
  local function setConnected(isConnected)
    joystickModule["getJoysticks"] = function() return isConnected and {gamepad} or {} end
  end

  -- bound before it connects, so it connects as a configured joystick
  configuration.Swap1 = JOYSTICK_GUID .. ":1:" .. A_BUTTON
  setConnected(true)
  local ok, err = pcall(function()
    input:onJoystickAdded(gamepad)
    test(gamepad, setConnected)
  end)

  joystickModule["getJoysticks"] = getJoysticks
  if joystickManager:isRegistered(gamepad) then
    joystickManager:unregisterJoystick(gamepad)
  end
  configuration.Swap1 = swap1
  input:updateUnconfiguredJoysticksCache()
  if not ok then
    error(err, 0)
  end
end

-- A binding is named by its gamepad's button while the gamepad is connected, so disconnecting it renames the binding at once
local function testDisconnectingAGamepadRenamesItsBindings()
  withSwap1OnAConnectedGamepad(function(gamepad, setConnected)
    local menu = InputConfigMenu()
    assertEqual(rowOfKey(menu, "Swap1").bindingText, "A", "Swap1's binding while its gamepad is connected")

    setConnected(false)
    input:onJoystickRemoved(gamepad)

    assertEqual(rowOfKey(menu, "Swap1").bindingText, tostring(A_BUTTON), "Swap1's binding once its gamepad is disconnected")
  end)
  logger.trace("passed test testDisconnectingAGamepadRenamesItsBindings")
end

-- Runs the test, then puts every configuration's bindings back as they were, without saving them
---@param test fun()
local function withBindingsPutBack(test)
  local savedKeys = {}
  for i, configuration in ipairs(input.inputConfigurations) do
    savedKeys[i] = {}
    for _, keyName in ipairs(consts.KEY_NAMES) do
      savedKeys[i][keyName] = configuration[keyName]
    end
  end
  local ok, err = pcall(test)
  for i, configuration in ipairs(input.inputConfigurations) do
    for _, keyName in ipairs(consts.KEY_NAMES) do
      configuration[keyName] = savedKeys[i][keyName]
    end
    input:updateInputConfiguration(configuration)
  end
  if not ok then
    error(err, 0)
  end
end

-- Binds only Up of the configuration, or unbinds all its keys when key is nil, and updates its device
---@param configuration InputConfiguration
---@param key string?
local function bindOnlyUp(configuration, key)
  for _, keyName in ipairs(consts.KEY_NAMES) do
    configuration[keyName] = nil
  end
  configuration.Up = key
  input:updateInputConfiguration(configuration)
end

-- With every configuration in use, the row's title and every choice of a configuration still fit in the row side by side
local function testEveryConfigurationChoiceFitsBesideTheRowsTitle()
  withBindingsPutBack(function()
    for i, configuration in ipairs(input.inputConfigurations) do
      if configuration:isEmpty() then
        bindOnlyUp(configuration, "f" .. i)
      end
    end
    local menu = InputConfigMenu()
    menu.uiRoot:layOut()
    local row, group = menu.configurationRow, menu.configurationGroup
    assertEqual(#group.buttons, input.maxConfigurations, "The configuration choice count")

    local rowX = row:getScreenPos()
    local groupX = group:getScreenPos()
    local titleX = row.title:getScreenPos()
    assert(groupX + group.layoutRect.width <= rowX + row.layoutRect.width,
           "the choices end " .. groupX + group.layoutRect.width - (rowX + row.layoutRect.width) .. " past the row")
    local titleWidth = row.title.drawable:getWidth()
    assert(titleX + titleWidth <= groupX, "the title runs " .. titleX + titleWidth - groupX .. " into the choices")
  end)
end

-- A picked configuration emptied while an earlier one is the empty one offered is no longer offered, so the first is picked
local function testAPickedConfigurationNoLongerOfferedLeavesTheFirstPicked()
  withBindingsPutBack(function()
    bindOnlyUp(input.inputConfigurations[2], nil)
    bindOnlyUp(input.inputConfigurations[3], "f3")
    local menu = InputConfigMenu()
    menu.configIndex = 3
    menu:refreshUI()
    assertEqual(menu.configurationGroup.value, 3, "The configuration picked once the third is asked for")

    bindOnlyUp(input.inputConfigurations[3], nil)
    menu:refreshUI()

    local group = menu.configurationGroup
    assertEqual(menu.configIndex, group.values[1], "The configuration the key rows bind once the third is empty")
    assertEqual(group.selectedIndex, 1, "The choice picked once the third configuration is empty")
  end)
end

-- Asking for another configuration among the same choices, as resetting to the defaults asks for the first, picks its choice
local function testAnotherConfigurationAmongTheSameChoicesIsPicked()
  withBindingsPutBack(function()
    bindOnlyUp(input.inputConfigurations[2], nil)
    local menu = InputConfigMenu()
    local group = menu.configurationGroup
    local choices = group.buttons

    menu.configIndex = group.values[2]
    menu:refreshUI()

    assert(group.buttons == choices, "the choices were built again though they offer the same configurations")
    assertEqual(group.selectedIndex, 2, "The choice picked once the second configuration is asked for")
    assert(group.buttons[2].isPicked and not group.buttons[1].isPicked, "the second choice isn't the one drawn picked")
  end)
end

-- Leaving saves the bindings changed without being saved, such as a gamepad's set up before the screen opened
local function testLeavingSavesBindingsNotYetSaved()
  local save = input.saveInputConfigurationMappings
  local originalNavigationStack = GAME.navigationStack
  local saves = 0
  input.saveInputConfigurationMappings = function()
    saves = saves + 1
  end
  GAME.navigationStack = NavigationStack({})
  local ok, err = pcall(function()
    local menu = InputConfigMenu()
    GAME.navigationStack:push(menu)
    input.hasUnsavedChanges = true

    menu:exit()

    assertEqual(saves, 1, "The times leaving saved the bindings")
  end)
  input.saveInputConfigurationMappings = save
  input.hasUnsavedChanges = false
  GAME.navigationStack = originalNavigationStack
  if not ok then
    error(err, 0)
  end
end

testAnIdleFrameKeepsTheConfigurationChoices()
testDisconnectingAGamepadRenamesItsBindings()
testTheKeyRowsScrollBetweenBarsHoldingTheConfigurationRowAndTheButtons()
testUpAndDownMoveBetweenTheConfigurationRowTheKeysAndTheButtons()
testSelectingAKeyRowScrollsItIntoView()
testRightOnTheConfigurationRowPicksTheNextConfiguration()
testBackWarnsWhileAConfigurationIsIncomplete()
testEveryConfigurationChoiceFitsBesideTheRowsTitle()
testAPickedConfigurationNoLongerOfferedLeavesTheFirstPicked()
testAnotherConfigurationAmongTheSameChoicesIsPicked()
testLeavingSavesBindingsNotYetSaved()
