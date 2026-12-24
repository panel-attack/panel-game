local logger = require("common.lib.logger")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local Queue = require("common.lib.Queue")
require("table.clear")
require("table.new")
local Signal = require("common.lib.signal")

---@class Garbage
---@field width integer width of the garbage in columns, the minimum value is 1, the maximum value is the width of the receiving Stack
---@field height integer height of the garbage in rows, the minimum value is 1
---@field isMetal boolean if the garbage is shock/metal garbage - mutually exclusive with isChain = true
---@field isChain boolean if the piece of garbage is considered a chain <br>
--- for attack pattern garbage this flag may be true even if the garbage has none of the fields only chains have, finalized to linkTimes
---@field frameEarned integer the stopWatch of the origin of this piece of garbage when it is first created, which lags behind the clock by countdowns and other pauses of the physics
---@field rowEarned integer? the row the piece of garbage was earned at, nil for a chain, which has the row of each link in links
---@field colEarned integer? the column the piece of garbage was earned at, nil for a chain, which has the column of each link in links
---@field finalized boolean? if the chain has stopped growing
---@field finalizedClock integer? the time the chain ended at; relevant only for generating attack patterns
---@field links table<integer, {rowEarned: integer, colEarned: integer}>? all individual chain links by clock with the position they were earned at
---@field linkTimes integer[]? array of the clock times the chain links were achieved at (iterate and access links with the value)

---@class ChainGarbage : Garbage a chain the queue grows link by link
---@field links table<integer, {rowEarned: integer, colEarned: integer}>
---@field linkTimes integer[]

-- +1 to compensate for a compensation someone made
-- the original thought was probably that the attack animation should only start on the frame AFTER the garbage gets queued
-- so all garbage got queued for a clock time 1 frame later than  the actual frame it was earned
-- now we don't do this anymore and the draw code has to be wary of that on his own so that the engine numbers are consistent at least
local STAGING_DURATION = GARBAGE_TRANSIT_TIME + GARBAGE_TELEGRAPH_TIME + 1

---@param a Garbage
---@param b Garbage
local function orderChainGarbage(a, b)
  if a.finalized == b.finalized then
    return a.frameEarned > b.frameEarned
  else
    return not a.finalized
  end
end

-- specifies order in the garbage queue if two elements are both combos
-- higher priority garbage is at the end so we can pop it without having to shift indexes
---@param a Garbage
---@param b Garbage
local function orderComboGarbage(a, b)
  if a.width ~= b.width then
    return a.width > b.width
  else
    -- same width ordered by time
    -- deviation here, new garbage goes before old garbage so it refreshes their releaseTime
    return a.frameEarned < b.frameEarned
  end
end

--  width
--  height
--  isMetal
--  isChain
--  frameEarned
--  finalized (optional)
-- orders garbage so that priority increases with index
-- higher priority garbage is at the end so we can pop it without having to shift indexes
---@param garbageQueue GarbageQueue
---@param treatMetalAsCombo boolean?
local function orderGarbage(garbageQueue, treatMetalAsCombo)
  table.sort(garbageQueue, function(a, b)
    if a.isChain == b.isChain then
      if a.isChain then
        return orderChainGarbage(a, b)
      else
        if a.isMetal == b.isMetal then
          return orderComboGarbage(a, b)
        else
          -- it's a combo and a shock!
          -- some special case to enable armageddon shenanigans here
          if treatMetalAsCombo then
            return orderComboGarbage(a, b)
          else
            -- otherwise, combo always queues before shock
            return a.isMetal
          end
        end
      end
    else
      -- one is a chain, the other not
      -- chain should get sorted in after the combo
      return not a.isChain
    end
  end)

  return garbageQueue
end

