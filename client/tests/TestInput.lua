local Player = require("client.src.Player")

-- Players with a device of their own whose keys a test sets, so a test presses a key the way a player does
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

return TestInput
