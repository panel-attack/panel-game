local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local util = require("common.lib.util")
local consts = require("common.engine.consts")

local HIGHEST_POP_LEVEL = 4
local HIGHEST_POP_INDEX = 10
local LARGEST_GARBAGE_THUD = 3

---@class AttackSound
---@field type integer one of consts.ATTACK_TYPE
---@field size integer panels of a combo, links of a chain or metal panels of a shock
---@field frame integer the stopWatch of the stack that attacked, as its garbage was earned

-- What happened in one frame of a stack that can make a sound
---@class StackSoundFrame
---@field stack ClientStack
---@field hasSwapped boolean?
---@field hasMovedCursor boolean?
---@field hasPanelLanded boolean?
---@field attack AttackSound?
---@field hasMatchedGarbage boolean?
---@field endedChainSize integer? links of the chain that ended
---@field garbageThud integer? 1 to 3 by the height of the garbage that landed
---@field isShakeGrowing boolean? if the garbage that landed shakes the stack more than what shook it before
---@field popLevel integer? 1 to 4 by the chain's links, nil if nothing popped
---@field popIndex integer? 1 to 10 by how many panels of the match popped before

-- Records what happens on a stack that can make a sound, as its engine runs. It decides nothing about what is heard.
---@class StackSoundRecorder
---@field stack ClientStack
---@field engine Stack|SimulatedStack
---@field frames StackSoundFrame[] the list each frame with something to hear is added to
---@field frame StackSoundFrame? the frame that is running, nil while nothing happened in it
---@field poppedPanelIndex integer how many panels of the last match had popped
---@field hasPopped boolean
---@field landingClocksByGarbageId table<integer, integer> when the last recorded landing of each garbage was
---@field rollbackFrame integer the frame the last rollback took the stack back to
---@field poppedGarbageIndex integer? how many garbage panels had popped in this frame
---@overload fun(stack: PlayerStack|ChallengeModePlayerStack, frames: StackSoundFrame[]): StackSoundRecorder
local StackSoundRecorder = class(
---@param self StackSoundRecorder
---@param stack PlayerStack|ChallengeModePlayerStack
---@param frames StackSoundFrame[]
function(self, stack, frames)
  self.stack = stack
  self.engine = stack.engine
  self.frames = frames
  self.poppedPanelIndex = 1
  self.hasPopped = false
  self.landingClocksByGarbageId = {}
  self.rollbackFrame = 0

  local engine = self.engine
  if engine.TYPE == "SimulatedStack" then
    self:connectToAttackEngine()
  else
    engine:connectSignal("matched", self, self.onMatched)
    engine:connectSignal("chainEnded", self, self.recordEndOfChain)
    engine:connectSignal("panelPop", self, self.onPanelPop)
    engine:connectSignal("panelLanded", self, self.onPanelLanded)
    engine:connectSignal("cursorMoved", self, self.onCursorMoved)
    engine:connectSignal("panelsSwapped", self, self.onPanelsSwapped)
    engine:connectSignal("rollbackPerformed", self, self.onRollbackPerformed)
  end
  engine:connectSignal("finishedRun", self, self.onFinishedRun)
end)

-- Attack patterns that queue garbage only up to a limit, such as a combo storm, stay silent: an attack every frame only buzzes
function StackSoundRecorder:connectToAttackEngine()
  local engine = self.engine
  if engine.attackEngine.disableQueueLimit then
    engine.attackEngine:connectSignal("attackSent", self, self.recordAttack)
    engine.outgoingGarbage:connectSignal("chainEnded", self, self.onSimulatedChainEnded)
  end
end

---@return StackSoundFrame
function StackSoundRecorder:getRunningFrame()
  local frame = self.frame or {stack = self.stack}
  self.frame = frame
  return frame
end

---@param isChainLink boolean
---@param chainSize integer
---@param comboSize integer
---@param metalCount integer
function StackSoundRecorder:recordAttack(isChainLink, chainSize, comboSize, metalCount)
  local frame = self.engine.stopWatch
  if metalCount > 0 then
    self:getRunningFrame().attack = {type = consts.ATTACK_TYPE.shock, size = metalCount, frame = frame}
  elseif isChainLink then
    self:getRunningFrame().attack = {type = consts.ATTACK_TYPE.chain, size = chainSize, frame = frame}
  elseif comboSize > 3 then
    self:getRunningFrame().attack = {type = consts.ATTACK_TYPE.combo, size = comboSize, frame = frame}
  end
end

