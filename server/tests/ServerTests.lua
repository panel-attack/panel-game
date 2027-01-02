---@diagnostic disable: invisible, undefined-field
local MockPersistence = require("server.tests.MockPersistence")
local ClientProtocol = require("common.network.ClientProtocol")
local json = require("common.lib.dkjson")
local ServerTesting = require("server.tests.ServerTesting")
local Leaderboard = require("server.Leaderboard")
local GameModes = require("common.data.GameModes")
local tableUtils = require("common.lib.tableUtils")
local LeagueLadder = require("common.data.LeagueLadder")
local Player = require("server.Player")
local MockConnection = require("server.tests.MockConnection")

local function testLogin()
  local server = ServerTesting.getTestServer()

  local bob = ServerTesting.players[1]
  server:addConnection(bob.connection)
  server:update()

  bob.connection:receiveMessage(json.encode(ClientProtocol.requestLogin(bob.userId, bob.name, 10, "controller", "pacci", nil, nil, nil, nil, true, "with my name").messageText))
  server:update()

  assert(server.connectionNumberIndex == 2)
  local p = server.connectionToPlayer[bob.connection]
  assert(p)
  assert(server.nameToPlayer["Bob"] == p)
  local message = bob.connection.outgoingMessageQueue:pop()
  assert(message and message.messageText.type == "loginResponse" and message.messageText.content.approved)
  local content = message.messageText.content
  assert(content.publicId == p.publicPlayerID and content.serverTime and content.nameChanged ~= nil,
         "the login response keeps the fields released clients read")
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message and message.type == "lobbyStateV2" and message.content.players and message.content.players[4].name == "Bob")
end

local function testRoomSetup()
  local server = ServerTesting.getTestServer()
  local alice = ServerTesting.login(server, ServerTesting.players[2])
  local ben = ServerTesting.login(server, ServerTesting.players[3])
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  -- there are other tests to verify lobby data
  ServerTesting.clearOutgoingMessages({alice, ben, bob})

  alice.connection:receiveMessage(json.encode(ClientProtocol.updateChallengeStatus(alice.publicPlayerID, ben.publicPlayerID, GameModes.IDs.TWO_PLAYER_VS, true).messageText))
  server:update()
  assert(server.proposals[alice.publicPlayerID][ben.publicPlayerID][GameModes.IDs.TWO_PLAYER_VS] == true)
  local message = ben.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "challengeUpdate" and message.content.sender == "Alice" and message.content.receiver == "Ben")
  assert(ben.connection.outgoingMessageQueue:len() == 0)

  ben.connection:receiveMessage(json.encode(ClientProtocol.updateChallengeStatus(ben.publicPlayerID, alice.publicPlayerID, GameModes.IDs.TWO_PLAYER_VS, true).messageText))
  server:update()
  assert(server.proposals[alice.publicPlayerID] == nil or next(server.proposals[alice.publicPlayerID]) == nil)
  assert(server.proposals[ben.publicPlayerID] == nil or next(server.proposals[ben.publicPlayerID]) == nil)
  assert(server.roomNumberIndex == 2)
  local room = server.playerToRoom[alice]
  assert(room and room.roomNumber == 1)
  assert(room == server.playerToRoom[ben])
  assert(room.gameMode.name == GameModes.gameModeIdToName[GameModes.IDs.TWO_PLAYER_VS])
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "roomUpdate" and tableUtils.length(message.content.players) == 2)
  -- a client loads the scene the room names, and a client of another version names its scenes differently
  assert(message.content.gameMode.gameScene == nil, "the server sent the game scene " .. tostring(message.content.gameMode.gameScene))
  message = ben.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "roomUpdate" and tableUtils.length(message.content.players) == 2)

  message = bob.connection.outgoingMessageQueue:pop().messageText.content
  assert(message.players and tableUtils.length(message.players) == 3)
  assert(message.rooms and tableUtils.length(message.rooms) == 1)
