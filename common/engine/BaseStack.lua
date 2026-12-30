local consts = require("common.engine.consts")
local class = require("common.lib.class")
local Signal = require("common.lib.signal")
local GarbageQueue = require("common.engine.GarbageQueue")
local RollbackBuffer = require("common.engine.RollbackBuffer")
local MatchRules = require("common.data.MatchRules")

---@class BaseStack : CanRollback
---@field engineVersion string
---@field which integer identifier of the Stack within the Match
---@field is_local boolean effectively if the Stack is receiving its inputs via local input
---@field framesBehindArray integer[] Records how far behind the stack was at each match clock time
---@field framesBehind integer How far behind the stack is at the current Match clock time
---@field clock integer how many times run has been called; this is equivalent to how many inputs have been processed;<br>This is the chief timer to measure synchronicity and the driver of rollback and inputs
---@field stopWatch integer how many times the game physics have run; unlike a clock and just like a stopWatch this frame timer only runs when the simulation is running
---@field stopWatchIsRunning boolean if the stack is running the game physics during runs
---@field game_over_clock integer What the clock time was when the Stack went game over; 0 or less while it is still in
---@field do_countdown boolean if the stack is currently performing a countdown / will perform a countdown at the start of the match;<br> this is state, the value will change at the end of countdown
---@field countdown_timer boolean? ephemeral timer used for tracking countdown progress at the start of the game
---@field outgoingGarbage GarbageQueue
---@field incomingGarbage GarbageQueue
---@field rollbackBuffer RollbackBuffer A specialized class to manage memory for rollback data
---@field oldestFrameNeeded number the oldest frame the stack may still go back to, whose copies are kept; math.huge if there is none
---@field rollbackCount integer How many times the stack has been rolled back
---@field lastRollbackFrame integer the clock time before the Stack was last rolled back \n
--- -1 if it has not been rolled back yet (or should not run back to its pre-rollback frame)
---@field acknowledgedInputCount integer? how many inputs of a stack played here the server of an online match passed on, the only
--- ones it can't replace anymore; nil for a stack whose inputs are all final
---@field health integer Reaching 0 typically means game over (depends on the stackOverConditions)
---@field play_to_end boolean?
---@field max_runs_per_frame integer How many times run() may be called within a single Match:run; used to keep stacks synchronous in various scenarios
---@field TYPE string
---@field supportedStackOverConditions StackOverCondition[]
---@field supportedStackWinConditions StackWinCondition[]
---@field stackOverConditions table<StackOverCondition, any> Array of enumerated values signifying ways of going game over
---@field stackWinConditions table<StackWinCondition, any> Array of enumerated values signifying ways of ending the game without going game over

---@class BaseStack : Signal
local BaseStack = class(
---@param self BaseStack
function(self, args)
  assert(args.is_local ~= nil)
  assert(args.stackWinConditions)
  assert(args.stackOverConditions)
  self.engineVersion = args.engineVersion
  self.which = args.which or 1
  self.is_local = args.is_local

  for stackOverCondition, _ in ipairs(args.stackOverConditions) do
    if not self:supportsGameOverCondition(stackOverCondition) then
      error(self.TYPE .. " does not support stack over condition " .. stackOverCondition)
    end
  end

  for stackWinCondition, _ in ipairs(args.stackWinConditions) do
    if not self:supportsGameWinCondition(stackWinCondition) then
      error(self.TYPE .. " does not support stack win condition " .. stackWinCondition)
    end
  end

  self.stackOverConditions = args.stackOverConditions
  self.stackWinConditions = args.stackWinConditions

  self.framesBehindArray = {}
  self.framesBehind = 0
  self.clock = 0
  self.stopWatch = 0
  self.stopWatchIsRunning = true
  self.game_over_clock = -1 -- the exact clock frame the stack lost, -1 while alive
  Signal.turnIntoEmitter(self)
  self:createSignal("gameOver")
  self:createSignal("finishedRun")
  self:createSignal("rollbackPerformed")
  self:createSignal("rollbackSaved")

  -- the stack pushes the garbage it produces into this queue
  self.outgoingGarbage = GarbageQueue()
  -- after completing the inTransit delay garbage sits in this queue ready to be popped as soon as the stack allows it
  self.incomingGarbage = GarbageQueue()

  self.rollbackBuffer = RollbackBuffer(consts.MAX_LAG + 1)
  self.oldestFrameNeeded = math.huge
  self.rollbackCount = 0
  self.lastRollbackFrame = -1
end)

BaseStack.TYPE = "BaseStack"
BaseStack.supportedStackOverConditions = { MatchRules.StackOverConditions.HEALTH }
BaseStack.supportedStackWinConditions = {}

