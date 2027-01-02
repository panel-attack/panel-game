require("server.server_globals")
local GameModes = require("common.data.GameModes")
local NetworkProtocol = require("common.network.NetworkProtocol")
local Connection = require("server.Connection")
local Playerbase = require("server.PlayerBase")
local Server = require("server.server")
local MockPersistence = require("server.tests.MockPersistence")

local testServer = {publicIdToPlayer = {}}

testServer.insertBan = function (ip, reason, completionTime)
  return {} -- might need more details later like reason and completiontime
end

testServer.playerbase = Playerbase({}, MockPersistence)
MockPersistence.setPlayerDataRef(testServer.playerbase.players)
testServer.playerbase:addPlayer("1", "Jerry")
testServer.playerbase:addPlayer("2", "Ben")

setmetatable(testServer, Server)

function testLoginInvalidName()
  -- blank name
  local approved, _ = testServer:canLogin("2", nil, "1.1.1.1", ENGINE_VERSION)
  assert(not approved)

  -- anonymous
  approved, _ = testServer:canLogin("2", "anonymous", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)

  -- Anonymous
  approved, _ = testServer:canLogin("2", "Anonymous", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)

  -- defaultname
  approved, _ = testServer:canLogin("2", "defaultnam", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)

  -- only alpha numeric and underscores
  approved, _ = testServer:canLogin("2", "L$3t", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)

  -- NAME_LENGTH_LIMIT
  approved, _ = testServer:canLogin("2", "testtesttesttesttesttest", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)
end

testLoginInvalidName()

function testLoginInvalidUserID()
  -- no user ID
  local approved, _ = testServer:canLogin(nil, "Bob", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)

  -- asking for new user, but name alread taken
  approved, _ = testServer:canLogin("need a new user id", "Jerry", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)

  -- fake ID
  approved, _ = testServer:canLogin("42", "Bob", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)

  -- have account, name taken and doesn't match ID
  approved, _ = testServer:canLogin("2", "Jerry", "1.1.1.1", ENGINE_VERSION)
  assert(not approved)
end

testLoginInvalidUserID()

function testLoginDeniedForInvalidVersion()
  local approved, _ = testServer:canLogin("2", "BEN", "1.1.1.1", "XXX")
  assert(not approved)
end

testLoginDeniedForInvalidVersion()

function testLoginAllowed()
  -- can login if have account and username case changed
  local approved, _ = testServer:canLogin("2", "BEN", "1.1.1.1", ENGINE_VERSION)
  assert(approved)

  -- can login if have account and changes name
  approved, _ = testServer:canLogin("2", "Jeremy", "1.1.1.1", ENGINE_VERSION)
  assert(approved)

  -- can login if have account and name isn't changed
  approved, _ = testServer:canLogin("2", "Ben", "1.1.1.1", ENGINE_VERSION)
  assert(approved)

  -- can login with new account if name not taken
  approved, _ = testServer:canLogin("need a new user id", "Joseph", "1.1.1.1", ENGINE_VERSION)
  assert(approved)
end

testLoginAllowed()

local ServerTesting = require("server.tests.ServerTesting")
local Player = require("server.Player")
local MockConnection = require("server.tests.MockConnection")

-- A test server with a player of its own to log in, so these logins leave ServerTesting's shared players alone
---@return Server server
---@return ServerPlayer player
---@return {publicPlayerID: integer, releaseVersion: string?}[] logins the logins the server recorded
local function serverWithNewPlayer()
  local server, logins = ServerTesting.getTestServer()
  server.playerbase:addPlayer("100", "Carl")
  return server, Player("100", MockConnection(), "Carl", 100), logins
end

local function testLoginLogsTheClientsReleaseVersion()
  local server, newPlayer = serverWithNewPlayer()
  local player
  local logged = ServerTesting.collectLogs(function()
    player = ServerTesting.login(server, newPlayer, true, "beta 2026-05-07_12-45-08")
  end)

  assert(player.releaseVersion == "beta 2026-05-07_12-45-08", "the player should keep the release version, got " .. tostring(player.releaseVersion))
  assert(ServerTesting.countMatching(logged, "release version: beta 2026-05-07_12-45-08") == 1, "the login should be logged with its release version")
end