end

-- same as the other one, except we're specifying TWO_PLAYER_TIME_ATTACK as the game mode for the challenges
local function testRoomSetup2()
  local server = ServerTesting.getTestServer()
  local alice = ServerTesting.login(server, ServerTesting.players[2])
  local ben = ServerTesting.login(server, ServerTesting.players[3])
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  -- there are other tests to verify lobby data
  ServerTesting.clearOutgoingMessages({alice, ben, bob})

  alice.connection:receiveMessage(json.encode(ClientProtocol.updateChallengeStatus(alice.publicPlayerID, ben.publicPlayerID, GameModes.IDs.TWO_PLAYER_TIME_ATTACK, true).messageText))
  server:update()
  assert(server.proposals[alice.publicPlayerID][ben.publicPlayerID][GameModes.IDs.TWO_PLAYER_TIME_ATTACK] == true)
  local message = ben.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "challengeUpdate" and message.content.sender == "Alice" and message.content.receiver == "Ben")
  assert(ben.connection.outgoingMessageQueue:len() == 0)

  ben.connection:receiveMessage(json.encode(ClientProtocol.updateChallengeStatus(ben.publicPlayerID, alice.publicPlayerID, GameModes.IDs.TWO_PLAYER_TIME_ATTACK, true).messageText))
  server:update()
  assert(server.proposals[alice.publicPlayerID] == nil or next(server.proposals[alice.publicPlayerID]) == nil)
  assert(server.proposals[ben.publicPlayerID] == nil or next(server.proposals[ben.publicPlayerID]) == nil)
  assert(server.roomNumberIndex == 2)
  local room = server.playerToRoom[alice]
  assert(room and room.roomNumber == 1)
  assert(room == server.playerToRoom[ben])
  assert(room.gameMode.name == GameModes.gameModeIdToName[GameModes.IDs.TWO_PLAYER_TIME_ATTACK])
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "roomUpdate" and tableUtils.length(message.content.players) == 2)
  message = ben.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "roomUpdate" and tableUtils.length(message.content.players) == 2)

  message = bob.connection.outgoingMessageQueue:pop().messageText.content
  assert(message.players and tableUtils.length(message.players) == 3)
  assert(message.rooms and tableUtils.length(message.rooms) == 1)
end

local readyMessage = json.encode({menu_state = {wants_ready = true, loaded = true, ready = true}})

