local class = require("common.lib.class")

---@alias AttackKind "chain" | "combo" | "metal"

-- An attack starting, or leaving the telegraph.
---@class AttackEvent
---@field frame integer the sender's stopWatch
---@field historyIndex integer where the garbage is in the sender's GarbageQueue.history
---@field orderInFrame integer its place among the events of the same kind on the same frame
---@field garbage Garbage
---@field isLeavingTelegraph boolean

-- An attack that started and hasn't left the telegraph yet.
---@class TelegraphedAttack
---@field historyIndex integer where the garbage is in the sender's GarbageQueue.history
---@field kind AttackKind
---@field startFrame integer the frame its garbage was earned on, a chain's first link
---@field targetIndex integer? the index of the stack it is aimed at, nil if nobody is left

-- Whom a kind of attack was last aimed at.
---@class LastPickedTarget
---@field startFrame integer the frame the attack started on
---@field targetIndex integer the index of the stack

-- Whom a stack's attacks are aimed at after one event. Never changed once the next one is made.
---@class AttackDecision
---@field frame integer
---@field decidedEventCount integer how many of the attack events were decided
---@field lastPickedTargets table<AttackKind, LastPickedTarget> where the turns of each kind are
---@field telegraphedAttacks TelegraphedAttack[] oldest first
---@field garbageLanding GarbageLanding? the landing it added

-- Aims the attacks of one stack at its opponents in turn, chains, combos and metal each going round on their own.
-- Only the players' inputs decide it, so every client aims the same. Decisions can be undone from any frame and made again.
---@class AttackTurns
---@field garbageRouter GarbageRouter
---@field stackIndex integer
---@field opponentTurnOrder integer[] stack indexes in the order they take turns
---@field attackEvents AttackEvent[] in the order they are decided
---@field attackDecisions AttackDecision[] oldest first
---@field lastDecidedFrame integer everything up to it is decided
---@field readHistoryLength integer how much of the sender's GarbageQueue.history was read
---@field lastReadTransitTime integer the latest due time among the sender's garbage in transit that was read
---@overload fun(garbageRouter: GarbageRouter, stackIndex: integer, opponentTurnOrder: integer[]): AttackTurns
local AttackTurns = class(
---@param self AttackTurns
---@param garbageRouter GarbageRouter
---@param stackIndex integer
---@param opponentTurnOrder integer[]
function(self, garbageRouter, stackIndex, opponentTurnOrder)
  self.garbageRouter = garbageRouter
  self.stackIndex = stackIndex
  self.opponentTurnOrder = opponentTurnOrder
  self.attackEvents = {}
  self.attackDecisions = {{frame = -1, decidedEventCount = 0, lastPickedTargets = {}, telegraphedAttacks = {}}}
  self.lastDecidedFrame = -1
  self.readHistoryLength = 0
  self.lastReadTransitTime = -1
end)

-- Returns which of the three rounds of turns the garbage takes part in.
---@param garbage Garbage
---@return AttackKind
local function getAttackKind(garbage)
  if garbage.isChain then
    return "chain"
  elseif garbage.isMetal then
    return "metal"
  end
  return "combo"
end

-- Returns whether event is decided before otherEvent. Attacks start before others of the same frame leave the telegraph.
---@param event AttackEvent
---@param otherEvent AttackEvent
---@return boolean
local function isEventBefore(event, otherEvent)
  if event.frame ~= otherEvent.frame then
    return event.frame < otherEvent.frame
  elseif event.isLeavingTelegraph ~= otherEvent.isLeavingTelegraph then
    return otherEvent.isLeavingTelegraph
  end
  return event.orderInFrame < otherEvent.orderInFrame
end

-- Returns whether a stack going game over on gameOverFrame is decided before event: after the attacks that start on that
-- frame, but before those that leave the telegraph.
---@param gameOverFrame integer
---@param event AttackEvent? nil if there is none left
---@return boolean
local function isGameOverBeforeEvent(gameOverFrame, event)
  if not event or gameOverFrame < event.frame then
    return true
  end
  return gameOverFrame == event.frame and event.isLeavingTelegraph
end

-- Returns where garbage is in the history of the queue it was pushed to. Errors if it isn't there.
---@param garbageQueue GarbageQueue
---@param garbage Garbage
---@return integer
local function findHistoryIndex(garbageQueue, garbage)
  for i = #garbageQueue.history, 1, -1 do
    if garbageQueue.history[i] == garbage then
      return i
    end
  end
  error("the garbage was never in the queue")
