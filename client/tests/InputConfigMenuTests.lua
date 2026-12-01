local InputConfigMenu = require("client.src.scenes.InputConfigMenu")
local input = require("client.src.inputManager")
local joystickManager = require("common.lib.joystickManager")
local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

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

-- A frame where nothing changes keeps the slider's device icons rather than building them again
local function testAnIdleFrameKeepsTheSlidersIcons()
  local menu = InputConfigMenu()
  local icons = {}
  for i, imageContainer in ipairs(menu.slider.imageContainers) do
    icons[i] = imageContainer
  end

  for _ = 1, 3 do
    menu:update(consts.FRAME_RATE)
  end

  assertEqual(#menu.slider.imageContainers, #icons, "The slider's icon count")
  for i, imageContainer in ipairs(menu.slider.imageContainers) do
    assert(imageContainer == icons[i], "an idle frame should keep the slider's icon " .. i)
  end
  logger.trace("passed test testAnIdleFrameKeepsTheSlidersIcons")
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

testAnIdleFrameKeepsTheSlidersIcons()
testDisconnectingAGamepadRenamesItsBindings()
