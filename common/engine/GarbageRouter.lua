local class = require("common.lib.class")
local AttackTurns = require("common.engine.AttackTurns")

-- A stack that takes the garbage of an attack engine takes no more while it holds this many pieces.
local MAX_PIECES_WAITING_FROM_ATTACK_ENGINE = 72

-- A piece of garbage on its way to a stack, or that already landed on it.
---@class GarbageLanding
---@field frame integer the target's stopWatch it is due to land on
---@field landedFrame integer? the target's stopWatch it landed on, nil while it hasn't
---@field senderIndex integer the index of the stack that sent it
---@field targetIndex integer the index of the stack it lands on
---@field orderInFrame integer its place among the garbage its source sent on the same frame
---@field garbage Garbage
---@field isTakenBack boolean? its source is being run again and may not send it this time

-- Moves the garbage of a match from the stacks that send it to those it lands on, aimed by AttackTurns. When late inputs
-- change who is out or what a stack sent, it aims again and rolls back the stacks that ran with other garbage.
---@class GarbageRouter
---@field match Match
---@field attackTurnsByStack AttackTurns[] by stack index
---@field landingsByTarget GarbageLanding[][] by the index of the stack they land on, in the order they land
---@field landedCounts integer[] by stack index, how many of the stack's landings have landed
---@field takenBackLandings GarbageLanding[]
---@field gameOverFrames number[] by stack index, the first frame the stack no longer plays, math.huge while it is still in
---@field sortedGameOverFrames integer[] those of the stacks that are out
---@field firstChangedFrames number[] by stack index, the first frame other garbage lands on the stack than when it ran
---@overload fun(match: Match): GarbageRouter
local GarbageRouter