local function testGameplay()
  local server = ServerTesting.getTestServer()
  local alice = ServerTesting.login(server, ServerTesting.players[2])
  local ben = ServerTesting.login(server, ServerTesting.players[3])
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  ServerTesting.setupRoom(server, alice, ben, true)
  ServerTesting.clearOutgoingMessages({alice, ben, bob})

  alice.connection:receiveMessage(readyMessage)
  server:update()
  local message = ben.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "settingsUpdate")
  ben.connection:receiveMessage(readyMessage)
  server:update()
  -- we only want to assert sparsely here because RoomTests take care of detailed asserts
  -- primarily we want to make sure that messages coming in via the connections are correctly routed to the Room
  -- and messages that should be sent as the result of room events back to the players
  -- so just do a cursory check if ONE of the expected things changed is enough to verify the message (probably) ended up where it should
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "lobbyStateV2")
  assert(message.content.players and tableUtils.length(message.content.players) == 3)
  assert(tableUtils.length(message.content.rooms) == 1)
  local roomNumber, lobbyRoomV2 = next(message.content.rooms)
  assert(lobbyRoomV2 and lobbyRoomV2.state == "playing" and lobbyRoomV2.roomNumber == 1)

  local room = server.playerToRoom[alice]
  for _, player in ipairs({alice, ben}) do
    message = player.connection.outgoingMessageQueue:pop().messageText
    assert(message.type == "matchLoad" and message.content.matchNumber == 1)
  end
  ServerTesting.receiveLoaded(room, {alice, ben}, 1)
  server:update()
  for _, player in ipairs({alice, ben}) do
    message = player.connection.outgoingMessageQueue:pop().messageText
    assert(message.type == "matchBegin" and message.content.matchNumber == 1)
  end

  alice.connection:receiveInput("A")
  ben.connection:receiveInput("g")
  server:update()
  assert(ServerTesting.takeInputsOf(alice, 1) == "g", "the player who challenged first should be player two")
  assert(ServerTesting.takeInputsOf(ben, 2) == "A")

  bob.connection:receiveMessage(json.encode(ClientProtocol.requestSpectate("Bob", 1).messageText))
  server:update()

  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "roomUpdate" and message.content.isSpectating)
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "matchLoad" and message.content.hasBegun)
  ---@type ReplayV3
  local replay = message.content.replay
  assert(replay.stacks[2].inputs == "A1")
  assert(replay.stacks[1].inputs == "g1")

  -- everyone gets the spectator update
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "spectatorUpdate" and message.content and message.content[1] == "Bob")
  message = ben.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "spectatorUpdate" and message.content and message.content[1] == "Bob")
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "spectatorUpdate" and message.content and message.content[1] == "Bob")

  ServerTesting.receiveResult(room, alice, {2, 1})
  server:update()
  ServerTesting.receiveResult(room, ben, {2, 1})
  server:update()

  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameResult")
  message = ben.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameResult")
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameResult")

  -- with some bad luck we'll also get a ranked status update which the server sends way too many of
  alice.connection:receiveMessage(readyMessage)
  -- need to update one time extra to clear out the menu state message
  server:update()
  -- clear the menu state, kinda don't care
  ServerTesting.clearOutgoingMessages({alice, ben, bob})
  ben.connection:receiveMessage(readyMessage)
  server:update()

  -- we checked before that players get the message but not yet for spectators
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "matchLoad" and message.content.matchNumber == 2 and not message.content.hasBegun)

  -- surely this will work properly the second time as well for everyone else
  ServerTesting.clearOutgoingMessages({alice, ben, bob})

  ben.connection:receiveMessage(json.encode(ClientProtocol.leaveRoom().messageText))
  server:update()

  -- the others get informed about the room closing
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "leaveRoom" and message.content.reason == "Ben left")
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "leaveRoom" and message.content.reason == "Ben left")
  -- this was an active quit so ben should get the leave back as well
  message = ben.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "leaveRoom" and message.content.reason == "Ben left")

  -- everyone is back to lobby
  message = alice.connection.outgoingMessageQueue:pop().messageText.content
  assert(message.players and tableUtils.length(message.players) == 3 and tableUtils.length(message.rooms) == 0)
  message = bob.connection.outgoingMessageQueue:pop().messageText.content
  assert(message.players and tableUtils.length(message.players) == 3 and tableUtils.length(message.rooms) == 0)
  message = ben.connection.outgoingMessageQueue:pop().messageText.content
  assert(message.players and tableUtils.length(message.players) == 3 and tableUtils.length(message.rooms) == 0)
end

local function testDisconnect()
  local server = ServerTesting.getTestServer()
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  local alice = ServerTesting.login(server, ServerTesting.players[2])
  local ben = ServerTesting.login(server, ServerTesting.players[3])
  ServerTesting.setupRoom(server, alice, ben, true)
  ServerTesting.addSpectator(server, server.playerToRoom[alice], bob)
  ServerTesting.startGame(server, server.playerToRoom[alice])

  server:closeConnection(ben.connection, "Ben's connection failed")

  local message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "leaveRoom" and message.content.reason == "Ben's connection failed")
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "leaveRoom" and message.content.reason == "Ben's connection failed")
  -- we closed the connection server side which under normal circumstances only happens in case of a disconnect
  -- so the server should no longer try to send them a message
  assert(ben.connection.outgoingMessageQueue:len() == 0)
  assert(ben.connection.loggedIn == false)
  assert(server.connectionToPlayer[ben.connection] == nil)

  server:update()

  -- the people that got kicked out get the new lobby state
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message and message.type == "lobbyStateV2" and message.content.players and message.content.players[5].name == "Alice" and message.content.players[5].state == "lobby")
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message and message.type == "lobbyStateV2" and message.content.players and message.content.players[4].name == "Bob" and message.content.players[4].state == "lobby")
end


