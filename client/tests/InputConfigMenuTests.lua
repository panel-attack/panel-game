local InputConfigMenuScene = require("client.src.scenes.InputConfigMenuScene")
local input = require("client.src.inputManager")
local joystickManager = require("common.lib.joystickManager")
local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")
local TestInput = require("client.tests.TestInput")
local UIKeyPress = require("client.src.input.UIKeyPress")
local NavigationStack = require("client.src.NavigationStack")
local SceneRecorder = require("client.tests.SceneRecorder")
local touchHandler = require("client.src.ui.touchHandler")
local TestScreen = require("client.tests.TestScreen")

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
---@param menu InputConfigMenuScene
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
  local menu = InputConfigMenuScene()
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

-- Returns the input source of a new player whose presses the test sets, focused on the menu's rows
---@param menu InputConfigMenuScene
---@return InputSource
local function focusAPlayerOn(menu)
  local source = TestInput.playerSource()
  menu.uiRoot:focusChild(menu.page, source)
  return source
end

-- A top bar naming the screen Controls, the configuration row and the buttons are on the bar across the screen's top, the key
-- rows scrolling in the room under it down to the hint bar along the screen's bottom
local function testTheKeyRowsScrollUnderABarHoldingTheTopBarTheConfigurationRowAndTheButtons()
  local menu = TestScreen.layOutScene(InputConfigMenuScene())

  local barX, barY = menu.page.head:getScreenPos()
  local _, topBarY = menu.page.topBar:getScreenPos()
  local _, rowY = menu.configurationRow:getScreenPos()
  local _, buttonsY = menu.buttonRow:getScreenPos()
  local _, keysY = menu.keysMenu:getScreenPos()
  assertEqual(barX, 0, "The bar's left")
  assertEqual(barY, 0, "The bar's top")
  assertEqual(menu.page.head.layoutRect.width, consts.CANVAS_WIDTH, "The bar's width")
  assertEqual(topBarY, 14, "The top bar's top, where a menu page's is")
  assert(rowY > topBarY and buttonsY > rowY, "the configuration row should be under the top bar and the buttons under it")
  assert(buttonsY + menu.buttonRow.layoutRect.height <= barY + menu.page.head.layoutRect.height, "the buttons should be on the bar")
  assertEqual(keysY, barY + menu.page.head.layoutRect.height, "The key rows' top, the bar's bottom")
  assertEqual(keysY + menu.keysMenu.layoutRect.height, consts.CANVAS_HEIGHT - 48, "The key rows' bottom, the hint bar's top")
  assertEqual(menu.keysMenu.layoutRect.width, 436, "The key rows' width on the canvas, a menu page's column's")
  assertEqual(menu.configurationRow.layoutRect.width, 436, "The configuration row's width on the canvas")
  assertEqual(menu:getTitle(), loc("menu_controls"), "The screen's title")
  local titles = {}
  for i, button in ipairs(menu.buttonRow.buttons) do
    titles[i] = button.title.text
  end
  assertEqual(table.concat(titles, ","), "input_reset_to_default,input_clear_all,op_all_keys", "The buttons, in order")
  logger.trace("passed test testTheKeyRowsScrollUnderABarHoldingTheTopBarTheConfigurationRowAndTheButtons")
end

