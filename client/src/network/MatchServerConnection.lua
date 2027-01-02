local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local InputBundle = require("common.network.InputBundle")

-- Sends the server the inputs and the result of a match played on this client
---@class MatchMessageSender
---@field sendInput fun(self: MatchMessageSender, input: string, playerNumber: integer) an account has one player, so NetClient ignores the number
---@field sendMatchResult fun(self: MatchMessageSender, matchNumber: integer, places: integer[], performances: StackPerformance[], gameOverClock: integer?)

-- Connects an online match on this client to the server, which passes on every player's inputs in bundles.
-- The inputs of players on this client are played at once and are final when they come back in a bundle.
-- The match never waits for anyone else's inputs. It plays on, and corrects itself when they arrive.
---@class MatchServerConnection
---@field matchNumber integer
---@field package match Match
---@field package messageSender MatchMessageSender
---@field package hasBegun boolean if the server started the clock of the match
---@field package isLocalStackStillIn table<BaseStack, boolean> only has the stacks of players on this client, false once they are out for good
---@overload fun(match: Match, matchNumber: integer, localStacks: Stack[], messageSender: MatchMessageSender): MatchServerConnection
local MatchServerConnection = class(
---@param self MatchServerConnection
---@param match Match
---@param matchNumber integer
---@param localStacks Stack[] those of the players on this client, empty for one that only watches
---@param messageSender MatchMessageSender
function(self, match, matchNumber, localStacks, messageSender)
  self.match = match
  self.matchNumber = matchNumber
  self.messageSender = messageSender
  self.hasBegun = false
  self.isLocalStackStillIn = {}
  for _, stack in ipairs(localStacks) do
    stack.acknowledgedInputCount = #stack.confirmedInput
    self.isLocalStackStillIn[stack] = true
  end
end)

-- Lets the match run, once the server said everyone has loaded
function MatchServerConnection:begin()
  self.hasBegun = true
end

-- Returns if the server hasn't begun the match yet
---@return boolean
function MatchServerConnection:isWaitingToBegin()
  return not self.hasBegun
end

-- Returns if the next input of the stack's player is part of the match, which it is until they are out for good
---@param stack BaseStack of a player on this client
---@return boolean
function MatchServerConnection:isTakingInput(stack)
  return self.hasBegun and self.isLocalStackStillIn[stack]
end

-- Returns if the client only watches from here on
---@return boolean
function MatchServerConnection:isWatching()
  return not tableUtils.trueForAny(self.isLocalStackStillIn, function(isIn) return isIn end)
end

-- Sends the server the input a stack on this client got for its next frame
---@param stack BaseStack
---@param input string
function MatchServerConnection:sendInput(stack, input)
  self.messageSender:sendInput(input, tableUtils.indexOf(self.match.stacks, stack))
end

-- Takes everyone's inputs as the server passed them on. A player on this client whom the server gave up for is out.
---@param body string of an inputBundle message
function MatchServerConnection:receiveInputBundle(body)
  for i, inputs in ipairs(InputBundle.decodeInputs(body)) do
    local stack = self.match.stacks[i]
    ---@cast stack -SimulatedStack
    if self.isLocalStackStillIn[stack] == nil then
      stack:receiveConfirmedInput(inputs)
    elseif self.match:acknowledgeInputs(stack, inputs) then
      self.isLocalStackStillIn[stack] = false
    end
  end
end

-- Gives up for the players on this client whose stacks the last run of the match put out for good
function MatchServerConnection:update()
  local finalFrame = self.match:findSlowestClock()
  for _, stack in ipairs(self.match.stacks) do
    ---@cast stack -SimulatedStack
    if self.isLocalStackStillIn[stack] and stack:hasEndedForGood() and finalFrame >= stack.clock then
      self.isLocalStackStillIn[stack] = false
      stack:receiveConfirmedInput(KeyDataEncoding.giveUp)
      self:sendInput(stack, KeyDataEncoding.giveUp)
    end
  end
end

-- Reports how the match ended on this client, if anyone on it played
function MatchServerConnection:reportResult()
  if next(self.isLocalStackStillIn) and not self.match.aborted then
    local places, performances = {}, {}
    for i = 1, #self.match.stacks do
      places[i] = self.match:getPlaceOfStack(i)
      performances[i] = self.match:getPerformance(i)
    end
    self.messageSender:sendMatchResult(self.matchNumber, places, performances, self.match.gameOverClock)
  end
end

return MatchServerConnection
