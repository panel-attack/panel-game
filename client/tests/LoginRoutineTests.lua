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

local ACCOUNT_IN_USE = {login_denied = true, isAccountInUse = true, reason = "This account is already logged in"}

-- Runs a login whose account is logged in on another computer, which logs out after the number of denials, a tenth of a second
-- passing each time the routine runs
---@param denialCount integer
---@param isReconnect boolean
---@return table result
---@return table[] loginRequests the message texts of the logins sent, in order
---@return table<string, boolean> statuses every status the routine gave while it ran
---@return number seconds how long the login took
local function loginWhileInUse(denialCount, isReconnect)
  local connectedIp, connectedPort = GAME.connected_server_ip, GAME.connected_server_port
  local replies = {{versionCompatible = true}}
  for i = 1, denialCount do
    replies[i + 1] = ACCOUNT_IN_USE
  end
  replies[#replies + 1] = {login_successful = true}
  local tcpClient = fakeTcpClient(replies)
  local routine = LoginRoutine(tcpClient, "127.0.0.1", 49569, isReconnect)
  local getTime = love.timer.getTime
  local seconds = 0
  love.timer.getTime = function()
    return seconds
  end
  local statuses = {}
  local done, result = routine:progress()
  while not done do
    statuses[result] = true
    seconds = seconds + 0.1
    done, result = routine:progress()
  end
  love.timer.getTime = getTime
  GAME.connected_server_ip, GAME.connected_server_port = connectedIp, connectedPort
  local loginRequests = {}
  for i = 2, #tcpClient.sentRequests do
    loginRequests[i - 1] = tcpClient.sentRequests[i].messageText
  end
  return result, loginRequests, statuses, seconds
end

local function testALoginWaitsForTheOtherComputerToLogOut()
  local result, loginRequests, statuses = loginWhileInUse(3, false)

  assert(result.loggedIn, "the login should go through once the other computer logged out")
  assert(#loginRequests == 4, "each denial should be followed by one more login, but " .. #loginRequests .. " were sent")
  assert(loginRequests[1].shouldLogOutOtherClient, "the login should ask for the other computer to be logged out")
  assert(statuses[loc("lb_waiting_for_logout")], "the player should be told what the login waits for")
end

testALoginWaitsForTheOtherComputerToLogOut()

local function testALoginGivesUpOnAComputerThatStaysLoggedIn()
  local result, _, _, seconds = loginWhileInUse(100, false)

  assert(not result.loggedIn)
  assert(result.message == loc("lb_logout_failed"), "the player should be told the other computer stayed logged in, got " .. result.message)
  assert(seconds >= 15 and seconds < 17, "the login should wait 15 seconds, but waited " .. seconds)
end

testALoginGivesUpOnAComputerThatStaysLoggedIn()

-- A client that lost its connection logs in again by itself, which must not log out a computer the player went on to
local function testAReconnectWaitsWithoutLoggingTheOtherComputerOut()
  local result, loginRequests, statuses = loginWhileInUse(3, true)

  assert(result.loggedIn, "the reconnect should go through once the server dropped the lost connection")
  for _, loginRequest in ipairs(loginRequests) do
    assert(not loginRequest.shouldLogOutOtherClient, "a reconnect should leave the other computer logged in")
  end
  assert(not statuses[loc("lb_waiting_for_logout")], "a reconnect waits on no other computer to log out")

  result = loginWhileInUse(100, true)
  assert(result.message:find(ACCOUNT_IN_USE.reason, 1, true), "a reconnect that gives up should say why, got " .. result.message)
end

testAReconnectWaitsWithoutLoggingTheOtherComputerOut()
