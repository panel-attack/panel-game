---@diagnostic disable: invisible, undefined-field, inject-field
local PingStats = require("common.network.PingStats")
local Server = require("server.server")
local MockPersistence = require("server.tests.MockPersistence")
local ClientProtocol = require("common.network.ClientProtocol")
local InputBundle = require("common.network.InputBundle")
local MockConnection = require("server.tests.MockConnection")
local Player = require("server.Player")
local json = require("common.lib.dkjson")
local GameModes = require("common.data.GameModes")
local logger = require("common.lib.logger")

local ServerTesting = {}

ServerTesting.players = {
  Player("1", MockConnection(), "Bob", 4),
  Player("2", MockConnection(), "Alice", 5),
  Player("3", MockConnection(), "Ben", 8),
  Player("4", MockConnection(), "Jerry", 24),
  Player("5", MockConnection(), "Berta", 38),
  Player("6", MockConnection(), "Raccoon", 83),
}

ServerTesting.players[1].rating = 1500
ServerTesting.players[1].placementsDone = false
ServerTesting.players[2].rating = 1732
ServerTesting.players[2].placementsDone = true
ServerTesting.players[3].rating = 1458
ServerTesting.players[3].placementsDone = true
ServerTesting.players[4].rating = 1300
ServerTesting.players[4].placementsDone = false
ServerTesting.players[5].rating = 1222
ServerTesting.players[5].placementsDone = true
ServerTesting.players[6].rating = 432
ServerTesting.players[6].placementsDone = true

local playerData = {}
for i, player in ipairs(ServerTesting.players) do
  player:updateSettings({inputMethod = "controller", level = 10})
  player.connection.loggedIn = false
  -- the mock connections stand in for a fresh connection on every login, which starts unmeasured
  player.connection.pingStats = PingStats()
  playerData[player.userId] = player.name
end

local defaultRating = 1500
ServerTesting.leaderboardData = {}

local rowHeader = {"user_id", "user_name", "rating", "placement_done", "placement_rating"}
function ServerTesting.addToLeaderboard(lb, player)
  local dataRow = {player.userId, player.name}

  if not player.placementsDone then
    dataRow[3] = defaultRating
    dataRow[4] = tostring(false)
    dataRow[5] = player.rating
    lb.loadedPlacementMatches.incomplete[player.userId] = {}
  else
    dataRow[3] = player.rating
    dataRow[4] = tostring(true)
  end

  lb:importData({rowHeader, dataRow})
end

-- Makes the connections of the players stand in for new ones nobody has logged in on
function ServerTesting.resetConnections()
  ServerTesting.clearOutgoingMessages(ServerTesting.players)
  for _, player in ipairs(ServerTesting.players) do
    player.connection.loggedIn = false
    player.connection.incomingMessageQueue:clear()
    player.connection.incomingInputQueue:clear()
  end
end

