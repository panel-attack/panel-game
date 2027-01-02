local class = require("common.lib.class")
local consts = require("common.engine.consts")
local InputBundle = require("common.network.InputBundle")
local InputEncoding = require("common.data.InputEncoding")
local KeyDataEncoding = require("common.data.KeyDataEncoding")

-- Times in seconds since 1970 are only this precise when counted in frames
local FRAME_PRECISION = 0.001

-- Collects the inputs of every player of a running match and bundles them for the server to send everyone, none before its frame.
-- A player's inputs end with giving up: their own, or one the server adds.
---@class ServerMatchInputBroadcaster
---@field package inputMethods InputMethod[]
---@field package receivedInputs string[][] by player number, one per frame
---@field package sentInputs string[][] by player number, those of receivedInputs that went out in bundles
---@field package isStillIn boolean[] by player number, false once the player gave up
---@field package framesLateCounts table<integer, integer>[] by player number, how often their inputs were that many frames late
---@field package matchClock integer the frame the match's clock is on, 0 before the first one
---@field package elapsedFrames integer how many frames have passed since the match began
---@field package lastBundleFrame integer the elapsedFrames at which the last bundle went out, 0 before the first one
---@overload fun(inputMethods: InputMethod[]): ServerMatchInputBroadcaster
local ServerMatchInputBroadcaster = class(
---@param self ServerMatchInputBroadcaster
---@param inputMethods InputMethod[]
function(self, inputMethods)
  self.inputMethods = inputMethods
  self.receivedInputs = {}
  self.sentInputs = {}
  self.isStillIn = {}
  self.framesLateCounts = {}
  for i = 1, #inputMethods do
    self.receivedInputs[i] = {}
    self.sentInputs[i] = {}
    self.isStillIn[i] = true
    self.framesLateCounts[i] = {}
  end
  self.matchClock = 0
  self.elapsedFrames = 0
  self.lastBundleFrame = 0
end)

-- Takes the next input a player sent, which goes out once its frame is due
---@param playerNumber integer
---@param input string the input of the player's next frame
---@return boolean isValid false if the input isn't one of the player's input method, which gives up
function ServerMatchInputBroadcaster:receiveInput(playerNumber, input)
  local isGivingUp = input == KeyDataEncoding.giveUp
  local isValid = isGivingUp or InputEncoding.BY_INPUT_METHOD[self.inputMethods[playerNumber]].isValidInput(input)
  if isGivingUp or not isValid then
    self:giveUpForPlayer(playerNumber)
  elseif self.isStillIn[playerNumber] then
    self:appendInput(playerNumber, input)
  end
  return isValid
end

