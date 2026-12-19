local LoginRoutine = require("client.src.network.LoginRoutine")

-- A tcp client that connects at once and answers each request with the next of replies, in order,
-- keeping every request it was sent in sentRequests
---@param replies table[]
local function fakeTcpClient(replies)
  local tcpClient = {sentRequests = {}}
  function tcpClient:connectToServer()
    return true
  end
  function tcpClient:sendRequest(request)
    self.sentRequests[#self.sentRequests + 1] = request
    local reply = table.remove(replies, 1)
    return {tryGetValue = function() return "received", reply end}
  end
  function tcpClient:resetNetwork() end
  return tcpClient
end

-- Runs the login routine against replies to the end and returns its result, putting back the server the game was connected to
---@param replies table[]
---@return table result
---@return table[] sentRequests the requests the routine sent, in order
local function loginWith(replies)
  local connectedIp, connectedPort = GAME.connected_server_ip, GAME.connected_server_port
  local tcpClient = fakeTcpClient(replies)
  local routine = LoginRoutine(tcpClient, "127.0.0.1", 49569)
  local ok, done, result = pcall(routine.progress, routine)
  GAME.connected_server_ip, GAME.connected_server_port = connectedIp, connectedPort
  assert(ok, done)
  assert(done, "the login should finish once every reply is received")
  return result, tcpClient.sentRequests
end

local function testServerNoticeIsAppendedToTheLoginMessage()
  local result = loginWith({
    {versionCompatible = true},
    {login_successful = true, server_notice = "Maintenance tonight\\nBack soon"},
  })

  assert(result.loggedIn)
  local expected = loc("lb_welcome_back", config.name) .. "\nMaintenance tonight\nBack soon"
  assert(result.message == expected, "expected the message\n" .. expected .. "\nbut got\n" .. result.message)
end

testServerNoticeIsAppendedToTheLoginMessage()

-- A tcp client that connects at once and never hears back from the server
local function silentTcpClient()
  local tcpClient = fakeTcpClient({})
  function tcpClient:sendRequest()
    return {tryGetValue = function() return "waiting" end}
  end
  return tcpClient
end

local function testWaitingForTheServerSaysLoggingInInTheGamesLanguage()
  local connectedIp, connectedPort = GAME.connected_server_ip, GAME.connected_server_port
  local routine = LoginRoutine(silentTcpClient(), "127.0.0.1", 49569)
  local ok, done, status = pcall(routine.progress, routine)
  GAME.connected_server_ip, GAME.connected_server_port = connectedIp, connectedPort
  assert(ok, done)
  assert(not done, "the login should still be waiting for the server")
  assert(status == loc("lb_login"), "expected the status " .. loc("lb_login") .. " but got " .. tostring(status))
end

testWaitingForTheServerSaysLoggingInInTheGamesLanguage()

local function testLoginSendsTheReleaseVersion()
  local _, sentRequests = loginWith({
    {versionCompatible = true},
    {login_successful = true},
  })

  local loginRequest = sentRequests[2].messageText
  assert(loginRequest.login_request, "the second request should be the login")
  assert(loginRequest.release_version == GAME:releaseVersionName(), "the login should name the running build, got " .. tostring(loginRequest.release_version))
end

testLoginSendsTheReleaseVersion()

-- The login result keeps the league ranges the server sends, for the net client to build its ladder from
local function testTheLoginResultKeepsTheServersLeagueRanges()
  local leagueRanges = {{name = "Copper"}, {name = "Bronze", minRating = 1125}}
  local result = loginWith({
    {versionCompatible = true},
    {login_successful = true, leagueRanges = leagueRanges},
  })

  assert(result.leagueRanges == leagueRanges, "the login result has the league ranges " .. tostring(result.leagueRanges))
end

testTheLoginResultKeepsTheServersLeagueRanges()