---@param enable boolean
function BaseStack:enableCatchup(enable)
  self.play_to_end = enable
end

---@param matchClock integer
function BaseStack:updateFramesBehind(matchClock)
  local framesBehind = matchClock - self.clock
  self.framesBehindArray[matchClock] = framesBehind
  self.framesBehind = framesBehind
end

function BaseStack:receiveGarbage(garbageDelivery)
  self.incomingGarbage:pushTable(garbageDelivery)
end

---@param doCountdown boolean
function BaseStack:setCountdown(doCountdown)
  self.do_countdown = doCountdown
  self.stopWatchIsRunning = not self.do_countdown
end

---@param maxRunsPerFrame integer
function BaseStack:setMaxRunsPerFrame(maxRunsPerFrame)
  self.max_runs_per_frame = maxRunsPerFrame
end

---@return boolean
function BaseStack:behindRollback()
  if self.lastRollbackFrame > self.clock then
    return true
  end

  return false
end

---@param gameOverCondition GameOverConditions
---@return boolean
function BaseStack:supportsGameOverCondition(gameOverCondition)
  for _, enum in ipairs(self.supportedStackOverConditions) do
    if gameOverCondition == enum then
      return true
    end
  end

  return false
end

---@param gameWinCondition GameWinConditions
---@return boolean
function BaseStack:supportsGameWinCondition(gameWinCondition)
  for _, enum in ipairs(self.supportedStackWinConditions) do
    if gameWinCondition == enum then
      return true
    end
  end

  return false
end

-- Saves state in backups in case its needed for rollback
-- NOTE: the clock time is the save state for simulating right BEFORE that clock time is simulated
function BaseStack:saveForRollback()
  self.rollbackBuffer:growToKeepFrame(self.oldestFrameNeeded)
  local copy = self.rollbackBuffer:getOldest()
  if copy == nil then
    copy = {}
  end

  self:saveIntoRollbackCopy(copy)

  self.rollbackBuffer:saveCopy(self.clock, copy)
end

-- Restores the state saved for the clock frame from the rollback buffer
---@param clock integer the clock frame to rollback/rewind to if possible
---@param isRewind boolean whether this is a rewind operation
---@return boolean success if rolling back succeeded
function BaseStack:rollbackRewindToFrame(clock, isRewind)
  local copy = self.rollbackBuffer:rollbackToFrame(clock)
  if not copy then
    return false
  end

  self:restoreFromRollbackCopy(copy, clock, isRewind)

  return true
end

-- Writes the stack's state into copy
---@param copy table the table to save state into
function BaseStack:saveIntoRollbackCopy(copy)
  error("did not implement saveIntoRollbackCopy")
end

-- Restores the stack's state from copy
---@param copy table the table to restore state from
---@param clock integer the frame being restored to
---@param isRewind boolean whether this is a rewind operation
function BaseStack:restoreFromRollbackCopy(copy, clock, isRewind)
  error("did not implement restoreFromRollbackCopy")
end

-- Takes the stack's next inputs
---@param input string one or more inputs
function BaseStack:receiveConfirmedInput(input)
  error("did not implement receiveConfirmedInput")
end

function BaseStack:starting_state()
  error("did not implement starting_state")
end

-- Returns the clock until which the inputs the stack ran can't be replaced anymore
---@return integer
function BaseStack:getFinalClock()
  if self.acknowledgedInputCount then
    return math.min(self.clock, self.acknowledgedInputCount)
  end
  return self.clock
end

-- Returns if the stack went game over from inputs that can't be replaced anymore
---@return boolean
function BaseStack:hasEndedForGood()
  return self:game_ended() and self:getFinalClock() == self.clock
end

---@return boolean
function BaseStack:game_ended()
  error("did not implement game_ended")
end

---@param runsSoFar integer how many runs the Stack already did this frame
---@return boolean
function BaseStack:shouldRun(runsSoFar)
  error("did not implement shouldRun")
end

function BaseStack:run()
  error("did not implement run")
end

function BaseStack:runGameOver()
  error("did not implement runGameOver")
end

-- Returns what a replay needs to create the stack again
---@return ReplayBaseStack
function BaseStack:toReplayStack()
  error("did not implement toReplayStack")
end

-- Returns the board, stop time and shake time as a puzzle writes them, nil for a stack without a board
---@return table?
function BaseStack:toPuzzleInfo()
  return nil
end

-- Gives back what the stack took from pools shared with other stacks, once its match is over
function BaseStack:deinit()
end

return BaseStack