end

-- Adds an event for each attack that started and each that left the telegraph since the last call.
---@param garbageQueue GarbageQueue the sender's outgoing garbage
function AttackTurns:readNewAttackEvents(garbageQueue)
  local transitTimers = garbageQueue.transitTimers
  local firstNewTransit = transitTimers.last + 1
  while firstNewTransit > transitTimers.first and transitTimers[firstNewTransit - 1] > self.lastReadTransitTime do
    firstNewTransit = firstNewTransit - 1
  end
  if #garbageQueue.history == self.readHistoryLength and firstNewTransit > transitTimers.last then
    return
  end

  local newEvents = {}
  for i = self.readHistoryLength + 1, #garbageQueue.history do
    local garbage = garbageQueue.history[i]
    local startFrame = garbage.frameEarned
    local linkTimes = garbage.linkTimes
    if linkTimes then
      startFrame = linkTimes[1]
    end
    newEvents[#newEvents + 1] = {
      frame = startFrame,
      historyIndex = i,
      orderInFrame = i,
      garbage = garbage,
      isLeavingTelegraph = false
    }
  end
  self.readHistoryLength = #garbageQueue.history

  for i = firstNewTransit, transitTimers.last do
    local transitTime = transitTimers[i]
    for order, garbage in ipairs(garbageQueue.garbageInTransit[transitTime]) do
      newEvents[#newEvents + 1] = {
        frame = transitTime - GARBAGE_DELAY_LAND_TIME,
        historyIndex = findHistoryIndex(garbageQueue, garbage),
        orderInFrame = order,
        garbage = garbage,
        isLeavingTelegraph = true
      }
    end
    self.lastReadTransitTime = transitTime
  end

  table.sort(newEvents, isEventBefore)
  for _, event in ipairs(newEvents) do
    self.attackEvents[#self.attackEvents + 1] = event
  end
end

-- Returns whom the attacks are aimed at now.
---@return AttackDecision
function AttackTurns:getLatestDecision()
  return self.attackDecisions[#self.attackDecisions]
end

-- Forgets what the sender did from frame on, for when its stack was rolled back to it.
---@param frame integer
---@param historyLength integer how long the sender's GarbageQueue.history is after the rollback
function AttackTurns:forgetAttackEventsFromFrame(frame, historyLength)
  self:undoDecisionsFromFrame(frame)
  for i = #self.attackEvents, 1, -1 do
    if self.attackEvents[i].frame < frame then
      break
    end
    self.attackEvents[i] = nil
  end
  self.readHistoryLength = math.min(self.readHistoryLength, historyLength)
  self.lastReadTransitTime = math.min(self.lastReadTransitTime, frame - 1 + GARBAGE_DELAY_LAND_TIME)
end

-- Takes back every decision made for frame or later and the garbage they landed. The events stay, to be decided again.
---@param frame integer
function AttackTurns:undoDecisionsFromFrame(frame)
  for i = #self.attackDecisions, 1, -1 do
    local decision = self.attackDecisions[i]
    if decision.frame < frame then
      break
    end
    if decision.garbageLanding then
      self.garbageRouter:takeBackLanding(decision.garbageLanding)
    end
    self.attackDecisions[i] = nil
  end
  self.lastDecidedFrame = math.min(self.lastDecidedFrame, frame - 1)
end

-- Decides everything that happened up to lastFrame and isn't decided yet, in the order it happened.
---@param lastFrame integer
function AttackTurns:decideTargetsUntilFrame(lastFrame)
  local event = self.attackEvents[self:getLatestDecision().decidedEventCount + 1]
  local gameOverFrame = self.garbageRouter:getNextGameOverFrame(self.lastDecidedFrame, lastFrame)
  while event or gameOverFrame do
    if gameOverFrame and isGameOverBeforeEvent(gameOverFrame, event) then
      self:moveAttacksToStacksStillIn(gameOverFrame)
      gameOverFrame = self.garbageRouter:getNextGameOverFrame(gameOverFrame, lastFrame)
    else
      if event.isLeavingTelegraph then
        self:sendAttackToTarget(event)
      else
        self:aimNewAttack(event)
      end
      event = self.attackEvents[self:getLatestDecision().decidedEventCount + 1]
    end
  end
  self.lastDecidedFrame = math.max(self.lastDecidedFrame, lastFrame)
end

-- Adds a decision that starts out like the latest one.
---@param frame integer
---@return AttackDecision # the new one, for the caller to change
function AttackTurns:addCopyOfLatestDecision(frame)
  local latestDecision = self:getLatestDecision()
  local decision = {
    frame = frame,
    decidedEventCount = latestDecision.decidedEventCount,
    lastPickedTargets = shallowcpy(latestDecision.lastPickedTargets),
    telegraphedAttacks = shallowcpy(latestDecision.telegraphedAttacks)
  }
  self.attackDecisions[#self.attackDecisions + 1] = decision
  return decision
end

-- Aims an attack on the frame it starts. A chain keeps the target while it grows.
---@param event AttackEvent of the attack starting
function AttackTurns:aimNewAttack(event)
  local decision = self:addCopyOfLatestDecision(event.frame)
  decision.decidedEventCount = decision.decidedEventCount + 1
  local kind = getAttackKind(event.garbage)
  decision.telegraphedAttacks[#decision.telegraphedAttacks + 1] = {
    historyIndex = event.historyIndex,
    kind = kind,
    startFrame = event.frame,
    targetIndex = self:pickTargetInTurn(decision, kind, event.frame)
  }
end

-- Takes an attack off the telegraph and lands its garbage on the target. From here on it is gone if the target goes out.
---@param event AttackEvent of the attack leaving the telegraph
function AttackTurns:sendAttackToTarget(event)
  local decision = self:addCopyOfLatestDecision(event.frame)
  decision.decidedEventCount = decision.decidedEventCount + 1
  for i, attack in ipairs(decision.telegraphedAttacks) do
    if attack.historyIndex == event.historyIndex then
      table.remove(decision.telegraphedAttacks, i)
      if attack.targetIndex then
        decision.garbageLanding = self.garbageRouter:landOnTarget(self.stackIndex, attack.targetIndex, event)
      end
      return
    end
  end
  error("garbage left the telegraph without starting an attack")
end

-- Aims the attacks still on the telegraph whose target is out by frame at the next opponents, the oldest attack first.
---@param frame integer
function AttackTurns:moveAttacksToStacksStillIn(frame)
  if self.garbageRouter:isStackGameOverByFrame(self.stackIndex, frame) then
    return
  end
  local decision
  for i, attack in ipairs(self:getLatestDecision().telegraphedAttacks) do
    if attack.targetIndex and self.garbageRouter:isStackGameOverByFrame(attack.targetIndex, frame) then
      decision = decision or self:addCopyOfLatestDecision(frame)
      decision.telegraphedAttacks[i] = {
        historyIndex = attack.historyIndex,
        kind = attack.kind,
        startFrame = attack.startFrame,
        targetIndex = self:pickTargetInTurn(decision, attack.kind, attack.startFrame)
      }
    end
  end
end

-- Returns the next opponent in turn that is still in. Attacks of one kind that started on the same frame, such as the
-- pieces of a large combo, all get the same one.
---@param decision AttackDecision its frame decides who is still in; the pick is noted in it
---@param kind AttackKind
---@param startFrame integer the frame the attack started on
---@return integer? stackIndex nil if nobody is left
function AttackTurns:pickTargetInTurn(decision, kind, startFrame)
  local lastPick = decision.lastPickedTargets[kind]
  local isPieceOfLastPick = lastPick and lastPick.startFrame == startFrame
  if isPieceOfLastPick and not self.garbageRouter:isStackGameOverByFrame(lastPick.targetIndex, decision.frame) then
    return lastPick.targetIndex
  end

  local lastTurn = 0
  if lastPick then
    lastTurn = self:getTurnOfOpponent(lastPick.targetIndex)
  end
  for i = 1, #self.opponentTurnOrder do
    local targetIndex = self.opponentTurnOrder[(lastTurn + i - 1) % #self.opponentTurnOrder + 1]
    if not self.garbageRouter:isStackGameOverByFrame(targetIndex, decision.frame) then
      decision.lastPickedTargets[kind] = {startFrame = startFrame, targetIndex = targetIndex}
      return targetIndex
    end
  end
end

-- Returns the opponent's place in opponentTurnOrder. Errors for a stack that isn't an opponent.
---@param opponentIndex integer the index of its stack
---@return integer
function AttackTurns:getTurnOfOpponent(opponentIndex)
  for turn, stackIndex in ipairs(self.opponentTurnOrder) do
    if stackIndex == opponentIndex then
      return turn
    end
  end
  error("stack " .. opponentIndex .. " is not an opponent of stack " .. self.stackIndex)
end

return AttackTurns