---@param chainSize integer
function StackSoundRecorder:recordEndOfChain(chainSize)
  self:getRunningFrame().endedChainSize = chainSize
end

---@param chainGarbage table
function StackSoundRecorder:onSimulatedChainEnded(chainGarbage)
  self:recordEndOfChain(#chainGarbage.linkTimes + 1)
end

---@param engine Stack
---@param attackGfxOrigin table
---@param isChainLink boolean
---@param comboSize integer
---@param metalCount integer
---@param garbagePanelCount integer
function StackSoundRecorder:onMatched(engine, attackGfxOrigin, isChainLink, comboSize, metalCount, garbagePanelCount)
  self:recordAttack(isChainLink, engine.chain_counter, comboSize, metalCount)
  if garbagePanelCount > 0 then
    self:getRunningFrame().hasMatchedGarbage = true
  end
end

---@param panel Panel
function StackSoundRecorder:onPanelPop(panel)
  self.hasPopped = true
  if panel.isGarbage then
    self.poppedGarbageIndex = panel.pop_index
  else
    self.poppedPanelIndex = panel.combo_index
  end
end

---@param panel Panel
function StackSoundRecorder:onPanelLanded(panel)
  local engine = self.engine
  if panel.isGarbage then
    local isVisible = panel.row <= engine.height
    if panel.shake_time and isVisible and not tableUtils.contains(engine.garbageLandedThisFrame, panel.garbageId) then
      self:recordGarbageLanding(panel)
    end
  elseif panel.state == "falling" then
    self:getRunningFrame().hasPanelLanded = true
  end
end

function StackSoundRecorder:onRollbackPerformed()
  self.rollbackFrame = self.engine.clock
end

-- A late attack rolls the stack back and may land on a frame it had already run, where its landing wasn't heard yet. Garbage
-- whose landing the rollback took back only lands again.
---@param panel Panel
function StackSoundRecorder:recordGarbageLanding(panel)
  local engine = self.engine
  local lastLandingClock = self.landingClocksByGarbageId[panel.garbageId]
  self.landingClocksByGarbageId[panel.garbageId] = engine.clock

  local isRunAgain = engine.clock < engine.lastRollbackFrame
  local wasLandingTakenBack = lastLandingClock ~= nil and lastLandingClock >= self.rollbackFrame
  if not isRunAgain or not wasLandingTakenBack then
    local frame = self:getRunningFrame()
    frame.garbageThud = math.max(frame.garbageThud or 0, math.min(panel.height, LARGEST_GARBAGE_THUD))
  end
end

-- A held direction moves the cursor with a sound on its first frame and on the first one it repeats
---@param previousRow integer
---@param previousColumn integer
function StackSoundRecorder:onCursorMoved(previousRow, previousColumn)
  local engine = self.engine
  local hasMoved = engine.cur_row ~= previousRow or engine.cur_col ~= previousColumn
  local isMoveHeard = engine.cur_timer == 0 or engine.cur_timer == engine.cur_wait_time
  if hasMoved and isMoveHeard and not engine.do_countdown then
    self:getRunningFrame().hasMovedCursor = true
  end
end

function StackSoundRecorder:onPanelsSwapped()
  self:getRunningFrame().hasSwapped = true
end

-- Hands over what happened in the frame, unless the stack is catching up with its player. Of a frame that a rollback runs again
-- that is only garbage that hadn't landed before.
function StackSoundRecorder:onFinishedRun()
  local engine = self.engine
  local isRunAgain = engine.clock <= engine.lastRollbackFrame
  if self.hasPopped and not isRunAgain then
    self:recordPop()
  end
  local frame = self.frame
  if frame and isRunAgain then
    frame = frame.garbageThud and {stack = self.stack, garbageThud = frame.garbageThud}
  end
  if frame and not engine.play_to_end then
    frame.isShakeGrowing = frame.garbageThud and engine.shake_time > engine.prev_shake_time
    self.frames[#self.frames + 1] = frame
  end
  self.frame = nil
  self.hasPopped = false
  self.poppedGarbageIndex = nil
end

-- Garbage pops on from the sound that the match that cleared it ended on
function StackSoundRecorder:recordPop()
  local frame = self:getRunningFrame()
  frame.popLevel = util.bound(1, self.engine.chain_counter, HIGHEST_POP_LEVEL)
  frame.popIndex = math.min((self.poppedGarbageIndex or 0) + self.poppedPanelIndex, HIGHEST_POP_INDEX)
end

return StackSoundRecorder