-- Holds garbage in a queue and follows a specific order for which types should be popped out first.
---@class GarbageQueue : Signal, CanRollbackComponent
---@field stagedGarbage Garbage[] all garbage that is in the staging stage, garbage is reordered from lowest to highest priority with every new piece of garbage
---@field garbageInTransit table<integer, Garbage[]> holds all garbage that left staging phase in a non-continuously integer indexed hash <br>
--- the clock time for delivery is used as the index, meaning it has a lot of gaps
---@field history Garbage[] references all garbage that was ever pushed to this queue in the order that it was pushed <br>
--- mainly exists for easier evaluation / testcases
---@field transitTimers Queue holds the clock times for which garbageInTransit has garbage in a continuously integer indexed ordered array
--- for easier access and order sensitive iteration <br>
--- all calls to Queue functions should be done via access to the class function: Queue.func(self.transitTimers, args) <br>
--- that is in order to avoid having to rollback copy the metatable along with the actual content
---@field currentChain ChainGarbage? the chain garbage that is currently being grown
---@field illegalStuffIsAllowed boolean? illegal stuff means that chains may be queued as combos instead
---@field treatMetalAsCombo boolean?
---@overload fun(allowIllegalStuff: boolean?, treatMetalAsCombo: boolean?): GarbageQueue
GarbageQueue = class(
---@param self GarbageQueue
---@param allowIllegalStuff boolean?
---@param treatMetalAsCombo boolean?
function(self, allowIllegalStuff, treatMetalAsCombo)
  self.stagedGarbage = {}
  self.garbageInTransit = {}
  self.history = {}
  self.transitTimers = Queue()
  self.currentChain = nil
  self.illegalStuffIsAllowed = allowIllegalStuff
  self.treatMetalAsCombo = treatMetalAsCombo

  Signal.turnIntoEmitter(self)
  self:createSignal("garbagePushed")
  self:createSignal("newChainLink")
  self:createSignal("chainEnded")
end)

