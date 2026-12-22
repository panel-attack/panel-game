local class = require("common.lib.class")
local logger = require("common.lib.logger")
local NetworkProtocol = require("common.network.NetworkProtocol")
local time = os.time
local Queue = require("common.lib.Queue")
local PingStats = require("common.network.PingStats")

local TIME_OUT = 10

---@alias InputProcessor { processInput: function }

-- Represents a connection to a specific player. Responsible for sending and receiving messages
---@class Connection
---@field index integer the unique identifier of the connection
---@field socket TcpSocket the luasocket object
---@field leftovers string remaining data from the socket that hasn't been processed yet
---@field loggedIn boolean if there exists a player owning this connection somewhere
---@field lastCommunicationTime integer timestamp when the last message was received; for dropping the connection if heartbeats aren't returned
---@field clock fun(): number precise time in seconds, for timing pings
---@field nextPingTime number? clock time the next ping is due, nil until the first ping
---@field pendingPingTimes Queue clock times of the pings still waiting for a reply, oldest first
---@field pingStats PingStats the round trips timed on this connection, which its player reports
---@field incomingMessageQueue Queue
---@field outgoingMessageQueue Queue
---@field incomingInputQueue Queue
---@field sendRetryCount integer
---@field sendRetryLimit integer
---@field inputProcessor InputProcessor?
---@field closesOnceSent boolean? true once the connection carries nothing more, so it closes when its last message is sent
---@overload fun(socket: any, index: integer, clock: fun(): number) : Connection
local Connection = class(
---@param self Connection
---@param socket TcpSocket
---@param index integer
---@param clock fun(): number precise time in seconds, for timing pings
  function(self, socket, index, clock)
    self.index = index
    self.socket = socket
    self.leftovers = ""
    self.loggedIn = false
    self.lastCommunicationTime = time()
    self.clock = clock
    self.nextPingTime = nil
    self.pendingPingTimes = Queue()
    self.pingStats = PingStats()
    self.incomingMessageQueue = Queue()
    self.outgoingMessageQueue = Queue()
    self.incomingInputQueue = Queue()
    self.sendRetryCount = 0
    self.sendRetryLimit = 5
  end
)

-- Seconds between pings, sent whether or not the client is talking so every connection keeps measuring its round trip
Connection.PING_INTERVAL = 2
-- The most a client's message, whole or unfinished, may take before the connection is closed, so a client that never
-- ends one can't have the server hold all it sends. The largest message is a bug report, FileIO.BUG_REPORT_MAXIMUM_BYTES.
Connection.MAXIMUM_UNPROCESSED_BYTES = 2 * 1024 * 1024

-- dedicated method for sending JSON messages
function Connection:sendJson(messageInfo)
  if messageInfo.messageType ~= NetworkProtocol.serverMessageTypes.jsonMessage then
    logger.error("Trying to send a message of type " .. messageInfo.messageType.prefix .. " via sendJson")
  end

  local json = json.encode(messageInfo.messageText)
  logger.debug("Connection " .. self.index .. " Sending JSON: " .. json)
  local message = NetworkProtocol.markedMessageForTypeAndBody(messageInfo.messageType.prefix, json)

  self.outgoingMessageQueue:push(message)
end

-- dedicated method for sending inputs and magic prefixes
-- this function avoids overhead by not logging outside of failure and accepting the message directly
function Connection:send(message)

  self.outgoingMessageQueue:push(message)
end

function Connection:close()
  self.incomingMessageQueue:clear()
  self.outgoingMessageQueue:clear()
  self.incomingInputQueue:clear()
  self.pendingPingTimes:clear()
  self.socket:close()
  self.socket = nil
end

-- Handle NetworkProtocol.clientMessageTypes.versionCheck
local function H(connection, version)
  if version ~= NetworkProtocol.NETWORK_VERSION then
    connection:send(NetworkProtocol.serverMessageTypes.versionWrong.prefix)
  else
    connection:send(NetworkProtocol.serverMessageTypes.versionCorrect.prefix)
  end
end

---@return boolean # false if the client's unfinished message is over the limit, so the connection is to be closed
local function data_received(connection, data)
  connection.lastCommunicationTime = time()
  connection.leftovers = connection.leftovers .. data

  while true do
    local type, message, remaining = NetworkProtocol.getMessageFromString(connection.leftovers, false)
    if type then
      -- when type is not nil, the others are most certainly not nil too
      ---@cast remaining string
      ---@cast message string
      if message:len() > Connection.MAXIMUM_UNPROCESSED_BYTES then
        logger.info("Closing connection " .. connection.index .. ". Its message is over " .. Connection.MAXIMUM_UNPROCESSED_BYTES .. " bytes")
        return false
      end
      connection:processMessage(type, message)
      connection.leftovers = remaining
    else
      break
    end
  end

  if connection.leftovers:len() > Connection.MAXIMUM_UNPROCESSED_BYTES then
    logger.info("Closing connection " .. connection.index .. ". Its unfinished message is over " .. Connection.MAXIMUM_UNPROCESSED_BYTES .. " bytes")
    return false
  end
  return true