-- Returns the stacks a stack sends garbage to, in seat order beginning with the seat after its own.
---@param match Match
---@param stackIndex integer
---@return integer[] opponentTurnOrder their stack indexes
local function createOpponentsInTurn(match, stackIndex)
  local opponentTurnOrder = {}
  for _, target in ipairs(match.garbageTargets[stackIndex]) do
    opponentTurnOrder[#opponentTurnOrder + 1] = target.which
  end
  local stackCount = #match.stacks
  table.sort(opponentTurnOrder, function(a, b)
    return (a - stackIndex) % stackCount < (b - stackIndex) % stackCount
  end)
  return opponentTurnOrder
end

GarbageRouter = class(
---@param self GarbageRouter
---@param match Match with all its stacks and targets
function(self, match)
  self.match = match
  self.attackTurnsByStack = {}
  self.landingsByTarget = {}
  self.landedCounts = {}
  self.takenBackLandings = {}
  self.gameOverFrames = {}
  self.sortedGameOverFrames = {}
  self.firstChangedFrames = {}
  for i = 1, #match.stacks do
    self.attackTurnsByStack[i] = AttackTurns(self, i, createOpponentsInTurn(match, i))
    self.landingsByTarget[i] = {}
    self.landedCounts[i] = 0
    self.gameOverFrames[i] = math.huge
    self.firstChangedFrames[i] = math.huge
  end
end)

-- Returns whether the stack no longer plays on frame.
---@param stackIndex integer
---@param frame integer
---@return boolean
function GarbageRouter:isStackGameOverByFrame(stackIndex, frame)
  return self.gameOverFrames[stackIndex] <= frame
end

-- Returns the first frame after frame, and no later than lastFrame, that a stack went out on.
---@param frame integer
---@param lastFrame integer
---@return integer? # nil if none did
function GarbageRouter:getNextGameOverFrame(frame, lastFrame)
  local nextGameOverFrame
  for i = #self.sortedGameOverFrames, 1, -1 do
    local gameOverFrame = self.sortedGameOverFrames[i]
    if gameOverFrame <= frame then
      break
    end
    if gameOverFrame <= lastFrame then
      nextGameOverFrame = gameOverFrame
    end
  end
  return nextGameOverFrame
end

-- Lands the garbage due on the frame the stack runs next and returns it. Garbage of one frame lands in the order of its
-- senders' seats. A stack full of an attack engine's garbage gets it once it has room, the garbage of one frame at a time.
---@param stack BaseStack
---@return Garbage[]? # nil if none lands
function GarbageRouter:takeGarbageLandingOnStack(stack)
  local landings = self.landingsByTarget[stack.which]
  local landing = landings[self.landedCounts[stack.which] + 1]
  if not landing or landing.frame > stack.stopWatch then
    return nil
  end
  local incomingGarbage = stack.incomingGarbage
  if incomingGarbage.illegalStuffIsAllowed and #incomingGarbage.stagedGarbage >= MAX_PIECES_WAITING_FROM_ATTACK_ENGINE then
    return nil
  end

  local dueFrame = landing.frame
  local garbageDelivery = {}
  while landing and landing.frame == dueFrame do
    garbageDelivery[#garbageDelivery + 1] = landing.garbage
    landing.landedFrame = stack.stopWatch
    self.match.stacks[landing.senderIndex].outgoingGarbage:removeTransit(dueFrame)
    self.landedCounts[stack.which] = self.landedCounts[stack.which] + 1
    landing = landings[self.landedCounts[stack.which] + 1]
  end
  return garbageDelivery
end

-- Takes note of the attacks the stack started and sent on the frame it just ran.
---@param stack BaseStack
function GarbageRouter:readAttacksOfStack(stack)
  self.attackTurnsByStack[stack.which]:readNewAttackEvents(stack.outgoingGarbage)
end

-- Forgets what the stack sent and what landed on it from the frame on it was rolled back to.
---@param stack BaseStack
function GarbageRouter:onStackRolledBack(stack)
  self.attackTurnsByStack[stack.which]:forgetAttackEventsFromFrame(stack.stopWatch, #stack.outgoingGarbage.history)

  local landings = self.landingsByTarget[stack.which]
  local landedCount = #landings
  while landedCount > 0 do
    local landedFrame = landings[landedCount].landedFrame
    if landedFrame and landedFrame < stack.stopWatch then
      break
    end
    landings[landedCount].landedFrame = nil
    landedCount = landedCount - 1
  end
  self.landedCounts[stack.which] = landedCount
end

-- Aims the attacks read since the last call and rolls back the stacks that ran with other garbage than they should have.
-- Repeated until no stack has frames left to run it ends: garbage falls for GARBAGE_DELAY_LAND_TIME frames, so what a
-- rolled back stack changes is always that much later than what changed it.
function GarbageRouter:aimAttacksAndRollBackStacks()
  local changedFrame = self:updateGameOverFrames()
  for i, stack in ipairs(self.match.stacks) do
    local attackTurns = self.attackTurnsByStack[i]
    if changedFrame then
      attackTurns:undoDecisionsFromFrame(changedFrame)
    end
    attackTurns:decideTargetsUntilFrame(stack.stopWatch - 1)
  end
  self:removeLandingsNotRepeated()

  for i, stack in ipairs(self.match.stacks) do
    local frame = self.firstChangedFrames[i]
    self.firstChangedFrames[i] = math.huge
    if frame < stack.stopWatch then
      assert(self.match:rollbackToStopWatch(stack, frame), "stack " .. i .. " can't roll back from frame " .. stack.stopWatch .. " to " .. frame)
    end
  end
end

-- Takes note of the stacks that went out, or turned out not to have, since the last call.
-- A stack that was rolled back still counts as out until it ran past the frame without going out.
---@return integer? changedFrame the first frame that changed who is still in, nil if nothing changed
function GarbageRouter:updateGameOverFrames()
  local changedFrame
  for i, stack in ipairs(self.match.stacks) do
    local gameOverFrame = self.gameOverFrames[i]
    if stack:game_ended() then
      gameOverFrame = stack.stopWatch
    elseif stack.stopWatch >= gameOverFrame then
      gameOverFrame = math.huge
    end
    if gameOverFrame ~= self.gameOverFrames[i] then
      changedFrame = math.min(changedFrame or math.huge, gameOverFrame, self.gameOverFrames[i])
      self.gameOverFrames[i] = gameOverFrame
    end
  end

  if changedFrame then
    self.sortedGameOverFrames = {}
    for _, gameOverFrame in ipairs(self.gameOverFrames) do
      if gameOverFrame < math.huge then
        self.sortedGameOverFrames[#self.sortedGameOverFrames + 1] = gameOverFrame
      end
    end
    table.sort(self.sortedGameOverFrames)
  end
  return changedFrame
end

-- Returns whether landing lands before otherLanding on the same stack.
---@param landing GarbageLanding
---@param otherLanding GarbageLanding
---@return boolean
local function isLandingBefore(landing, otherLanding)
  if landing.frame ~= otherLanding.frame then
    return landing.frame < otherLanding.frame
  elseif landing.senderIndex ~= otherLanding.senderIndex then
    return landing.senderIndex < otherLanding.senderIndex
  end
  return landing.orderInFrame < otherLanding.orderInFrame
end

-- Returns whether it makes no difference to a stack which of the two lands on it.
---@param garbage Garbage
---@param otherGarbage Garbage
---@return boolean
local function isSameGarbage(garbage, otherGarbage)
  return garbage.width == otherGarbage.width and garbage.height == otherGarbage.height
    and garbage.isChain == otherGarbage.isChain and garbage.isMetal == otherGarbage.isMetal
    and garbage.frameEarned == otherGarbage.frameEarned
end

-- Returns whether landing is takenBackLanding sent once more.
---@param landing GarbageLanding
---@param takenBackLanding GarbageLanding any landing, false if it isn't taken back
---@return boolean
local function isRepeatOfLanding(landing, takenBackLanding)
  if not takenBackLanding.isTakenBack or isLandingBefore(landing, takenBackLanding) then
    return false
  end
  return isSameGarbage(takenBackLanding.garbage, landing.garbage)
end

-- Makes the garbage of an attack that left the telegraph land on the target, which is rolled back if it already ran past
-- that frame without it.
---@param senderIndex integer the index of the stack that sent it
---@param targetIndex integer the index of the stack it lands on
---@param event AttackEvent of the attack leaving the telegraph
---@return GarbageLanding # the one that was taken back if this is the same garbage once more
function GarbageRouter:landOnTarget(senderIndex, targetIndex, event)
  event.garbage.senderIndex = senderIndex
  local landing = {
    frame = event.frame + GARBAGE_DELAY_LAND_TIME,
    senderIndex = senderIndex,
    targetIndex = targetIndex,
    orderInFrame = event.orderInFrame,
    garbage = event.garbage
  }

  local landings = self.landingsByTarget[targetIndex]
  local position = #landings + 1
  while position > 1 and not isLandingBefore(landings[position - 1], landing) do
    position = position - 1
    local otherLanding = landings[position]
    if isRepeatOfLanding(landing, otherLanding) then
      otherLanding.isTakenBack = nil
      otherLanding.garbage = landing.garbage
      if otherLanding.landedFrame then
        self.match.stacks[senderIndex].outgoingGarbage:removeTransit(landing.frame)
      end
      return otherLanding
    end
  end
  table.insert(landings, position, landing)
  self:recordChangedFrame(targetIndex, landing.frame)
  return landing
end

-- Takes note that other garbage lands on the stack on frame than before.
---@param stackIndex integer
---@param frame integer
function GarbageRouter:recordChangedFrame(stackIndex, frame)
  self.firstChangedFrames[stackIndex] = math.min(self.firstChangedFrames[stackIndex], frame)
end

-- Marks a landing as one its source has to repeat. It stays until the source ran past the frame it sent it on.
---@param landing GarbageLanding
function GarbageRouter:takeBackLanding(landing)
  landing.isTakenBack = true
  self.takenBackLandings[#self.takenBackLandings + 1] = landing
end

-- Removes the landings that were taken back and whose source ran past the frame without sending them again.
function GarbageRouter:removeLandingsNotRepeated()
  if #self.takenBackLandings == 0 then
    return
  end
  local stillOpenLandings = {}
  for _, landing in ipairs(self.takenBackLandings) do
    if landing.isTakenBack then
      local source = self.match.stacks[landing.senderIndex]
      local sentFrame = landing.frame - GARBAGE_DELAY_LAND_TIME
      if source.stopWatch > sentFrame or source:game_ended() then
        landing.isTakenBack = nil
        self:removeLanding(landing)
      else
        stillOpenLandings[#stillOpenLandings + 1] = landing
      end
    end
  end
  self.takenBackLandings = stillOpenLandings
end

-- Removes garbage that was never sent after all. Errors if it isn't there.
---@param landing GarbageLanding
function GarbageRouter:removeLanding(landing)
  local landings = self.landingsByTarget[landing.targetIndex]
  for i = #landings, 1, -1 do
    if landings[i] == landing then
      table.remove(landings, i)
      self:recordChangedFrame(landing.targetIndex, landing.frame)
      return
    end
  end
  error("the landing isn't there")
end

return GarbageRouter