-- writes the staged garbage, current chain, history and garbage in transit into copy
---@param copy table
function GarbageQueue:saveIntoRollbackCopy(copy)
  if copy.stagedGarbage == nil then
    copy.stagedGarbage = table.new(#self.stagedGarbage, 0)
    copy.history = table.new(#self.history, 0)
    copy.garbageInTransit = {}
    copy.transitTimers = {}
  end

  -- Handles chain, stagedGarbage and history
  GarbageQueue.transferStateVariables(copy, self)

  table.clear(copy.garbageInTransit)

  for i = self.transitTimers.first, self.transitTimers.last do
    local transitFrame = self.transitTimers[i]
    -- garbage in transit is definitely immutable so use the reference
    copy.garbageInTransit[transitFrame] = self.garbageInTransit[transitFrame]
  end

  tableUtils.replaceContents(copy.transitTimers, self.transitTimers)

  -- these two should never change during the life time of a garbage queue
  -- copy.illegalStuffIsAllowed = self.illegalStuffIsAllowed
  -- copy.treatMetalAsCombo = self.treatMetalAsCombo
end

-- restores the garbage queue from copy
-- only a rewind restores the garbage in transit as well, a rollback only drops the transits that are going to be sent again
---@param copy table
---@param stopWatch integer
---@param isRewind boolean
function GarbageQueue:restoreFromRollbackCopy(copy, stopWatch, isRewind)
  -- Handles chain, stagedGarbage and history
  GarbageQueue.transferStateVariables(self, copy)

  if isRewind then
    tableUtils.replaceContents(self.garbageInTransit, copy.garbageInTransit)
    tableUtils.replaceContents(self.transitTimers, copy.transitTimers)
  else
    -- the transit tables interact with the outside world and are consumed elsewhere
    -- so we cannot roll them back completely as that may lead to duplicate consumption
    -- only eliminate transits that are going to be readded with further pushes and processing
    -- this assumes the consumer is behind whenever this queue rolls back, which only holds with a single opponent
    for i = self.transitTimers.last, self.transitTimers.first, -1 do
      local transitFrame = self.transitTimers[i]
      if transitFrame >= stopWatch + GARBAGE_DELAY_LAND_TIME then
        self.garbageInTransit[transitFrame] = nil
        self.transitTimers.last = self.transitTimers.last - 1
      end
    end
  end
end

-- transfers the staged garbage, current chain and history from source to destination (bidirectional)
---@param destination GarbageQueue|table
---@param source GarbageQueue|table
function GarbageQueue.transferStateVariables(destination, source)
  destination.currentChain = nil
  table.clear(destination.stagedGarbage)
  table.clear(destination.history)

  for i = 1, #source.stagedGarbage do
    if source.stagedGarbage[i] == source.currentChain then
      -- the current chain can actually still get modified so we need to deepcopy it
      destination.currentChain = deepcpy(source.currentChain)
      destination.stagedGarbage[i] = destination.currentChain
    else
      -- all other garbage is already immutable and can be copied by reference
      destination.stagedGarbage[i] = source.stagedGarbage[i]
    end
  end

  for i = 1, #source.history do
    if source.history[i] == source.currentChain then
      -- only need to make sure to use the deepcopied variant of the current chain (which won't change) as the source one could change
      destination.history[i] = destination.currentChain
    else
      -- everything else has already become immutable and can be kept by reference
      destination.history[i] = source.history[i]
    end
  end
end

-- corrects garbage pushed as combo to be flagged as a finalized chain if it is higher than 1 row
-- and the garbage queue is configured to do so
---@param garbageQueue GarbageQueue
---@param garbage Garbage
local function correctChainingFlag(garbageQueue, garbage)
  if garbage.height > 1 and garbageQueue.illegalStuffIsAllowed then
    -- even though it's combo garbage, pretend it's a chain
    -- this has the notable advantage that multiple chains can be queued on the same frame
    -- which makes training mode files a little easier to automate
    garbage.isChain = true
    garbage.finalized = true
  end
end

--   for regular chaining you're NOT supposed to use this function,
--   use GarbageQueue:addChainLink and GarbageQueue:finalizeCurrentChain instead
---@param garbage Garbage
function GarbageQueue:push(garbage)
  correctChainingFlag(self, garbage)
  self.stagedGarbage[#self.stagedGarbage+1] = garbage
  self.history[#self.history+1] = garbage

  orderGarbage(self.stagedGarbage, self.treatMetalAsCombo)
  self:emitSignal("garbagePushed", garbage)
end

-- accepts multiple pieces of garbage in an array <br>
--   for regular chaining you're NOT supposed to use this function,
--   use GarbageQueue:addChainLink and GarbageQueue:finalizeCurrentChain instead
---@param garbageArray Garbage[]?
function GarbageQueue:pushTable(garbageArray)
  if garbageArray then
    for _, garbage in ipairs(garbageArray) do
      self:push(garbage)
    end
  end
end

---@return Garbage
function GarbageQueue:peek()
  return self.stagedGarbage[#self.stagedGarbage]
end

---@return Garbage
function GarbageQueue:pop()
  local garbage = table.remove(self.stagedGarbage)
  return garbage
end

---@return integer
function GarbageQueue:getOldestFinishedTransitTime()
  return Queue.peek(self.transitTimers)
end

---@param clock integer
function GarbageQueue:popFinishedTransitsAt(clock)
  if Queue.peek(self.transitTimers) == clock then
    -- regular garbage queues can only pop garbage for the exact clock time desired
    Queue.pop(self.transitTimers)
    return self.garbageInTransit[clock]
  elseif self.illegalStuffIsAllowed and Queue.peek(self.transitTimers) < clock then
    -- but when illegal stuff is allowed (attack engines) they can also pop garbage that was supposed to be popped earlier
    clock = Queue.pop(self.transitTimers)
    return self.garbageInTransit[clock]
  end
end

-- traverses the garbage queue back to front (which is order of priority, high to low)
-- returning all sequential garbage that has not been changed within the staging duration
-- stops the traversal at the first piece of garbage that has not yet stayed the full staging duration
---@param clock integer
function GarbageQueue:processStagedGarbageForClock(clock)
  -- we don't want to create a table until it is confirmed that garbage is being popped
  -- otherwise we get a lot of unnecessary table garbage
  local poppedGarbage
  for i = #self.stagedGarbage, 1, -1 do
    local garbage = self.stagedGarbage[i]
    if garbage.isChain then
      if not garbage.finalized or garbage.frameEarned + STAGING_DURATION > clock then
        break
      else
        if not poppedGarbage then
          poppedGarbage = {}
        end
        poppedGarbage[#poppedGarbage+1] = table.remove(self.stagedGarbage)
      end
    else
      if garbage.frameEarned + STAGING_DURATION > clock then
        break
      else
        if not poppedGarbage then
          poppedGarbage = {}
        end
        poppedGarbage[#poppedGarbage+1] = table.remove(self.stagedGarbage)
      end
    end
  end

  if poppedGarbage then
    local deliveryTime = clock + GARBAGE_DELAY_LAND_TIME
    self.garbageInTransit[deliveryTime] = poppedGarbage
    Queue.push(self.transitTimers, deliveryTime)
  end
end

---@return string
function GarbageQueue:toString()
  local garbageQueueString = "Garbage Queue Content\n Staged Garbage" 
  local jsonEncodedGarbage = tableUtils.map(self.stagedGarbage, function(garbage) return json.encode(garbage) end)
  garbageQueueString = garbageQueueString .. table.concat(jsonEncodedGarbage, "\n")
  garbageQueueString = garbageQueueString .. "\n\n Garbage in Delivery\n"
  jsonEncodedGarbage = tableUtils.map(self.garbageInTransit, function(garbage) return table_to_string(garbage) end)
  garbageQueueString = garbageQueueString .. table.concat(jsonEncodedGarbage, "\n")

  return garbageQueueString
end

---@return integer
function GarbageQueue:len()
  return #self.stagedGarbage
end

-- This is used by the telegraph to increase the size of the chain garbage being built
-- or add a 6-wide if there is not chain garbage yet in the queue
---@param frameEarned integer
---@param row integer
---@param column integer
---@return ChainGarbage currentChain the chain the link was added to
function GarbageQueue:addChainLink(frameEarned, row, column)
  local currentChain = self.currentChain
  if currentChain == nil then
    currentChain = {
      width = 6,
      height = 1,
      isMetal = false,
      isChain = true,
      frameEarned = frameEarned,
      finalized = false,
      links = {
        [frameEarned] = {
          rowEarned = row,
          colEarned = column,
        }
      },
      linkTimes = {frameEarned}
    }
    self.currentChain = currentChain
    self:push(currentChain)
  else
    -- currentChain is always part of the queue already (see push in branch above)
    currentChain.height = currentChain.height + 1
    currentChain.frameEarned = frameEarned
    currentChain.links[frameEarned] = {
      rowEarned = row,
      colEarned = column,
    }
    currentChain.linkTimes[#currentChain.linkTimes+1] = frameEarned
  end
  self:emitSignal("newChainLink", currentChain)
  return currentChain
end

-- returns the index of the first garbage block matching the requested type and size, or where it would go if it was in the Garbage_Queue.
-- note: the first index for our implemented Queue object is 0, not 1
-- this will return 0 for the first index.
---@param garbage Garbage
---@return integer
function GarbageQueue:getGarbageIndex(garbage)
  local garbageCount = #self.stagedGarbage
  for i = 1, #self.stagedGarbage do
    if self.stagedGarbage[i] == garbage then
      -- the garbage table is ordered back to front for cheaper element removal
      -- but telegraph expects the next element to pop as the one with the lowest index
      return garbageCount - i
    end
  end

  -- if we ever arrive here, that means there is garbage in the queue that is not in the queue
  error("commence explosion")
end

---@param clock integer
function GarbageQueue:finalizeCurrentChain(clock)
  local currentChain = assert(self.currentChain, "there is no chain to finalize")
  currentChain.finalized = true
  currentChain.finalizedClock = clock
  self:emitSignal("chainEnded", currentChain)
  self.currentChain = nil
end

return GarbageQueue