-- Returns a server with the test players, no real sockets or database and a clock that only moves when a test says so, and the
-- list its logins are recorded in
---@return Server server
---@return {publicPlayerID: integer, releaseVersion: string?}[] logins
function ServerTesting.getTestServer()
  ServerTesting.resetConnections()
  MockPersistence.setTestData(ServerTesting.players)
  local testServer = Server(false, MockPersistence)
  testServer:initializePlayerData("", playerData)
  testServer.now = 1000
  testServer.clock = function() return testServer.now end

  -- records logins instead of writing them to the database
  local logins = {}
  testServer.database = {
    insertLogin = function(_, publicPlayerID, releaseVersion)
      logins[#logins + 1] = {publicPlayerID = publicPlayerID, releaseVersion = releaseVersion}
      return true
    end
  }

  -- let's just wrap and overwrite the functions that directly access the database for now
  testServer.logIP = function(player, ipAddress) end
  testServer.getMessages = function(player) return {} end
  testServer.getUnseenBans = function(player) return {} end
  testServer.markBanAsSeen = function(banId) end
  testServer.markMessageAsSeen = function(messageId) end
  testServer.getBanByIP = function(ip) end
  testServer.insertBan = function(ip, reason, completionTime) end

  -- we don't want to call anything that has anything to do with real sockets
  -- messages just get injected into the MockConnection queues
  testServer.update = function(self)
    self:processMessages()
    self:updateRooms()
    self:broadCastLobbyIfChanged()
    self.lastProcessTime = os.time()
  end

  return testServer, logins
end

---@param server Server
---@param seconds number
function ServerTesting.advance(server, seconds)
  server.now = server.now + seconds
  server:update()
end

---@param server Server
---@param player ServerPlayer
---@param understandsPingUpdates boolean? if the login says the client understands ping updates
---@param releaseVersion string? the release version the login names
---@return ServerPlayer # the new player object generated on the server; use instead of the param player going forward
function ServerTesting.login(server, player, understandsPingUpdates, releaseVersion)
  if not player.connection.socket then
    player.connection:restore()
  end
  player.connection.loggedIn = false
  -- the mock connections stand in for a fresh connection on every login, which starts unmeasured
  player.connection.pingStats = PingStats()
  server:addConnection(player.connection)
  local loginRequest = ClientProtocol.requestLogin(player.userId, player.name, 10, "controller", "pacci", nil, nil, nil, nil, true, "with my name", releaseVersion).messageText
  loginRequest.understandsPingUpdates = understandsPingUpdates
  player.connection:receiveMessage(json.encode(loginRequest))
  server:update()
  player.connection.outgoingMessageQueue:clear()
  return server.connectionToPlayer[player.connection]
end

function ServerTesting.clearOutgoingMessages(p)
  for _, player in pairs(p) do
    player.connection.outgoingMessageQueue:clear()
    player.connection.outgoingInputQueue:clear()
  end
end

-- Hands the server a json message as if player's client had sent it, for the next server update
---@param player ServerPlayer
---@param messageText table
function ServerTesting.receiveMessage(player, messageText)
  ServerTesting.receiveEncodedMessage(player, json.encode(messageText))
end

-- Hands the server json exactly as written, for messages the game's own encoder would not write
---@param player ServerPlayer
---@param encodedMessage string
function ServerTesting.receiveEncodedMessage(player, encodedMessage)
  player.connection:receiveMessage(encodedMessage)
end

-- Hands the server an input as if player's client had sent it, for the next server update
---@param player ServerPlayer
---@param input string
function ServerTesting.receiveInput(player, input)
  player.connection:receiveInput(input)
end

-- Takes what the server sent player out of their connection, which keeps the json messages and the inputs apart
---@param player ServerPlayer
---@return table[] messages the json message texts, oldest first
---@return string[] inputs the marked input messages, oldest first
function ServerTesting.takeSentMessages(player)
  local messages, inputs = {}, {}
  while player.connection.outgoingMessageQueue:len() > 0 do
    messages[#messages + 1] = player.connection.outgoingMessageQueue:pop().messageText
  end
  while player.connection.outgoingInputQueue:len() > 0 do
    inputs[#inputs + 1] = player.connection.outgoingInputQueue:pop()
  end
  return messages, inputs
end

function ServerTesting.setupRoom(server, player1, player2, alreadyLoggedIn)
  if not alreadyLoggedIn then
    player1 = ServerTesting.login(server, player1)
    player2 = ServerTesting.login(server, player2)
    ServerTesting.clearOutgoingMessages({player1, player2})
  end
  player1.connection:receiveMessage(json.encode(ClientProtocol.updateChallengeStatus(player1.publicPlayerID, player2.publicPlayerID, GameModes.IDs.TWO_PLAYER_VS, true).messageText))
  server:update()
  player2.connection:receiveMessage(json.encode(ClientProtocol.updateChallengeStatus(player2.publicPlayerID, player1.publicPlayerID, GameModes.IDs.TWO_PLAYER_VS, true).messageText))
  server:update()
  ServerTesting.clearOutgoingMessages({player1, player2})

  return server.playerToRoom[player1]
end

local readyMessage = json.encode({menu_state = {wants_ready = true, loaded = true, ready = true}})

-- Hands the server the message of each player's client that it has loaded a match, for the next server update
---@param room Room
---@param players ServerPlayer[]
---@param matchNumber integer
function ServerTesting.receiveLoaded(room, players, matchNumber)
  for _, player in ipairs(players) do
    ServerTesting.receiveMessage(player, ClientProtocol.sendMatchLoaded(room.roomNumber, matchNumber).messageText)
  end
end

-- Hands the server the result of the room's running match as player's client reports it, for the next server update
---@param room Room
---@param player ServerPlayer
---@param places integer[]
---@param performances StackPerformance[]? by player number, everyone the same if nil
function ServerTesting.receiveResult(room, player, places, performances)
  local gameOverClock = 500
  performances = performances or ServerTesting.createEqualPerformances(#places, gameOverClock)
  ServerTesting.receiveMessage(player, ClientProtocol.sendMatchResult(room.roomNumber, room.matchCount, places, performances, gameOverClock).messageText)
end

-- Creates what a client reports when every player did the same
---@param playerCount integer
---@param framesSurvived integer
---@return StackPerformance[]
function ServerTesting.createEqualPerformances(playerCount, framesSurvived)
  local performances = {}
  for i = 1, playerCount do
    performances[i] = {framesSurvived = framesSurvived, healthLeft = 0, garbageLinesSent = 60}
  end
  return performances
end

-- Takes the bundles the server sent player out of their connection
---@param player ServerPlayer
---@param playerNumber integer
---@return string inputs of the player number in the bundles
function ServerTesting.takeInputsOf(player, playerNumber)
  local _, bundles = ServerTesting.takeSentMessages(player)
  local inputs = ""
  for _, message in ipairs(bundles) do
    local body = message:match("^B(.*)←J←$")
    inputs = inputs .. InputBundle.decodeInputs(body)[playerNumber]
  end
  return inputs
end

-- Readies everyone in the room up and has their clients load the match, which begins
function ServerTesting.startGame(server, room)
  for i, player in ipairs(room.players) do
    player.connection:receiveMessage(readyMessage)
  end
  server:update()
  ServerTesting.receiveLoaded(room, room.players, room.matchCount)
  server:update()
  ServerTesting.clearOutgoingMessages(room.players)
  ServerTesting.clearOutgoingMessages(room.spectators)
end

function ServerTesting.addSpectator(server, room, spectator)
  spectator.connection:receiveMessage(json.encode(ClientProtocol.requestSpectate(spectator.name, room.roomNumber).messageText))
  server:update()
  ServerTesting.clearOutgoingMessages({spectator})
end

-- Runs fn while collecting every message logged, of any level but trace
---@param fn function
---@return string[]
function ServerTesting.collectLogs(fn)
  local logged = {}
  local originalDebug, originalInfo, originalWarn, originalError = logger.debug, logger.info, logger.warn, logger.error
  logger.warn = function(message)
    logged[#logged + 1] = message
  end
  logger.debug, logger.info, logger.error = logger.warn, logger.warn, logger.warn
  local status, err = pcall(fn)
  logger.debug, logger.info, logger.warn, logger.error = originalDebug, originalInfo, originalWarn, originalError
  assert(status, err)
  return logged
end

-- Counts the messages that contain text
---@param messages string[]
---@param text string
---@return integer
function ServerTesting.countMatching(messages, text)
  local count = 0
  for _, message in ipairs(messages) do
    if message:find(text, 1, true) then
      count = count + 1
    end
  end
  return count
end

return ServerTesting