local function testLobbyDataComposition()
  local server = ServerTesting.getTestServer()
  local leaderboard = Leaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), MockPersistence)
  for i, player in ipairs(ServerTesting.players) do
    ServerTesting.addToLeaderboard(leaderboard, player)
  end
  server.leaderboard = leaderboard

  local bob = ServerTesting.login(server, ServerTesting.players[1])
  local alice = ServerTesting.login(server, ServerTesting.players[2])
  local ben = ServerTesting.login(server, ServerTesting.players[3])
  local jerry = ServerTesting.login(server, ServerTesting.players[4])

  local room = ServerTesting.setupRoom(server, ben, jerry, true)
  ServerTesting.addSpectator(server, room, bob)
  ServerTesting.clearOutgoingMessages(ServerTesting.players)

  local berta = ServerTesting.login(server, ServerTesting.players[5])

  -- now everyone besides berta and alice are in the room and berta had her messages cleared after login including lobby
  -- so check what alice can see

  local message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "lobbyStateV2")
  message = message.content
  assert(message.players and tableUtils.length(message.players) == 5)
  assert(message.rooms and tableUtils.length(message.rooms) == 1)
  for id, player in pairs(message.players) do
    assert(id == player.publicId)
    assert(player.player.publicPlayerID == id and player.player.name == player.name, "a lobby player is an online player too")
    if player.ratings.TWO_PLAYER_VS then
      assert(player.player.ratings.TWO_PLAYER_VS.rating == player.ratings.TWO_PLAYER_VS,
             "the online player's versus rating is the one released clients read")
    end
    assert((player.state == "lobby" and (player.name == "Alice" or player.name == "Berta") and tonumber(player.ratings.TWO_PLAYER_VS))
        or (player.state == "character select" and (player.name == "Ben" or player.name == "Jerry"))
        or (player.state == "spectating" and player.name == "Bob"))
  end

  local roomNumber, lobbyRoom = next(message.rooms)
  assert(lobbyRoom, "the lobby lists the room")
  assert(lobbyRoom.roomNumber == roomNumber)
  assert(#lobbyRoom.players == 2 and #lobbyRoom.spectators == 1)
  -- in the new lobby data spectators are not invisible anymore!
  assert(message.players[lobbyRoom.spectators[1]].name == "Bob")
  assert(lobbyRoom.gameModeId == GameModes.IDs.TWO_PLAYER_VS)
end

local function testSinglePlayer()
  local server = ServerTesting.getTestServer()
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  local alice = ServerTesting.login(server, ServerTesting.players[2])

  ServerTesting.clearOutgoingMessages({bob, alice})

  bob.connection:receiveMessage(json.encode(ClientProtocol.sendRoomRequest(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_VS_SELF)).messageText))
  server:update()
  assert(server.playerToRoom[bob])
  local message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "roomUpdate")

  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "lobbyStateV2")
  assert(tableUtils.length(message.content.rooms) == 1)

  alice.connection:receiveMessage(json.encode(ClientProtocol.requestSpectate("Alice", server.playerToRoom[bob].roomNumber).messageText))
  server:update()

  assert(server.spectatorToRoom[alice] == server.playerToRoom[bob])
  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "spectatorUpdate")
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "roomUpdate" and message.content.isSpectating)
  assert(tableUtils.deep_content_equal(message.content.gameMode, GameModes.getJSONData(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_VS_SELF))))
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "spectatorUpdate")

  bob.connection:receiveMessage(readyMessage)
  server:update()

  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "matchLoad")
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "matchLoad")

  alice.connection:receiveMessage(json.encode(ClientProtocol.leaveRoom().messageText))
  server:update()

  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "spectatorUpdate")
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "leaveRoom")
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "lobbyStateV2")
  assert(server.spectatorToRoom[alice] == nil, "a spectator who left should no longer be tracked as watching the room")

  alice.connection:receiveMessage(json.encode(ClientProtocol.requestSpectate("Alice", server.playerToRoom[bob].roomNumber).messageText))
  server:update()

  message = bob.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "spectatorUpdate")
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "roomUpdate" and message.content.isSpectating)
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "matchLoad" and message.content.replay)
  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "spectatorUpdate")

  bob.connection:receiveMessage(json.encode(ClientProtocol.sendMatchAbort(server.playerToRoom[bob].roomNumber).messageText))
  server:update()

  message = alice.connection.outgoingMessageQueue:pop().messageText
  assert(message.type == "gameAbort")