testLoginLogsTheClientsReleaseVersion()

local function testLoginFromAClientThatSendsNoReleaseVersionIsLoggedAsUnknown()
  local server, newPlayer = serverWithNewPlayer()
  local logged = ServerTesting.collectLogs(function()
    ServerTesting.login(server, newPlayer, true, nil)
  end)

  assert(ServerTesting.countMatching(logged, "release version: Unknown") == 1, "a login without a release version should be logged as Unknown")
end

testLoginFromAClientThatSendsNoReleaseVersionIsLoggedAsUnknown()

local function testLoginCutsALongReleaseVersion()
  local server, newPlayer = serverWithNewPlayer()
  local player = ServerTesting.login(server, newPlayer, true, string.rep("x", 500))

  assert(player.releaseVersion == string.rep("x", 100), "a release version should be cut to 100 characters, got " .. #player.releaseVersion)
end

testLoginCutsALongReleaseVersion()

local function testLoginIsRecordedInTheDatabaseWithItsReleaseVersion()
  local server, newPlayer, logins = serverWithNewPlayer()
  local player = ServerTesting.login(server, newPlayer, true, "beta 2026-05-07_12-45-08")

  assert(#logins == 1, "the login should be recorded once, got " .. #logins)
  assert(logins[1].publicPlayerID == player.publicPlayerID)
  assert(logins[1].releaseVersion == "beta 2026-05-07_12-45-08", "the login should be recorded with its release version, got " .. tostring(logins[1].releaseVersion))
end

testLoginIsRecordedInTheDatabaseWithItsReleaseVersion()

local PRIVATE_ID = "5550001234"

-- A test server on which Dora has PRIVATE_ID and Carl has another
---@return Server
local function createServerWithDora()
  local server = ServerTesting.getTestServer()
  server:initializeLeaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), "")
  server.playerbase:addPlayer("100", "Carl")
  server.playerbase:addPlayer(PRIVATE_ID, "Dora")
  return server
end

local function testChangedAndRefusedNamesAreLoggedWithoutThePrivateId()
  local server = createServerWithDora()
  local logged = ServerTesting.collectLogs(function()
    ServerTesting.login(server, Player(PRIVATE_ID, MockConnection(), "Doris", 101), true)
    assert(not server:canLogin(PRIVATE_ID, "Carl", "1.1.1.1", ENGINE_VERSION), "a taken name should be refused")
  end)

  assert(ServerTesting.countMatching(logged, "Dora changed name to Doris") == 1, "the new name should be logged")
  assert(ServerTesting.countMatching(logged, "Doris tried to use already taken name: Carl") == 1, "the refused name should be logged")
  assert(ServerTesting.countMatching(logged, PRIVATE_ID) == 0, "the private ID should not be logged")
end

testChangedAndRefusedNamesAreLoggedWithoutThePrivateId()

local function testALoginThatFailsWithAnErrorIsLoggedWithoutThePrivateId()
  local server = createServerWithDora()
  server.login = function()
    error("this login fails")
  end
  local logged = ServerTesting.collectLogs(function()
    ServerTesting.login(server, Player(PRIVATE_ID, MockConnection(), "Dora", 101), true)
  end)

  assert(ServerTesting.countMatching(logged, '"name":"Dora"') == 1, "the message should be logged")
  assert(ServerTesting.countMatching(logged, PRIVATE_ID) == 0, "the private ID should not be logged")
end

testALoginThatFailsWithAnErrorIsLoggedWithoutThePrivateId()

local function testTheIdOfANewPlayerIsNotLogged()
  local connection = Connection({}, 1, os.time)
  local logged = ServerTesting.collectLogs(function()
    connection:sendJson({messageType = NetworkProtocol.serverMessageTypes.jsonMessage, messageText = {new_user_id = PRIVATE_ID, name = "Emma"}})
  end)

  assert(ServerTesting.countMatching(logged, '"name":"Emma"') == 1, "the message should be logged")
  assert(ServerTesting.countMatching(logged, PRIVATE_ID) == 0, "the private ID should not be logged")
  assert(connection.outgoingMessageQueue:pop():find(PRIVATE_ID, 1, true), "the player should be sent their ID")
end

testTheIdOfANewPlayerIsNotLogged()