-- On a phone the configuration row, the key rows and the buttons take the screen's width less 12 each side, the buttons as wide
-- as each other
local function testOnAPhoneTheColumnIsTheScreenLess12EachSide()
  local menu = InputConfigMenuScene()
  TestScreen.put(menu.uiRoot, 390, 844)
  menu:layOut()

  for _, part in ipairs({menu.configurationRow, menu.keysMenu, rowOfKey(menu, "Swap1"), menu.buttonRow}) do
    local x = part:getScreenPos()
    assertEqual(x, 12, "The left of the " .. part.TYPE)
    assertEqual(part.layoutRect.width, 390 - 24, "The width of the " .. part.TYPE)
  end
  local buttons = menu.buttonRow.buttons
  for i = 2, #buttons do
    assert(math.abs(buttons[i].layoutRect.width - buttons[1].layoutRect.width) <= 2, "the buttons should be as wide as each other")
  end
  local last = buttons[#buttons]
  local lastX = last:getScreenPos()
  assert(lastX + last.layoutRect.width <= 390 - 12, "the last button should end inside the column")
  logger.trace("passed test testOnAPhoneTheColumnIsTheScreenLess12EachSide")
end

-- The message about a controller that was just given a configuration stays in the column, on as many lines as it needs
local function testTheNewControllerMessageFitsTheColumn()
  for _, size in ipairs({{consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT}, {390, 844}}) do
    local menu = InputConfigMenuScene()
    menu.newInputsConfigured = true
    menu:refreshUI()
    TestScreen.put(menu.uiRoot, size[1], size[2])
    menu:layOut()
    local label = menu.newControllerLabel
    assert(label.drawable:getWidth() <= menu.configurationRow.layoutRect.width,
           "the message is as wide as the column at most on a canvas " .. size[1] .. " wide")
    assert(label.lineCount > 1, "the message wraps on a canvas " .. size[1] .. " wide")
  end
  logger.trace("passed test testTheNewControllerMessageFitsTheColumn")
end

-- Down goes from the configuration row to the buttons and on through every key row, and up back; only the part the presses go
-- to is drawn selected
local function testUpAndDownMoveBetweenTheConfigurationRowTheButtonsAndTheKeys()
  local menu = InputConfigMenuScene()
  local source = focusAPlayerOn(menu)
  assert(menu.configurationRow.isSelected, "The configuration row should start selected")
  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.UP)
  assert(menu.configurationRow.isSelected, "Up from the configuration row should stay on it")

  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.DOWN)
  assert(menu.buttonRow.isSelected and not menu.configurationRow.isSelected, "Down should select the buttons alone")
  assertEqual(menu.buttonRow:getControl().title.text, "input_reset_to_default", "The button selected on reaching the row")
  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.RIGHT)
  assertEqual(menu.buttonRow:getControl().title.text, "input_clear_all", "The button selected after right")
  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.DOWN)
  assert(rowOfKey(menu, "Up").isSelected and not menu.buttonRow.isSelected, "Down from the buttons should select the Up row alone")
  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.UP)
  assert(menu.buttonRow.isSelected and not rowOfKey(menu, "Up").isSelected, "Up from the Up row should select the buttons alone")
  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.UP)
  assert(menu.configurationRow.isSelected and not menu.buttonRow.isSelected, "Up should select the configuration row alone")

  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.DOWN)
  for _ = 1, #consts.KEY_NAMES do
    TestInput.dispatch(menu.uiRoot, source, UIKeyPress.DOWN)
  end
  assert(rowOfKey(menu, "Start").isSelected, "Down through the key rows should reach Start")
  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.DOWN)
  assert(rowOfKey(menu, "Start").isSelected, "Down from Start should stay on it")
  logger.trace("passed test testUpAndDownMoveBetweenTheConfigurationRowTheButtonsAndTheKeys")
end

-- A tap on the configuration row's picked choice brings the selection to the row from the key rows
local function testATapOnTheConfigurationRowSelectsIt()
  local menu = InputConfigMenuScene()
  local source = focusAPlayerOn(menu)
  GAME.navigationStack:setVisibility(false)
  GAME.uiRoot:addChild(menu.uiRoot)
  menu.uiRoot:setVisibility(true)
  local ok, err = pcall(function()
    GAME.uiRoot:layOut()
    TestInput.dispatch(menu.uiRoot, source, UIKeyPress.DOWN)
    TestInput.dispatch(menu.uiRoot, source, UIKeyPress.DOWN)
    assert(rowOfKey(menu, "Up").isSelected, "Down twice should select the Up row")
    local buttonGroup = menu.configurationRow.buttonGroup
    local x, y = buttonGroup.buttons[buttonGroup.selectedIndex]:getScreenPos()
    touchHandler:touch(x + 4, y + 4)
    touchHandler:release(x + 4, y + 4)
    assert(menu.configurationRow.isSelected and not menu.buttonRow.isSelected and not rowOfKey(menu, "Up").isSelected,
           "the tap should select the configuration row alone")
  end)
  touchHandler:release(0, 0)
  menu.uiRoot:detach()
  GAME.navigationStack:setVisibility(true)
  assert(ok, err)
  logger.trace("passed test testATapOnTheConfigurationRowSelectsIt")