end

-- A server with a leaderboard sends its league ranges at login, so the client builds the ladder the server ranks by
local function testTheLoginResponseGivesTheLeagueLadder()
  local server = ServerTesting.getTestServer()
  server.leaderboard = Leaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), MockPersistence)
  local bob = ServerTesting.players[1]
  bob.connection.loggedIn = false
  bob.connection.outgoingMessageQueue:clear()
  server:addConnection(bob.connection)

  bob.connection:receiveMessage(json.encode(ClientProtocol.requestLogin(bob.userId, bob.name, 10, "controller", "pacci", nil, nil, nil, nil, true, "with my name").messageText))
  server:update()

  local content = bob.connection.outgoingMessageQueue:pop().messageText.content
  local ladder = LeagueLadder(content.leagueRanges)
  for _, rating in ipairs({-100, 1124, 1125, 2025}) do
    assert(ladder:getLeagueForRating(rating).name == server.leaderboard:getLeagueName(rating),
           "the ladder of the login response puts " .. rating .. " in " .. ladder:getLeagueForRating(rating).name)
  end
end

-- A player in two rooms would only be taken out of one of them when they disconnect
local function testAPlayerInARoomCannotSpectateAnother()
  local server = ServerTesting.getTestServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  local otherRoom = ServerTesting.setupRoom(server, ServerTesting.players[3], ServerTesting.players[4])
  local player = room.players[1]
  ServerTesting.addSpectator(server, otherRoom, player)
  assert(#otherRoom.spectators == 0 and server.spectatorToRoom[player] == nil)

  server:closeConnection(player.connection, "disconnect")
  server:update()
  assert(server:lobbyStateV2().rooms[otherRoom.roomNumber])
  player.connection:restore()
end

-- A user logged in on one connection can't log in on another, since closing either connection takes the user out of the lobby
local function testSecondLoginOfALoggedInUserIsDenied()
  local server = ServerTesting.getTestServer()
  server.leaderboard = Leaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), MockPersistence)
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  local bobOnAnotherClient = Player(bob.userId, MockConnection(), "Bobby", bob.publicPlayerID)

  local secondLogin = ServerTesting.login(server, bobOnAnotherClient)

  assert(secondLogin == nil, "a second login of a logged in user should be denied")
  assert(server.publicIdToPlayer[bob.publicPlayerID] == bob)
end

-- An error while a player's room closes on their logout leaves their account free to log in again
local function testAnErrorClosingTheRoomLeavesTheAccountFree()
  local server = ServerTesting.getTestServer()
  server.leaderboard = Leaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), MockPersistence)
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  server:create_room(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_VS_SELF), bob)
  server.playerToRoom[bob].close = function()
    error("the room failed to close")
  end

  ServerTesting.collectLogs(function()
    ServerTesting.receiveMessage(bob, {logout = true})
    server:update()
  end)

  assert(ServerTesting.login(server, ServerTesting.players[1]), "the account should be free to log in again")
