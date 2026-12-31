local TcpClient = require("client.src.network.TcpClient")
local ClientMessages = require("common.network.ClientProtocol")
local NetworkProtocol = require("common.network.NetworkProtocol")
local socket = require("socket")

-- a listener on a free port on localhost stands in for the server, so the tests need no network
local function createLocalServer()
  local server = socket.tcp()
  assert(server:bind("127.0.0.1", 0))
  assert(server:listen(1))
  server:settimeout(5)
  local ip, port = server:getsockname()
  return server, ip, port
end

local function connectClient()
  local server, ip, port = createLocalServer()
  local tcpClient = TcpClient()
  local success = tcpClient:connectToServer(ip, port)
  assert(success)
  assert(tcpClient:isConnected())
  local serverSideSocket, err = server:accept()
  assert(serverSideSocket, err)
  serverSideSocket:settimeout(5)
  return tcpClient, server, serverSideSocket
end

local function testConnectDisconnect()

local function testConnectingWithoutHoldingUpTheGame()
  local server, ip, port = createLocalServer()
  local tcpClient = TcpClient()
  tcpClient:startConnecting(ip, port)
  local serverSideSocket = assert(server:accept())
  local deadline = love.timer.getTime() + 5
  local isConnected = tcpClient:finishConnecting()
  while not isConnected and love.timer.getTime() < deadline do
    love.timer.sleep(0.001)
    isConnected = tcpClient:finishConnecting()
  end
  assert(isConnected and tcpClient:getServerAddress() == ip)
  assert(tcpClient:processIncomingMessages(), "the connection should be open for messages")
  serverSideSocket:close()
  server:close()

  tcpClient:startConnecting(ip, port)
  love.timer.sleep(0.05)
  assert(not tcpClient:finishConnecting(), "nothing takes connections on the port anymore")
  tcpClient:resetNetwork()
end

testConnectingWithoutHoldingUpTheGame()
  local tcpClient, server, serverSideSocket = connectClient()
  tcpClient:resetNetwork()
  assert(not tcpClient:isConnected())
  serverSideSocket:close()
  server:close()
end

testConnectDisconnect()

local function testClientsCreatedInTheSameSecondRollDifferently()
  TcpClient()
  local first = math.random(1, 1000000000)
  TcpClient()
  local second = math.random(1, 1000000000)
  assert(first ~= second, "both rolled " .. first)
end

testClientsCreatedInTheSameSecondRollDifferently()

local function testSendData()
  local tcpClient, server, serverSideSocket = connectClient()
  local message = NetworkProtocol.clientMessageTypes.versionCheck.prefix .. NetworkProtocol.NETWORK_VERSION
  assert(tcpClient:send(message))

  local received, err = serverSideSocket:receive(#message)
  assert(received, err)
  assert(received == message, "expected " .. message .. " but the server received " .. received)
  local messageType, messageText = NetworkProtocol.getMessageFromString(received, false)
  assert(messageType == NetworkProtocol.clientMessageTypes.versionCheck.prefix)
  assert(messageText == NetworkProtocol.NETWORK_VERSION)

  tcpClient:sendRequest(ClientMessages.logout())
  assert(tcpClient:isConnected())
  tcpClient:resetNetwork()
  assert(not tcpClient:isConnected())
  serverSideSocket:close()
  server:close()
end

testSendData()

-- closing gracefully with data from the server still unread delivers the last message and then a clean close, not a reset
local function testClosingGracefullyDeliversTheLastMessageThenCloses()
  local tcpClient, server, serverSideSocket = connectClient()
  assert(serverSideSocket:send("unread by the client"))
  local message = NetworkProtocol.clientMessageTypes.versionCheck.prefix .. NetworkProtocol.NETWORK_VERSION
  tcpClient:send(message)

  -- the stand-in server doesn't close the connection itself, so the client waits out the time
  tcpClient:closeGracefully(0.1)

  assert(not tcpClient:isConnected())
  local received, err, partial = serverSideSocket:receive("*a")
  assert(received == message, "expected " .. message .. " and a clean close but got " .. tostring(received or partial) .. ", " .. tostring(err))
  serverSideSocket:close()
  server:close()
end

testClosingGracefullyDeliversTheLastMessageThenCloses()

-- closing gracefully from a server that never closes the connection waits out the whole time for it, rather than closing at
-- once and resetting the connection on what the server sends meanwhile
local function testClosingGracefullyWaitsOutItsTimeForTheServerToClose()
  local tcpClient, server, serverSideSocket = connectClient()
  local timeoutSeconds = 0.1
  local start = love.timer.getTime()
  tcpClient:closeGracefully(timeoutSeconds)
  local waitedSeconds = love.timer.getTime() - start
  assert(waitedSeconds >= timeoutSeconds * 0.9, "closing gracefully waits out its " .. timeoutSeconds .. " seconds, waited " .. waitedSeconds)
  serverSideSocket:close()
  server:close()
end

testClosingGracefullyWaitsOutItsTimeForTheServerToClose()

-- A server message that isn't JSON stops the game with an English error holding the message, for the crash report
local function testAnUndecodableMessageStopsTheGameNamingIt()
  local tcpClient = TcpClient()
  local ok, failure = pcall(tcpClient.queueMessage, tcpClient, NetworkProtocol.serverMessageTypes.jsonMessage.prefix, "{ not json")
  assert(not ok, "an undecodable message stops the game")
  assert(tostring(failure):find("Network error, the server's message could not be decoded: { not json", 1, true), tostring(failure))
end

testAnUndecodableMessageStopsTheGameNamingIt()