end

-- Selecting a key row the screen's room cuts off scrolls it, with its section heading over it, wholly into view
local function testSelectingAKeyRowScrollsItIntoView()
  local menu = InputConfigMenuScene()
  local source = focusAPlayerOn(menu)
  TestScreen.layOutScene(menu)
  for _ = 1, #consts.KEY_NAMES + 1 do
    TestInput.dispatch(menu.uiRoot, source, UIKeyPress.DOWN)
  end
  menu:layOut()

  local keys = menu.keysMenu
  local start = rowOfKey(menu, "Start").layoutRect
  local startBottom = start.y + start.height + keys.scrollY
  assert(startBottom <= keys.layoutRect.height, "Start should end in the key rows' room, it ends at " .. startBottom)
  logger.trace("passed test testSelectingAKeyRowScrollsItIntoView")
end

-- Left and right on the configuration row pick the configuration beside the picked one
local function testRightOnTheConfigurationRowPicksTheNextConfiguration()
  local menu = InputConfigMenuScene()
  local source = focusAPlayerOn(menu)
  local group = menu.configurationGroup
  if #group.buttons < 2 then
    error("the test needs two configuration choices, there are " .. #group.buttons)
  end

  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.RIGHT)

  assertEqual(menu.configIndex, group.values[2], "The configuration picked after right")
  TestInput.dispatch(menu.uiRoot, source, UIKeyPress.LEFT)
  assertEqual(menu.configIndex, group.values[1], "The configuration picked after left")
  logger.trace("passed test testRightOnTheConfigurationRowPicksTheNextConfiguration")
end

-- Back, from the keys or the top bar's arrow, stays while a configuration has some of its keys bound but not all, and leaves
-- once it has all
local function testBackStaysWhileAConfigurationIsIncomplete()
  local configuration = input.inputConfigurations[1]
  local swap1 = configuration.Swap1
  local ok, err = pcall(SceneRecorder.run, function(recording)
    local menu = InputConfigMenuScene()
    configuration.Swap1 = nil
    menu:refreshUI()
    menu.page.topBar.backButton:onClick()
    TestInput.dispatchToScene(menu, UIKeyPress.BACK)
    assertEqual(recording.pops, 0, "The times back left while a configuration misses a key")

    configuration.Swap1 = swap1
    menu:refreshUI()
    menu.page.topBar.backButton:onClick()
    assertEqual(recording.pops, 1, "The times the arrow left once the configuration is complete")
  end)
  configuration.Swap1 = swap1
  if not ok then
    error(err, 0)
  end
  logger.trace("passed test testBackStaysWhileAConfigurationIsIncomplete")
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
    local menu = InputConfigMenuScene()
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