-- Adds the input for the player's next frame
---@param playerNumber integer
---@param input string
function ServerMatchInputBroadcaster:appendInput(playerNumber, input)
  local received = self.receivedInputs[playerNumber]
  received[#received + 1] = input
end

-- Gives up as the player's next input, unless they already gave up. Inputs too far ahead of real time are dropped.
---@param playerNumber integer
function ServerMatchInputBroadcaster:giveUpForPlayer(playerNumber)
  if self.isStillIn[playerNumber] then
    local received = self.receivedInputs[playerNumber]
    for frame = #received, self.elapsedFrames + consts.MAX_LAG + 1, -1 do
      received[frame] = nil
    end
    self:appendInput(playerNumber, KeyDataEncoding.giveUp)
    self.isStillIn[playerNumber] = false
  end
end

-- Moves the match's clock on to the newest input anyone sent, but never ahead of real time, which it follows once nobody is in
---@param secondsSinceStart number
function ServerMatchInputBroadcaster:moveClock(secondsSinceStart)
  self.elapsedFrames = math.floor(secondsSinceStart * consts.FRAMES_PER_SECOND + FRAME_PRECISION) + 1
  local frame = self.elapsedFrames
  if self:countPlayersStillIn() > 0 then
    frame = math.min(frame, self:getNewestFrame())
  end
  if frame > self.matchClock then
    self.matchClock = frame
    self:recordFramesLate()
  end
end

-- Returns how far the player furthest ahead is
---@return integer # the last frame anyone sent an input for
function ServerMatchInputBroadcaster:getNewestFrame()
  local newestFrame = 0
  for _, received in ipairs(self.receivedInputs) do
    newestFrame = math.max(newestFrame, #received)
  end
  return newestFrame
end

-- Returns the bundle with everyone's inputs since the last one up to the frame that is due, nil if there are none.
-- The first frame is due before the match begins, so who gives up while it loads is out at once.
---@return string? body
function ServerMatchInputBroadcaster:takeBundle()
  local lastFrame = math.max(1, self.matchClock)
  local newInputs = {}
  local hasNewInputs = false
  for i, received in ipairs(self.receivedInputs) do
    local inputs = self.sentInputs[i]
    local firstNew = #inputs + 1
    for frame = firstNew, math.min(#received, lastFrame) do
      inputs[frame] = received[frame]
    end
    newInputs[i] = table.concat(inputs, "", firstNew)
    hasNewInputs = hasNewInputs or newInputs[i] ~= ""
  end
  if hasNewInputs then
    self.lastBundleFrame = self.elapsedFrames
    return InputBundle.encodeInputs(newInputs)
  end
end

-- Counts how far each player who is in is behind the match's clock, for the log
function ServerMatchInputBroadcaster:recordFramesLate()
  for i, received in ipairs(self.receivedInputs) do
    if self.isStillIn[i] then
      local framesLate = math.max(0, self.matchClock - #received)
      local counts = self.framesLateCounts[i]
      counts[framesLate] = (counts[framesLate] or 0) + 1
    end
  end
end

-- Returns if the player hasn't given up and is too far behind the match's clock or ahead of real time
---@param playerNumber integer
---@param maxFrames integer how far is allowed
---@return boolean
function ServerMatchInputBroadcaster:isPlayerOutOfStep(playerNumber, maxFrames)
  if not self.isStillIn[playerNumber] then
    return false
  end
  local frameCount = #self.receivedInputs[playerNumber]
  local isTooFarBehind = self.matchClock - frameCount > maxFrames
  local isTooFarAhead = frameCount - self.elapsedFrames > maxFrames
  return isTooFarBehind or isTooFarAhead
end

-- Returns when the next bundle is due: on the frame of the oldest input that hasn't gone out, and at most one bundle a frame
---@return number? secondsSinceStart nil while there is nothing to send
function ServerMatchInputBroadcaster:getNextBundleTime()
  local oldestFrame
  for i, received in ipairs(self.receivedInputs) do
    local firstNew = #self.sentInputs[i] + 1
    if firstNew <= #received then
      oldestFrame = math.min(oldestFrame or firstNew, firstNew)
    end
  end
  if oldestFrame then
    local bundleFrame = math.max(oldestFrame, self.lastBundleFrame + 1)
    return (bundleFrame - 1) / consts.FRAMES_PER_SECOND
  end
end

-- Returns every input that clients were sent
---@return string[][] inputs by player number, one per frame, only those that went out in bundles
function ServerMatchInputBroadcaster:getInputs()
  return self.sentInputs
end

-- Returns if the player hasn't given up
---@param playerNumber integer
---@return boolean # false once the player gave up
function ServerMatchInputBroadcaster:isPlayerStillIn(playerNumber)
  return self.isStillIn[playerNumber]
end

-- Returns if the player pressed anything during the match
---@param playerNumber integer
---@return boolean
function ServerMatchInputBroadcaster:hasPlayerPressedAnything(playerNumber)
  return InputEncoding.hasPressedAnything(self.sentInputs[playerNumber], self.inputMethods[playerNumber])
end

-- Returns how many players are still in
---@return integer # how many players haven't given up
function ServerMatchInputBroadcaster:countPlayersStillIn()
  local count = 0
  for _, isStillIn in ipairs(self.isStillIn) do
    if isStillIn then
      count = count + 1
    end
  end
  return count
end

-- Returns how many frames the player's newest input was behind the match's clock while they were in
---@param playerNumber integer
---@return integer median
---@return integer most
function ServerMatchInputBroadcaster:getFramesLateOfPlayer(playerNumber)
  local counts = self.framesLateCounts[playerNumber]
  local total = 0
  local most = 0
  for framesLate, count in pairs(counts) do
    total = total + count
    most = math.max(most, framesLate)
  end

  local median = 0
  local countSoFar = counts[0] or 0
  while countSoFar * 2 < total do
    median = median + 1
    countSoFar = countSoFar + (counts[median] or 0)
  end
  return median, most
end

return ServerMatchInputBroadcaster
