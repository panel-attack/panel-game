---@diagnostic disable-next-line: different-requires
local loveSocket = require("socket")
local NetClient = require("client.src.network.NetClient")
local TcpClient = require("client.src.network.TcpClient")
local LoginRoutine = require("client.src.network.LoginRoutine")
local Player = require("client.src.Player")
local NetworkProtocol = require("common.network.NetworkProtocol")
local ClientProtocol = require("common.network.ClientProtocol")
local ServerProtocol = require("common.network.ServerProtocol")
local ServerMessages = require("client.src.network.ServerMessages")
local json = require("common.lib.dkjson")
local OnlinePlayer = require("common.data.OnlinePlayer")
local ModeRating = require("common.data.ModeRating")
local GameModes = require("common.data.GameModes")

-- A connected socket that delivers whatever is put in incoming on the next read and records what is sent
local function fakeSocket()
  local socket = {incoming = "", sent = {}}
  function socket:receive()
    local data = self.incoming
    self.incoming = ""
    return nil, "timeout", data
  end
  function socket:send(message)
    self.sent[#self.sent + 1] = message
    return #message
  end
  function socket:getpeername()
    return "127.0.0.1", 49569
  end
  function socket:close() end
  return socket
end

-- A net client logged into the fake socket that last heard from the server longer ago than the deadline allows
---@return NetClient
---@return table socket
local function onlineClientLastHeardFromBeforeTheDeadline()
  local netClient = NetClient()
  local socket = fakeSocket()
  netClient.tcpClient.socket = socket
  netClient.tcpClient.lastReceiveTime = love.timer.getTime() - TcpClient.SERVER_SILENCE_LIMIT - 1
  netClient:setState(NetClient.STATES.ONLINE)
  return netClient, socket
end

-- Runs test with a stand-in local player, so a disconnect can't drop the real local player's subscriptions
---@param test fun()
local function withStandInLocalPlayer(test)
  local localPlayer = GAME.localPlayer
  GAME.localPlayer = Player("StandIn", -1, true)
  local ok, err = pcall(test)
  GAME.localPlayer = localPlayer
  assert(ok, err)
end

local function testASilentServerDisconnectsTheClient()
  withStandInLocalPlayer(function()
    local netClient = onlineClientLastHeardFromBeforeTheDeadline()
    local disconnects = {}
    netClient:connectSignal("clientDisconnected", disconnects, function(_, voluntary)
      disconnects[#disconnects + 1] = voluntary
    end)

    netClient:update()

    assert(#disconnects == 1, "a server silent past the deadline should disconnect the client once, but it disconnected " .. #disconnects .. " times")
    assert(disconnects[1] == false, "losing a silent server should count as an unintended disconnect")
    assert(netClient.state == NetClient.STATES.OFFLINE, "the client should be offline after the server went silent")
  end)
end

testASilentServerDisconnectsTheClient()

local function testServerPingsKeepTheClientConnected()
  withStandInLocalPlayer(function()
    local netClient, socket = onlineClientLastHeardFromBeforeTheDeadline()
    local disconnects = 0
    netClient:connectSignal("clientDisconnected", netClient, function()
      disconnects = disconnects + 1
    end)

    socket.incoming = NetworkProtocol.serverMessageTypes.ping.prefix
    netClient:update()

    assert(disconnects == 0, "a client receiving the server's pings should stay connected")
    assert(netClient.state == NetClient.STATES.ONLINE, "a client receiving the server's pings should stay online")
    assert(socket.sent[1] == NetworkProtocol.clientMessageTypes.acknowledgedPing.prefix, "the client should answer the ping")
  end)
end

testServerPingsKeepTheClientConnected()

-- A net client logged into the fake socket in the given state that heard from the server just now
---@param state NetClientStates
---@return NetClient
---@return table socket
local function connectedClientIn(state)
  local netClient = NetClient()
  local socket = fakeSocket()
  netClient.tcpClient.socket = socket
  netClient.tcpClient.lastReceiveTime = love.timer.getTime()
  netClient:setState(state)
  return netClient, socket
end

-- Runs test with netClient standing in for the game's, because message listeners read the game's net client
---@param netClient NetClient
---@param test fun()
local function asTheGamesNetClient(netClient, test)
  local gameNetClient = GAME.netClient
  GAME.netClient = netClient
  local ok, err = pcall(test)
  GAME.netClient = gameNetClient
  assert(ok, err)
end

local function pingUpdateFromServer(content)
  local message = json.encode({sender = "server", type = "pingUpdate", content = content})
  return NetworkProtocol.markedMessageForTypeAndBody(NetworkProtocol.serverMessageTypes.jsonMessage.prefix, message)
end

local function testTheLoginSaysItUnderstandsPingUpdates()
  local login = ClientProtocol.requestLogin("1", "Bob", 10, "controller", "pacci").messageText
  assert(login.understandsPingUpdates == true, "the client should tell the server it understands ping updates")
end

testTheLoginSaysItUnderstandsPingUpdates()

local function testAPingUpdateHoldsTheCurrentAndAveragePingOfEveryone()
  withStandInLocalPlayer(function()
    local netClient, socket = connectedClientIn(NetClient.STATES.ONLINE)

    socket.incoming = pingUpdateFromServer({
      players = {{publicId = 11, current = 48, jitter = 6, average = 50}, {publicId = 12, current = 90, jitter = 4, average = 85}},
    })
    asTheGamesNetClient(netClient, function()
      netClient:update()
    end)

    local own = netClient:pingOf(11)
    assert(own and own.current == 48 and own.jitter == 6 and own.average == 50, "the client should keep player 11's ping")
    local other = netClient:pingOf(12)
    assert(other and other.current == 90 and other.average == 85, "the client should keep player 12's ping")
  end)
end

testAPingUpdateHoldsTheCurrentAndAveragePingOfEveryone()

local function testPingUpdatesAreHeardInRoomsAndMatches()
  withStandInLocalPlayer(function()
    for _, state in ipairs({NetClient.STATES.ROOM, NetClient.STATES.INGAME}) do
      local netClient, socket = connectedClientIn(state)

      socket.incoming = pingUpdateFromServer({players = {{publicId = 11, current = 30, jitter = 2, average = 30}}})
      asTheGamesNetClient(netClient, function()
        netClient:update()
      end)

      assert(assert(netClient:pingOf(11)).current == 30, "a ping update should be heard in state " .. state)
    end
  end)
end

testPingUpdatesAreHeardInRoomsAndMatches()

local function testPingsAreForgottenOffline()
  withStandInLocalPlayer(function()
    local netClient, socket = connectedClientIn(NetClient.STATES.ONLINE)
    socket.incoming = pingUpdateFromServer({players = {{publicId = 11, current = 48, jitter = 6, average = 48}}})
    asTheGamesNetClient(netClient, function()
      netClient:update()
    end)

    netClient:setState(NetClient.STATES.OFFLINE)

    assert(netClient:pingOf(11) == nil, "an offline client should not show a stale ping")
  end)
end

testPingsAreForgottenOffline()

local function testAPlayerTheLatestUpdateLeftOutHasNoPing()
  withStandInLocalPlayer(function()
    local netClient, socket = connectedClientIn(NetClient.STATES.ONLINE)
    for _, players in ipairs({{{publicId = 7, current = 48, jitter = 6, average = 48}}, {}}) do
      socket.incoming = pingUpdateFromServer({players = players})
      asTheGamesNetClient(netClient, function()
        netClient:update()
      end)
    end

    assert(netClient:pingOf(7) == nil, "player 7 left the latest update, so their old ping no longer counts")
  end)
end

testAPlayerTheLatestUpdateLeftOutHasNoPing()

local function testAPingUpdateWithoutAPlayerListLeavesNoPings()
  withStandInLocalPlayer(function()
    for _, content in ipairs({{}, "garbled"}) do
      local netClient, socket = connectedClientIn(NetClient.STATES.ONLINE)

      socket.incoming = pingUpdateFromServer(content)
      asTheGamesNetClient(netClient, function()
        netClient:update()
      end)

      assert(netClient:pingOf(11) == nil, "an update without a player list should leave no pings")
    end
  end)
end

testAPingUpdateWithoutAPlayerListLeavesNoPings()

local function testAPlayerEntryMissingANumberIsDropped()
  withStandInLocalPlayer(function()
    local netClient, socket = connectedClientIn(NetClient.STATES.ONLINE)

    socket.incoming = pingUpdateFromServer({
      players = {{publicId = 11, current = 48}, {publicId = 12, current = 90, jitter = 4, average = 85}},
    })
    asTheGamesNetClient(netClient, function()
      netClient:update()
    end)

    assert(netClient:pingOf(11) == nil, "player 11's entry has no average or jitter, so it should be dropped")
    assert(assert(netClient:pingOf(12)).average == 85, "player 12's complete entry should still count")
  end)
end

testAPlayerEntryMissingANumberIsDropped()

local function testPingOfAnUnmeasuredPlayerIsNil()
  local netClient = NetClient()

  assert(netClient:pingOf(7) == nil, "a player nobody measured has no ping")
end

testPingOfAnUnmeasuredPlayerIsNil()

local function testOnlyTheFirstErrorReportIsSent()
  local netClient = NetClient()
  local socket = fakeSocket()
  local connections = 0
  netClient.tcpClient.connectToServer = function(tcpClient)
    connections = connections + 1
    tcpClient.socket = socket
    return true
  end

  netClient:sendErrorReport({error = "first"}, "127.0.0.1", 49569)
  netClient:sendErrorReport({error = "second"}, "127.0.0.1", 49569)

  assert(connections == 1, "only the first error report should connect to the server, but it connected " .. connections .. " times")
  assert(#socket.sent == 1, "only the first error report should be sent, but " .. #socket.sent .. " were sent")
  assert(socket.sent[1]:find("first"), "the report sent should be the first one")
end

testOnlyTheFirstErrorReportIsSent()

-- A connected socket whose send buffer is full for the first send, and whose server closes the connection once the client
-- says it sends nothing more; records what was sent and whether the client said so before it closed the socket
local function socketFullForTheFirstSend()
  local socket = fakeSocket()
  local sendsRefused = 0
  local send = socket.send
  function socket:send(message)
    if sendsRefused == 0 then
      sendsRefused = 1
      return nil, "timeout", 0
    end
    return send(self, message)
  end
  function socket:settimeout() end
  function socket:shutdown(side)
    self.shutDownSide = side
  end
  function socket:receive()
    return nil, self.shutDownSide and "closed" or "timeout", ""
  end
  function socket:close()
    self.closedAfterShutdown = self.shutDownSide == "send"
  end
  return socket
end

-- the logout still waiting to be sent when the player logs out reaches the server before the connection is closed
local function testLoggingOutSendsTheLogoutBeforeClosing()
  withStandInLocalPlayer(function()
    local netClient = NetClient()
    local socket = socketFullForTheFirstSend()
    netClient.tcpClient.socket = socket
    netClient:setState(NetClient.STATES.ONLINE)

    netClient:logout()

    assert(#socket.sent == 1 and socket.sent[1]:find("logout", 1, true), "the logout should be sent, but " .. #socket.sent .. " messages were")
    assert(socket.closedAfterShutdown, "the client should tell the server it sends nothing more before closing the socket")
    assert(netClient.state == NetClient.STATES.OFFLINE)
  end)
end

testLoggingOutSendsTheLogoutBeforeClosing()

-- The server asking for a logout, as a login on another computer makes it do, logs the client out wherever it is online
local function testALogoutRequestLogsOut()
  withStandInLocalPlayer(function()
    local states = NetClient.STATES
    for _, state in ipairs({states.ONLINE, states.ROOM, states.INGAME, states.LEAVING_ROOM}) do
      local netClient, socket = connectedClientIn(state)
      function socket:settimeout() end
      function socket:shutdown() end
      local events = {}
      netClient:connectSignal("clientDisconnected", events, function(_, voluntary)
        events[#events + 1] = "disconnected, voluntary: " .. tostring(voluntary)
      end)
      netClient:connectSignal("loggedOutByServer", events, function()
        events[#events + 1] = "logged out by the server"
      end)

      socket.incoming = NetworkProtocol.markedMessageForTypeAndBody(NetworkProtocol.serverMessageTypes.jsonMessage.prefix,
                                                                    json.encode(ServerProtocol.requestLogout().messageText))
      asTheGamesNetClient(netClient, function()
        netClient:update()
      end)

      assert(netClient.state == states.OFFLINE, "a logout request in state " .. state .. " should log the client out")
      assert(socket.sent[1] and socket.sent[1]:find("logout", 1, true), "the server should be sent the logout")
      assert(table.concat(events, ", ") == "disconnected, voluntary: true, logged out by the server", table.concat(events, ", "))
    end
  end)
end

testALogoutRequestLogsOut()

-- The server repeats its request each time the other computer asks again, so a client that stalled reads several at once.
-- The ones after the first belong to the connection it closed, and leave the next one alone.
local function testLogoutRequestsLeftFromTheLastConnectionAreForgotten()
  withStandInLocalPlayer(function()
    local states = NetClient.STATES
    local netClient, socket = connectedClientIn(states.ONLINE)
    function socket:settimeout() end
    function socket:shutdown() end
    local request = NetworkProtocol.markedMessageForTypeAndBody(NetworkProtocol.serverMessageTypes.jsonMessage.prefix,
                                                                json.encode(ServerProtocol.requestLogout().messageText))
    local partOfARequest = request:sub(1, -5)
    socket.incoming = request .. request .. partOfARequest
    asTheGamesNetClient(netClient, function()
      netClient:update()
      assert(netClient.state == states.OFFLINE, "the first request should log the client out")

      local nextSocket = fakeSocket()
      function nextSocket:settimeout() end
      function nextSocket:shutdown() end
      function nextSocket:setoption() end
      function nextSocket:connect()
        return 1
      end
      local createSocket = loveSocket.tcp
      loveSocket.tcp = function()
        return nextSocket
      end
      netClient.tcpClient:connectToServer("127.0.0.1", 49569)
      loveSocket.tcp = createSocket
      netClient:setState(states.ONLINE)
      netClient:update()
      assert(netClient.state == states.ONLINE, "a request from the last connection should not log the client out of the next")
      assert(netClient.tcpClient.data == "", "a part of a message from the last connection should not be read with the next one's")
    end)
  end)
end

testLogoutRequestsLeftFromTheLastConnectionAreForgotten()

local function testADenialKeepsThatTheAccountIsInUse()
  local denial = json.decode(json.encode(ServerProtocol.denyLogin("in use", nil, true).messageText))
  local message = ServerMessages.sanitizeMessage(denial)
  assert(message.login_denied and message.isAccountInUse, "the denial should say that the account is in use")
end

testADenialKeepsThatTheAccountIsInUse()

local function testAnAbortKeepsTheReasonTheServerGives()
  local aborter = {name = "Rattles"}
  local abort = json.decode(json.encode(ServerProtocol.sendGameAbort(aborter, "latency_error").messageText))
  local message = ServerMessages.sanitizeMessage(abort)
  assert(message.gameAbort and message.source == "Rattles", "the abort should name who aborted")
  assert(message.reason == "latency_error", "the abort should keep its reason, got " .. tostring(message.reason))
end

testAnAbortKeepsTheReasonTheServerGives()

-- A login response keeps the league ranges the server sends
local function testALoginResponseKeepsTheLeagueRanges()
  local leagueRanges = {{name = "Copper"}, {name = "Bronze", minRating = 1125}}
  local response = json.decode(json.encode(ServerProtocol.approveLogin(7, nil, nil, nil, nil, leagueRanges).messageText))
  local message = ServerMessages.sanitizeMessage(response)
  assert(message.leagueRanges and message.leagueRanges[2].name == "Bronze" and message.leagueRanges[2].minRating == 1125,
         "the login response keeps the league ranges")
end

testALoginResponseKeepsTheLeagueRanges()

-- The lobby's players and the leaderboard's come back from the wire as online players, with their rating in each mode
local function testTheServersPlayersComeBackAsOnlinePlayers()
  local VS = GameModes.IDs.TWO_PLAYER_VS
  local amy = OnlinePlayer(7, "Amy", {[VS] = ModeRating({rating = 1650, lastRankedGameDate = "2026-12-17"})})
  local lobbyPlayers = {[7] = {publicId = 7, name = "Amy", state = "lobby", ratings = {[VS] = 1650}, player = amy:toMessage()}}
  local lobby = ServerMessages.sanitizeMessage(json.decode(json.encode(ServerProtocol.lobbyStateV2(lobbyPlayers, {}, false).messageText)))
  local lobbyAmy = lobby.content.players[7].player
  assert(lobbyAmy.publicPlayerID == 7 and assert(lobbyAmy:getRating(VS)).rating == 1650, "the lobby's player is an online player")

  local leaderboard = ServerMessages.sanitizeMessage(json.decode(json.encode(ServerProtocol.sendLeaderboard({}, {amy}).messageText)))
  local rankedAmy = leaderboard.leaderboardReport[1]
  assert(rankedAmy.name == "Amy" and rankedAmy:getRating(VS).lastRankedGameDate == "2026-12-17",
         "the leaderboard's player is an online player")
end

testTheServersPlayersComeBackAsOnlinePlayers()

local function testADenialKeepsThatTheServerIsRestarting()
  local denial = json.decode(json.encode(ServerProtocol.denyLogin("restarting", nil, nil, true).messageText))
  assert(ServerMessages.sanitizeMessage(denial).isServerRestarting, "the denial should say that the server is restarting")
end

testADenialKeepsThatTheServerIsRestarting()

-- The restarting server closes the connection, or there is none, which the login that waits for it carries on through
local function testLosingTheConnectionWhileTheServerRestartsKeepsLoggingIn()
  withStandInLocalPlayer(function()
    local netClient, socket = connectedClientIn(NetClient.STATES.LOGIN)
    local loginRoutine = LoginRoutine(netClient.tcpClient, "127.0.0.1", 49569, true)
    loginRoutine.isServerRestarting = true
    function loginRoutine:progress()
      return false, "waiting"
    end
    netClient.loginRoutine = loginRoutine
    local disconnects = 0
    netClient:connectSignal("clientDisconnected", netClient, function()
      disconnects = disconnects + 1
    end)
    function socket:receive()
      return nil, "closed", ""
    end

    netClient:update()
    assert(not netClient:isConnected(), "the closed connection should be dropped")
    netClient:update()

    assert(disconnects == 0 and netClient:isLoggingIn(), "the login should go on without a connection")
    assert(netClient:isWaitingForServerRestart())
  end)
end

testLosingTheConnectionWhileTheServerRestartsKeepsLoggingIn()
