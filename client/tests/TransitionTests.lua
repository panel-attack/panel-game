local Transition = require("client.src.scenes.Transitions.Transition")
local Scene = require("client.src.scenes.Scene")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local TestScreen = require("client.tests.TestScreen")
local UIKeyPress = require("client.src.input.UIKeyPress")
local inputManager = require("client.src.inputManager")

local function testBothScenesAnimateDuringTheTransition()
  local oldScene = Scene({})
  local newScene = Scene({})
  local oldTarget = {value = 0}
  local newTarget = {value = 0}
  oldScene.animator:to(oldTarget, 1, {value = 1}):ease("linear")
  newScene.animator:to(newTarget, 1, {value = 1}):ease("linear")
  local transition = Transition(0, 2)
  transition.oldScene = oldScene
  transition.newScene = newScene

  transition:update(0.5)

  assert(math.abs(oldTarget.value - 0.5) < 0.0001, "the old scene should keep animating while it is drawn, got " .. oldTarget.value)
  assert(math.abs(newTarget.value - 0.5) < 0.0001, "the new scene should animate while it is drawn, got " .. newTarget.value)
end

-- Returns the progress of a 1 second message transition updated to the time passed while every device makes the press
---@param press UIKeyPress
---@param timePassed number
---@return number
local function messageProgressPressing(press, timePassed)
  local transition = MessageTransition(0, 1, "message", false)
  transition.newScene = Scene({})
  inputManager.everyDevice.isDown[press.keyName] = 1
  local ok, err = pcall(transition.update, transition, timePassed)
  inputManager.everyDevice.isDown[press.keyName] = nil
  assert(ok, err)
  return transition.progress
end

local function testSelectSkipsTheRestOfAMessage()
  assert(messageProgressPressing(UIKeyPress.SELECT, 0.3) == 1, "Select skips the message")
end

local function testBackSkipsTheRestOfAMessage()
  assert(messageProgressPressing(UIKeyPress.BACK, 0.3) == 1, "Back skips the message")
end

local function testAMessageIsShownForAFifthOfItsTimeBeforeItCanBeSkipped()
  assert(messageProgressPressing(UIKeyPress.SELECT, 0.1) == 0.1, "the message is skipped too early")
end

local function testALongMessageFitsANarrowScreen()
  local transition = MessageTransition(0, 1, "ss_latency_error")
  local screen = TestScreen.put(transition.uiRoot, 320, 568)
  screen:layOut()
  assert(transition.label.layoutRect.width <= 320 and transition.label.lineCount > 1, "the message wraps")
end

testALongMessageFitsANarrowScreen()
testBothScenesAnimateDuringTheTransition()
testSelectSkipsTheRestOfAMessage()
testBackSkipsTheRestOfAMessage()
testAMessageIsShownForAFifthOfItsTimeBeforeItCanBeSkipped()
