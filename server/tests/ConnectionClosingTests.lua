local Connection = require("server.Connection")
local NetworkProtocol = require("common.network.NetworkProtocol")

-- A socket that hands over whatever the test put in `unread` and accepts every send
local function fakeSocket()
  local socket = {unread = ""}
  function socket:receive()
    local data = self.unread
    self.unread = ""
    return nil, "timeout", data
  end
  function socket:send(message)
    return #message
  end
  function socket:getpeername()
    return "127.0.0.1"
  end
  return socket
end

local function newConnection()
  local socket = fakeSocket()
  local connection = Connection(socket, 1, function()
    return 100
  end)
  return connection, socket
end

-- a client that never ends its message would otherwise have the server hold whatever it sends
local function anUnfinishedMessageOverTheLimitClosesTheConnection()
  local connection, socket = newConnection()
  socket.unread = "J" .. string.rep("x", Connection.MAXIMUM_UNPROCESSED_BYTES)
  assert(connection:update(100, true, false) == false, "The connection should be closed")
end

local function aMessageAsLargeAsTheLimitArrives()
  local connection, socket = newConnection()
  local marked = NetworkProtocol.markedMessageForTypeAndBody("J", "")
  local body = string.rep("x", Connection.MAXIMUM_UNPROCESSED_BYTES - #marked)
  local message = NetworkProtocol.markedMessageForTypeAndBody("J", body)
  local half = math.floor(#message / 2)
  socket.unread = message:sub(1, half)
  assert(connection:update(100, true, false) ~= false, "Half the message should be waited for")
  socket.unread = message:sub(half + 1)
  assert(connection:update(100, true, false) ~= false, "The whole message should keep the connection open")
  assert(connection.incomingMessageQueue:len() == 1 and connection.incomingMessageQueue:pop() == body, "The message should arrive whole")
end

-- a whole message over the limit can arrive in one read, and is not decoded either
local function aWholeMessageOverTheLimitClosesTheConnection()
  local connection, socket = newConnection()
  socket.unread = NetworkProtocol.markedMessageForTypeAndBody("J", string.rep("x", Connection.MAXIMUM_UNPROCESSED_BYTES + 1))
  assert(connection:update(100, true, false) == false, "The connection should be closed")
  assert(connection.incomingMessageQueue:len() == 0, "The message should not be handed on")
end

local function aConnectionThatClosesOnceSentClosesAfterItsLastMessage()
  local connection, socket = newConnection()
  local sent = {}
  function socket:send(message)
    sent[#sent + 1] = message
    return #message
  end
  connection:send("answer")
  connection.closesOnceSent = true

  assert(connection:update(100, false, true) == false, "The connection should be closed")
  assert(sent[1] == "answer", "The message should be sent before it closes")
end

anUnfinishedMessageOverTheLimitClosesTheConnection()
aMessageAsLargeAsTheLimitArrives()
aWholeMessageOverTheLimitClosesTheConnection()
aConnectionThatClosesOnceSentClosesAfterItsLastMessage()
