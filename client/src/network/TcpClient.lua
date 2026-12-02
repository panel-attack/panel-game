local logger = require("common.lib.logger")
-- socket is bundled with love so the client requires love's socket
-- and the server requires the socket from common/lib
---@diagnostic disable-next-line: different-requires
local socket = require("socket")
local NetworkProtocol = require("common.network.NetworkProtocol")
local ClientMessages = require("common.network.ClientProtocol")
require("client.src.TimeQueue")
local class = require("common.lib.class")
local Request = require("client.src.network.Request")
local ServerMessages = require("client.src.network.ServerMessages")
local Queue = require("common.lib.Queue")

---@class TcpSocket

---@class TcpClient
---@field data string
---@field connectionUptime integer
---@field receivedMessageQueue ServerQueue
---@field sendNetworkQueue TimeQueue
---@field receiveNetworkQueue TimeQueue
---@field delayedProcessing boolean
---@field ip string
---@field port integer
---@field socket TcpSocket
---@field outgoingMessageQueue Queue
---@field sendRetryCount integer
---@field sendRetryLimit integer
---@field lastReceiveTime number love.timer time when data last arrived from the server
local TcpClient = class(function(tcpClient)
  -- holds data fragments
  tcpClient.data = ""
  --connectionUptime counts "E" messages, not seconds
  tcpClient.connectionUptime = 0
  tcpClient.receivedMessageQueue = ServerQueue()
  tcpClient.outgoingMessageQueue = Queue()
  tcpClient.sendRetryCount = 0
  tcpClient.sendRetryLimit = 5
  tcpClient.delayedProcessing = false
  math.randomseed(os.time())
  for i = 1, 4 do
    math.random()
  end
end)

-- Seconds without data from the server after which the connection counts as dead.
-- Must stay well above PING_INTERVAL and TIME_OUT in the server's Connection: it pings every client on that interval
-- and drops one that hasn't answered within that time out, so a live connection never goes quiet this long.
TcpClient.SERVER_SILENCE_LIMIT = 15

-- setup the network connection on the given IP and port
---@param ip string
---@param port integer
---@return boolean success
function TcpClient:connectToServer(ip, port)
  self.ip = ip
  self.port = port or 49569
  self.socket = socket.tcp()
  self.socket:settimeout(7)
  local result, err = self.socket:connect(self.ip, self.port)
  if not result then
    return err == "already connected"
  end
  self.socket:setoption("tcp-nodelay", true)
  self.socket:settimeout(0)
  self.lastReceiveTime = love.timer.getTime()
  return true
end

---@return boolean
function TcpClient:isConnected()
  return self.socket and self.socket:getpeername() ~= nil
end

-- Appends all data from the socket to TcpClient.data
-- returns false if something went wrong, nil if there was no socket to read
---@return boolean?
function TcpClient:readSocket()
  if not self.socket then
    return
  end
  -- receive(*a) means to receive data until the connection closes!
  -- combined with a timeout of 0 means we're streaming data because the receival always gets interrupted before the connection closes
  local data, error, partialData = self.socket:receive("*a")
  -- complete data is returned to data (but it should always be empty)
  -- error lists the reason why the data receival was interrupted (should normally be "timeout")
  -- all partial data lands as data fragments in the partialdata variable
  if error == "timeout" then
    -- "timeout" is an expected scenario, the connection is still active
    -- in case of an error, data is always nil so there is no danger of overwriting
    data = partialData
  end
  if data and data:len() > 0 then
    -- append data to our unprocessed data so far
    self.data = self.data .. data
    self.lastReceiveTime = love.timer.getTime()
  end
  if error == "closed" then
    logger.warn("the connection was closed while trying to stream data")
    -- technically we might want to discard our current data but it should already recover on its own
    return false
  end
  -- When done, return true, so we know things went okay
  return true
end

function TcpClient:resetNetwork()
  self.connectionUptime = 0
  self.ip = ""
  self.port = 0
  if self.socket then
    self.socket:close()
  end
  self.socket = nil
  self.outgoingMessageQueue:clear()
end

-- Sends the messages still queued, tells the server nothing more follows and waits for it to close the connection, at
-- most timeoutSeconds in all, before closing the socket. Closing a socket with data from the server still unread resets
-- the connection, which can drop what was sent last.
---@param timeoutSeconds number
function TcpClient:closeGracefully(timeoutSeconds)
  if self:isConnected() then
    local deadline = love.timer.getTime() + timeoutSeconds
    local function secondsLeft()
      return math.max(0, deadline - love.timer.getTime())
    end
    self.socket:settimeout(secondsLeft(), "t")
    while self.outgoingMessageQueue:len() > 0 and secondsLeft() > 0 and self:sendQueuedMessages() do
      self.socket:settimeout(secondsLeft(), "t")
    end
    self.socket:shutdown("send")
    self.socket:settimeout(secondsLeft(), "t")
    -- returns once the server closes the connection or the time is up
    self.socket:receive("*a")
  end
  self:resetNetwork()
end