end

-- Sends the server a login of the player on a connection of its own, as a client on another computer does
---@param server Server
---@param player ServerPlayer
---@param shouldLogOutOtherClient boolean
---@return table response the content of the server's answer
local function loginOnAnotherComputer(server, player, shouldLogOutOtherClient)
  local otherComputer = Player(player.userId, MockConnection(), player.name, player.publicPlayerID)
  otherComputer.connection.loggedIn = false
  server:addConnection(otherComputer.connection)
  local request = ClientProtocol.requestLogin(player.userId, player.name)
  request.messageText.shouldLogOutOtherClient = shouldLogOutOtherClient
  ServerTesting.receiveMessage(otherComputer, request.messageText)
  server:update()
  return ServerTesting.takeSentMessages(otherComputer)[1].content
end

---@return Server
local function createServerWithLeaderboard()
  local server = ServerTesting.getTestServer()
  server.leaderboard = Leaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), MockPersistence)
  return server
end

-- A login on another computer asks the client logged in to log out, and goes through once it did
local function testALoginAsksTheOtherClientToLogOut()
  local server = createServerWithLeaderboard()
  local bob = ServerTesting.login(server, ServerTesting.players[1])

  local denial = loginOnAnotherComputer(server, bob, true)

  assert(not denial.approved and denial.isAccountInUse, "the login should be denied as the account being in use")
  local messages = ServerTesting.takeSentMessages(bob)
  assert(#messages == 1 and messages[1].type == "logoutRequest", "the client logged in should be asked to log out")
  assert(server.publicIdToPlayer[bob.publicPlayerID] == bob, "the client logged in should stay so until it logs out")

  ServerTesting.receiveMessage(bob, {logout = true})
  server:update()

  assert(loginOnAnotherComputer(server, bob, true).approved, "the login should go through once the other client logged out")
end

local function testAReconnectLeavesTheOtherClientLoggedIn()
  local server = createServerWithLeaderboard()
  local bob = ServerTesting.login(server, ServerTesting.players[1])

  local denial = loginOnAnotherComputer(server, bob, false)

  assert(not denial.approved and denial.isAccountInUse, "the login should be denied as the account being in use")
  assert(#ServerTesting.takeSentMessages(bob) == 0, "the client logged in should hear nothing of it")
end

local function testAClientThatDoesNotUnderstandLogoutRequestsGetsNone()
  local server = createServerWithLeaderboard()
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  bob.understandsLogoutRequests = false

  assert(loginOnAnotherComputer(server, bob, true).isAccountInUse, "the login should be denied as the account being in use")
  assert(#ServerTesting.takeSentMessages(bob) == 0, "a client that doesn't know the request should not get it")
end

local function testOnlyAClientThatSaysSoUnderstandsLogoutRequests()
  local server = createServerWithLeaderboard()
  local connection = MockConnection()
  connection.loggedIn = false
  server:addConnection(connection)
  local request = ClientProtocol.requestLogin("1", "Bob").messageText
  request.understandsLogoutRequests = nil
  connection:receiveMessage(json.encode(request))
  server:update()
  assert(server.connectionToPlayer[connection].understandsLogoutRequests == false)
end

testLogin()
testTheLoginResponseGivesTheLeagueLadder()
testRoomSetup()
testRoomSetup2()
testGameplay()
testDisconnect()
testLobbyDataComposition()
testSinglePlayer()
testAPlayerInARoomCannotSpectateAnother()
testSecondLoginOfALoggedInUserIsDenied()
testAnErrorClosingTheRoomLeavesTheAccountFree()
testALoginAsksTheOtherClientToLogOut()
testAReconnectLeavesTheOtherClientLoggedIn()
testAClientThatDoesNotUnderstandLogoutRequestsGetsNone()
testOnlyAClientThatSaysSoUnderstandsLogoutRequests()