-- With every configuration in use, the row's title, written smaller where it must, and every choice of a configuration still fit
-- in the row side by side
local function testEveryConfigurationChoiceFitsBesideTheRowsTitle()
  withBindingsPutBack(function()
    for i, configuration in ipairs(input.inputConfigurations) do
      if configuration:isEmpty() then
        bindOnlyUp(configuration, "f" .. i)
      end
    end
    local menu = TestScreen.layOutScene(InputConfigMenuScene())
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

-- Every configuration is offered while all of them are bound to a SNES, Nintendo 64 or GameCube controller
local function testConfigurationsOfNintendoControllersAreOffered()
  withSwap1OnAConnectedGamepad(function(gamepad)
    withBindingsPutBack(function()
      for _, controllerName in ipairs({"8BitDo SN30 Pro", "Nintendo 64 Controller", "Nintendo GameCube Controller"}) do
        gamepad.getName = function() return controllerName end
        for i, configuration in ipairs(input.inputConfigurations) do
          bindOnlyUp(configuration, JOYSTICK_GUID .. ":1:" .. i)
        end
        local lastConfiguration = input.inputConfigurations[input.maxConfigurations]
        bindOnlyUp(lastConfiguration, nil)
        local menu = InputConfigMenuScene()

        bindOnlyUp(lastConfiguration, JOYSTICK_GUID .. ":1:" .. input.maxConfigurations)
        menu:refreshUI()

        assertEqual(#menu.configurationGroup.buttons, input.maxConfigurations, "The choices once all are bound to a " .. controllerName)
      end
    end)
  end)
end

-- A picked configuration emptied while an earlier one is the empty one offered is no longer offered, so the first is picked
local function testAPickedConfigurationNoLongerOfferedLeavesTheFirstPicked()
  withBindingsPutBack(function()
    bindOnlyUp(input.inputConfigurations[2], nil)
    bindOnlyUp(input.inputConfigurations[3], "f3")
    local menu = InputConfigMenuScene()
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
    local menu = InputConfigMenuScene()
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
    local menu = InputConfigMenuScene()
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

-- Returns the labels under the element whose text is one of the texts, by their text
---@param element UiElement
---@param texts table<string, true>
---@param found table<string, UiElement>?
---@return table<string, UiElement>
local function labelsWithTexts(element, texts, found)
  found = found or {}
  if element.TYPE == "Label" and texts[element.text] then
    found[element.text] = element
  end
  for _, child in ipairs(element.children) do
    labelsWithTexts(child, texts, found)
  end
  return found
end

-- The key rows are over the menu background, and each section's heading sits on a backing so it reads over it
local function testTheMenuBackgroundIsUnderTheMenuAndEachHeadingIsOnABacking()
  local menu = InputConfigMenuScene()
  assert(menu.showsMenuBackground, "the input configuration shows the menu background")
  local headings = {input_section_moving = true, input_section_actions = true, input_section_other = true}
  local labels = labelsWithTexts(menu.keysMenu, headings)
  for heading in pairs(headings) do
    local label = labels[heading]
    assert(label, "no heading " .. heading)
    assertEqual(label.parent.TYPE, "BackingPanel", "What the heading " .. heading .. " sits on")
  end
  logger.trace("passed test testTheMenuBackgroundIsUnderTheMenuAndEachHeadingIsOnABacking")
end

testAnIdleFrameKeepsTheConfigurationChoices()
testDisconnectingAGamepadRenamesItsBindings()
testTheKeyRowsScrollUnderABarHoldingTheTopBarTheConfigurationRowAndTheButtons()
testOnAPhoneTheColumnIsTheScreenLess12EachSide()
testTheNewControllerMessageFitsTheColumn()
testUpAndDownMoveBetweenTheConfigurationRowTheButtonsAndTheKeys()
testATapOnTheConfigurationRowSelectsIt()
testSelectingAKeyRowScrollsItIntoView()
testRightOnTheConfigurationRowPicksTheNextConfiguration()
testBackStaysWhileAConfigurationIsIncomplete()
testEveryConfigurationChoiceFitsBesideTheRowsTitle()
testConfigurationsOfNintendoControllersAreOffered()
testAPickedConfigurationNoLongerOfferedLeavesTheFirstPicked()
testAnotherConfigurationAmongTheSameChoicesIsPicked()
testLeavingSavesBindingsNotYetSaved()
testTheMenuBackgroundIsUnderTheMenuAndEachHeadingIsOnABacking()
