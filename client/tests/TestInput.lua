local Player = require("client.src.Player")
local inputManager = require("client.src.inputManager")

-- Presses a test makes the way a player does: on players with a device of their own whose keys it sets, or on every device for
-- a scene's any-player source
local TestInput = {}

-- Returns the keys of a device that has none of them down, for a test to press
---@return {isDown: table<string, any>, isPressed: table<string, number>, isUp: table<string, any>}
function TestInput.device()
  return {isDown = {}, isPressed = {}, isUp = {}}
end

-- Returns a local player who has claimed a device of its own that has no key down
---@return Player
function TestInput.playerWithDevice()
  local player = Player("TestInput", -1, true)
  local device = TestInput.device()
  player.inputConfiguration = device
  return player
end

-- Returns the input source of a new player with a device of its own that has no key down
---@return InputSource
function TestInput.playerSource()
  return TestInput.playerWithDevice().inputSource
end

-- Returns the input source of a player whose device starts the press this frame
---@param press UIKeyPress
---@return InputSource
function TestInput.sourcePressing(press)
  local inputSource = TestInput.playerSource()
  inputSource:getDevice().isDown[press.keyName] = true
  return inputSource
end

-- Runs the element's action, as a select or a click on it by a new player does
---@param element UiElement an element with an action
function TestInput.activate(element)
  local activate = assert(element.activate, "the element has no action")
  activate(element, TestInput.playerSource())
end

-- Dispatches one frame from the root in which the player's source starts the press, or presses nothing
---@param root UiElement
---@param inputSource InputSource the source of a player with a device of its own
---@param press UIKeyPress?
function TestInput.dispatch(root, inputSource, press)
  local device = inputSource:getDevice()
  if press then
    device.isDown[press.keyName] = true
  end
  root:dispatchPresses(inputSource, 0)
  if press then
    device.isDown[press.keyName] = nil
  end
end

-- Dispatches one frame to the scene in which every device starts the press, which a scene's any-player source reads
---@param scene Scene
---@param press UIKeyPress
function TestInput.dispatchToScene(scene, press)
  local isDown = inputManager.everyDevice.isDown
  isDown[press.keyName] = 1
  scene:dispatchPresses(0)
  isDown[press.keyName] = nil
end

return TestInput