---@return boolean # if the connection is still considered open
function TcpClient:sendQueuedMessages()
  while self.outgoingMessageQueue:len() > 0 do
    local message = self.outgoingMessageQueue:peek()
    local fullMessageSent, error, partialBytesSent = self.socket:send(message)
    if fullMessageSent then
      self.outgoingMessageQueue:pop()
      if self.sendRetryCount > 0 then
        logger.debug("TcpClient retry succeeded after " .. self.sendRetryCount)
        self.sendRetryCount = 0
      end
    elseif error == "closed" then
      return false
    elseif error == "timeout" and partialBytesSent and partialBytesSent > 0 then
      local remaining = message:sub(partialBytesSent + 1)
      self.outgoingMessageQueue[self.outgoingMessageQueue.first] = remaining
      logger.trace("TcpClient partial send: " .. partialBytesSent .. "/" .. #message .. " bytes sent. " .. #remaining .. " bytes remain in queue.")
      break
    else
      self.sendRetryCount = self.sendRetryCount + 1
      logger.trace("TcpClient send timeout with no progress (retry " .. self.sendRetryCount .. "/" .. self.sendRetryLimit .. ")")
      break
    end
  end

  if self.sendRetryCount >= self.sendRetryLimit then
    logger.info("TcpClient send failed after " .. self.sendRetryLimit .. " retries were attempted")
    return false
  end

  return true
end

function TcpClient:sendMessage(stringData)
  if self:isConnected() then
    self.outgoingMessageQueue:push(stringData)
    return self:sendQueuedMessages()
  else
    return false
  end
end

function TcpClient:updateNetwork(dt)
  if self.delayedProcessing then
    self.sendNetworkQueue:update(dt)
    local data = self.sendNetworkQueue:popIfReady()
    while data do
      self:sendMessage(data)
      data = self.sendNetworkQueue:popIfReady()
    end

    self.receiveNetworkQueue:update(dt)
    data = self.receiveNetworkQueue:popIfReady()
    while data do
      self:queueMessage(data[1], data[2])
      data = self.receiveNetworkQueue:popIfReady()
    end
  else
    -- In non-delayed mode, try to send any queued messages
    if self:isConnected() then
      self:sendQueuedMessages()
    end
  end
end

local sendMinLag = 0
local sendMaxLag = 0
local receiveMinLag = 3
local receiveMaxLag = receiveMinLag

-- send the given message through
function TcpClient:send(stringData)
  if not self.socket then
    return false
  end
  if self.delayedProcessing then
    local lagSeconds = (math.random() * (sendMaxLag - sendMinLag)) + sendMinLag
    self.sendNetworkQueue:push(stringData, lagSeconds)
    -- bold assumption that the later send will work
    return true
  else
    return self:sendMessage(stringData)
  end
end

--activate delayedProcessing, used for testing laggy sends and receives
function TcpClient:activateDelayedProcessing()
  self.sendNetworkQueue = TimeQueue()
  self.receiveNetworkQueue = TimeQueue()
  self.delayedProcessing = true
end

-- deactivate delayedProcessing
function TcpClient:deactivateDelayedProcessing()
  self.sendNetworkQueue:clear()
  self.receiveNetworkQueue:clear()
  self:updateNetwork(0)
  self.delayedProcessing = false
end

-- Adds the message to the network queue or processes it immediately in a couple cases
function TcpClient:queueMessage(type, data)
  if type == NetworkProtocol.serverMessageTypes.opponentInput.prefix or type == NetworkProtocol.serverMessageTypes.secondOpponentInput.prefix then
    local dataMessage = {}
    dataMessage[type] = data
    logger.trace("Queuing: " .. type .. " with data:" .. data)
    self.receivedMessageQueue:push(dataMessage)
  elseif type == NetworkProtocol.serverMessageTypes.versionCorrect.prefix then
    -- make responses to client H messages processable by treating them like a json response
    self.receivedMessageQueue:push({versionCompatible = true})
  elseif type == NetworkProtocol.serverMessageTypes.versionWrong.prefix then
    -- make responses to client H messages processable by treating them like a json response
    self.receivedMessageQueue:push({versionCompatible = false})
  elseif type == NetworkProtocol.serverMessageTypes.ping.prefix then
    self:send(NetworkProtocol.clientMessageTypes.acknowledgedPing.prefix)
    self.connectionUptime = self.connectionUptime + 1
  elseif type == NetworkProtocol.serverMessageTypes.jsonMessage.prefix then
    logger.trace("Queuing JSON: " .. dump(data))
    local current_message = json.decode(data)
    if not current_message then
      error(loc("nt_msg_err", (data or "nil")))
    end
    self.receivedMessageQueue:push(ServerMessages.sanitizeMessage(current_message))
  end
end

---@return boolean # if nothing has arrived from the server for longer than SERVER_SILENCE_LIMIT
function TcpClient:serverWentSilent()
  return love.timer.getTime() - self.lastReceiveTime > TcpClient.SERVER_SILENCE_LIMIT
end

-- Processes messages that came in from the server
-- Returns false if the connection is broken.
function TcpClient:processIncomingMessages()
  if not self:readSocket() then
    -- Something went wrong while receiving data.
    -- Bail out and return.
    return false
  end
  if self:serverWentSilent() then
    -- a connection that died without closing never errors on its own, see SERVER_SILENCE_LIMIT
    logger.warn("no data from the server for over " .. TcpClient.SERVER_SILENCE_LIMIT .. " seconds, treating the connection as dead")
    return false
  end
  while true do
    local type, message, remaining = NetworkProtocol.getMessageFromString(self.data, true)
    if type then
      -- if type isn't nil, these aren't either
      ---@cast message -nil
      ---@cast remaining -nil
      if self.delayedProcessing then
        -- in stoner mode, don't directly send the message but add it to a timed queue with a delay instead
        local lagSeconds = (math.random() * (receiveMaxLag - receiveMinLag)) + receiveMinLag
        self.receiveNetworkQueue:push({type, message}, lagSeconds)
      else
        self:queueMessage(type, message)
      end
      self.data = remaining
    else
      break
    end
  end
  -- Return true when finished successfully.
  return true
end

function TcpClient:sendRequest(requestData)
  local request = Request(self, requestData.messageType, requestData.messageText, requestData.responseTypes)
  return request:send()
end

return TcpClient