end

---@return boolean
local function read(connection)
  local data, error, partialData = connection.socket:receive("*a")
  -- "timeout" is a common "error" that just means there is currently nothing to read but the connection is still active
  if error then
    data = partialData
  end
  if data and data:len() > 0 and not data_received(connection, data) then
    return false
  end
  if error == "closed" then
    return false
  end
  return true
end

---@param connection Connection
---@return boolean # if the connection is still considered open
local function sendQueuedMessages(connection)
  while connection.outgoingMessageQueue:len() > 0 do
    local message = connection.outgoingMessageQueue:peek()
    local fullMessageSent, error, partialBytesSent = connection.socket:send(message)
    if fullMessageSent then
      connection.outgoingMessageQueue:pop()
      if connection.sendRetryCount > 0 then
        logger.debug(connection.index .. " Retry succeeded after " .. connection.sendRetryCount)
        connection.sendRetryCount = 0
      end
    elseif error == "closed" then
      return false
    elseif error == "timeout" and partialBytesSent and partialBytesSent > 0 then
      local remaining = message:sub(partialBytesSent + 1)
      connection.outgoingMessageQueue[connection.outgoingMessageQueue.first] = remaining
      logger.trace("Partial send: " .. partialBytesSent .. "/" .. #message .. " bytes sent. " .. #remaining .. " bytes remain in queue.")
      break
    else
      connection.sendRetryCount = connection.sendRetryCount + 1
      logger.trace("Send timeout with no progress (retry " .. connection.sendRetryCount .. "/" .. connection.sendRetryLimit .. ")")
      break
    end
  end

  if connection.sendRetryCount >= connection.sendRetryLimit then
    logger.info("Closing connection " .. connection.index .. ". Connection.send failed after " .. connection.sendRetryLimit .. " retries were attempted")
    return false
  end

  return true
end

---@param t integer
function Connection:update(t, canRead, canSend)
  if canRead then
    if not read(self) then
      logger.info("Closing connection " .. self.index .. ". Connection.read failed with closed error.")
      return false
    end
  end

  if canSend then
    if not sendQueuedMessages(self) then
      logger.info("Send for connection " .. self.index .. " failed because the socket has been closed or the retry limit has been surpassed")
      return false
    end
  end

  if self.closesOnceSent and self.outgoingMessageQueue:len() == 0 then
    logger.info("Closing connection " .. self.index .. ". It sent its last message")
    return false
  end

  if not canRead and not canSend then
    -- it is possible for the socket to "close" based on internal status as luasocket implements its own connection keeping
    -- luasocket does not give a good way to check this easily as closed sockets are ignored in socket.select so we need to check
    if (not self.socket) or (self.socket:getpeername() == nil) then
      return false
    end
  end

  if t - self.lastCommunicationTime > TIME_OUT then
    logger.info("Closing connection for " .. self.index .. ". Connection timed out (>10 sec)")
    return false
  end

  self:pingIfDue()

  return true
end

-- Sends a ping when the interval has passed and remembers when, so the reply can be timed
function Connection:pingIfDue()
  local now = self.clock()
  if self.nextPingTime == nil or now >= self.nextPingTime then
    self:send(NetworkProtocol.serverMessageTypes.ping.prefix)
    self.pendingPingTimes:push(now)
    self.nextPingTime = now + Connection.PING_INTERVAL
  end
end

-- Times a ping reply against the oldest unanswered ping; TCP keeps order and clients only send it in reply
function Connection:recordPingReply()
  if self.pendingPingTimes:len() > 0 then
    local sentTime = self.pendingPingTimes:pop()
    self.pingStats:addSample((self.clock() - sentTime) * 1000)
  end
end

function Connection:processMessage(messageType, data)
  if messageType == "J" then
    self.incomingMessageQueue:push(data)
  elseif messageType == "I" then
    self.incomingInputQueue:push(data)
  elseif messageType == "H" then
    H(self, data)
  elseif messageType == "E" then
    self:recordPingReply()
  end
end

-- Disables Nagle's Algorithm for TCP. Decreases data packet delivery delay, but increases amount of bandwidth and data used.
-- We want this on for players in a room and off for everyone else
function Connection:enableNoDelay(enable)
  if self.socket then
    self.socket:setoption("tcp-nodelay", enable)
  end
end

return Connection