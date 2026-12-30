local ServerMatchInputBroadcaster = require("server.ServerMatchInputBroadcaster")
local consts = require("common.engine.consts")
local InputBundle = require("common.network.InputBundle")
local KeyDataEncoding = require("common.data.KeyDataEncoding")

local LEFT = KeyDataEncoding.left
local IDLE = KeyDataEncoding.idle
local GIVE_UP = KeyDataEncoding.giveUp

-- Moves the match's clock to just past the moment the frame is due and returns what goes out then
---@param inputBroadcaster ServerMatchInputBroadcaster
---@param frame integer
---@return string? body
local function takeBundleAtFrame(inputBroadcaster, frame)
  inputBroadcaster:moveClock((frame - 1) / 60 + 0.001)
  return inputBroadcaster:takeBundle()
end

---@param inputBroadcaster ServerMatchInputBroadcaster
---@param playerNumber integer
---@param count integer
local function receiveIdle(inputBroadcaster, playerNumber, count)
  for _ = 1, count do
    inputBroadcaster:receiveInput(playerNumber, IDLE)
  end
end

local function testBundleHoldsEveryPlayersNewInputs()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller", "controller"})
  inputBroadcaster:receiveInput(1, LEFT)
  inputBroadcaster:receiveInput(1, IDLE)
  inputBroadcaster:receiveInput(3, IDLE)

  local body = takeBundleAtFrame(inputBroadcaster, 2)
  assert(body)
  local inputs = InputBundle.decodeInputs(body)
  assert(#inputs == 3)
  assert(inputs[1] == LEFT .. IDLE and inputs[2] == "" and inputs[3] == IDLE)

  inputBroadcaster:receiveInput(2, LEFT)
  body = takeBundleAtFrame(inputBroadcaster, 3)
  assert(body)
  inputs = InputBundle.decodeInputs(body)
  assert(inputs[1] == "" and inputs[2] == LEFT and inputs[3] == "", "inputs are only sent once")
end

local function testAnInputIsPassedOnNoSoonerThanItsFrame()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  inputBroadcaster:receiveInput(1, LEFT)
  inputBroadcaster:receiveInput(1, IDLE)
  inputBroadcaster:receiveInput(1, LEFT)

  assert(InputBundle.decodeInputs(assert(takeBundleAtFrame(inputBroadcaster, 1)))[1] == LEFT)
  assert(table.concat(inputBroadcaster:getInputs()[1]) == LEFT, "a replay only holds inputs that were passed on")
  assert(inputBroadcaster:takeBundle() == nil)
  assert(InputBundle.decodeInputs(assert(takeBundleAtFrame(inputBroadcaster, 3)))[1] == IDLE .. LEFT)
end

local function testNoBundleWithoutNewInputs()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  assert(takeBundleAtFrame(inputBroadcaster, 4) == nil)
end

local function testGivingUpEndsTheInputs()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  inputBroadcaster:receiveInput(1, LEFT)
  inputBroadcaster:giveUpForPlayer(1)
  inputBroadcaster:receiveInput(1, LEFT)
  inputBroadcaster:giveUpForPlayer(1)
  inputBroadcaster:receiveInput(2, GIVE_UP)
  inputBroadcaster:receiveInput(2, LEFT)
  takeBundleAtFrame(inputBroadcaster, 10)
  assert(table.concat(inputBroadcaster:getInputs()[1]) == LEFT .. GIVE_UP)
  assert(table.concat(inputBroadcaster:getInputs()[2]) == GIVE_UP)
  assert(inputBroadcaster:countPlayersStillIn() == 0)
end

local function testGivingUpBeforeTheMatchBeginsIsPassedOnAtOnce()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  inputBroadcaster:giveUpForPlayer(2)
  assert(InputBundle.decodeInputs(assert(inputBroadcaster:takeBundle()))[2] == GIVE_UP)
end

local function testAPlayerTooFarBehindTheNewestInputIsOutOfStep()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  receiveIdle(inputBroadcaster, 2, 5)
  receiveIdle(inputBroadcaster, 1, 5 + consts.MAX_LAG)
  takeBundleAtFrame(inputBroadcaster, 1000)
  assert(not inputBroadcaster:isPlayerOutOfStep(2, consts.MAX_LAG), consts.MAX_LAG .. " frames behind is allowed")

  receiveIdle(inputBroadcaster, 1, 1)
  takeBundleAtFrame(inputBroadcaster, 1000)
  assert(inputBroadcaster:isPlayerOutOfStep(2, consts.MAX_LAG) and not inputBroadcaster:isPlayerOutOfStep(1, consts.MAX_LAG))
  inputBroadcaster:giveUpForPlayer(2)
  takeBundleAtFrame(inputBroadcaster, 1000)
  assert(not inputBroadcaster:isPlayerOutOfStep(2, consts.MAX_LAG) and not inputBroadcaster:isPlayerStillIn(2))
  assert(table.concat(inputBroadcaster:getInputs()[2]) == IDLE:rep(5) .. GIVE_UP)
end

local function testAPlayerTooFarAheadOfRealTimeIsOutOfStep()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  receiveIdle(inputBroadcaster, 1, 1 + consts.MAX_LAG)
  takeBundleAtFrame(inputBroadcaster, 1)
  assert(not inputBroadcaster:isPlayerOutOfStep(1, consts.MAX_LAG), consts.MAX_LAG .. " frames ahead is allowed")

  receiveIdle(inputBroadcaster, 1, 5000)
  takeBundleAtFrame(inputBroadcaster, 2)
  assert(inputBroadcaster:isPlayerOutOfStep(1, consts.MAX_LAG))
  assert(#inputBroadcaster:getInputs()[1] == 2)
  inputBroadcaster:giveUpForPlayer(1)
  takeBundleAtFrame(inputBroadcaster, 5000)
  assert(table.concat(inputBroadcaster:getInputs()[1]) == IDLE:rep(2 + consts.MAX_LAG) .. GIVE_UP)
end

-- A lone player may pause for as long as they like
local function testTheClockWaitsForInputsWhileSomeoneIsIn()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller"})
  receiveIdle(inputBroadcaster, 1, 5)
  takeBundleAtFrame(inputBroadcaster, 5)
  takeBundleAtFrame(inputBroadcaster, 5 + consts.MAX_LAG)
  assert(inputBroadcaster:getNextBundleTime() == nil)
  takeBundleAtFrame(inputBroadcaster, 6 + consts.MAX_LAG)
  assert(not inputBroadcaster:isPlayerOutOfStep(1, consts.MAX_LAG))
end

---@param inputBroadcaster ServerMatchInputBroadcaster
---@param frame integer
local function assertNextBundleIsDueOnFrame(inputBroadcaster, frame)
  local seconds = assert(inputBroadcaster:getNextBundleTime())
  assert(math.abs(seconds - (frame - 1) / 60) < 0.0001, "due after " .. seconds .. " s instead of on frame " .. frame)
  inputBroadcaster:moveClock(seconds)
  assert(inputBroadcaster:takeBundle(), "no bundle on the frame it is due")
end

local function testABundleIsDueOnTheFrameOfTheOldestInputThatIsNotSent()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  assert(inputBroadcaster:getNextBundleTime() == nil, "nothing to send")
  receiveIdle(inputBroadcaster, 1, 3)
  for frame = 1, 3 do
    assertNextBundleIsDueOnFrame(inputBroadcaster, frame)
  end
  assert(inputBroadcaster:getNextBundleTime() == nil, "everything was sent")
end

local function testOnlyOneBundleIsDueAFrame()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  receiveIdle(inputBroadcaster, 1, 10)
  takeBundleAtFrame(inputBroadcaster, 10)
  receiveIdle(inputBroadcaster, 2, 1)
  assertNextBundleIsDueOnFrame(inputBroadcaster, 11)
end

local function testUnknownInputGivesUp()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "touch", "controller", "touch"})
  inputBroadcaster:receiveInput(1, "ÿ")
  inputBroadcaster:receiveInput(2, LEFT)
  inputBroadcaster:receiveInput(3, ",")
  inputBroadcaster:receiveInput(4, "\255")
  takeBundleAtFrame(inputBroadcaster, 1)
  for i = 1, 4 do
    assert(table.concat(inputBroadcaster:getInputs()[i]) == GIVE_UP)
  end
end

local function testLatenessIsMeasuredOfOpenInputs()
  local inputBroadcaster = ServerMatchInputBroadcaster({"controller", "controller"})
  for frame = 1, 40 do
    if frame > 4 then
      inputBroadcaster:receiveInput(1, IDLE)
    end
    if frame > 12 then
      inputBroadcaster:receiveInput(2, IDLE)
    end
    takeBundleAtFrame(inputBroadcaster, frame)
  end
  local median, most = inputBroadcaster:getFramesLateOfPlayer(2)
  assert(median == 8 and most == 8, median .. "/" .. most)
  assert(inputBroadcaster:getFramesLateOfPlayer(1) == 0)
end

testBundleHoldsEveryPlayersNewInputs()
testNoBundleWithoutNewInputs()
testAnInputIsPassedOnNoSoonerThanItsFrame()
testGivingUpEndsTheInputs()
testGivingUpBeforeTheMatchBeginsIsPassedOnAtOnce()
testAPlayerTooFarBehindTheNewestInputIsOutOfStep()
testAPlayerTooFarAheadOfRealTimeIsOutOfStep()
testTheClockWaitsForInputsWhileSomeoneIsIn()
testABundleIsDueOnTheFrameOfTheOldestInputThatIsNotSent()
testOnlyOneBundleIsDueAFrame()
testUnknownInputGivesUp()
testLatenessIsMeasuredOfOpenInputs()
