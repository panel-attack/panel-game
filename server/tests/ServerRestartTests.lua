---@diagnostic disable: invisible
require("server.server_globals")
local ServerRestart = require("server.ServerRestart")
local ServerTesting = require("server.tests.ServerTesting")
local MockConnection = require("server.tests.MockConnection")
local FileIO = require("server.FileIO")
local ClientProtocol = require("common.network.ClientProtocol")
local GameModes = require("common.data.GameModes")
local tableUtils = require("common.lib.tableUtils")

local START_TIME = 1000

-- A test server whose restart reads its requests from an empty folder of its own, and is updated by hand
local function newServer()
  local folder = os.tmpname()
  os.remove(folder)
  FileIO.makeDirectory(folder)
  local server = ServerTesting.getTestServer()
  server.restart = ServerRestart(server, folder)
  return server, folder
end

local function request(folder, fileName)
  assert(io.open(folder .. "/" .. fileName, "w")):close()
end

local function isRequested(folder, fileName)
  return FileIO.fileExists(folder .. "/" .. fileName)
end

local function leaveReasonsFor(player)
  local reasons = {}
  for _, message in ipairs((ServerTesting.takeSentMessages(player))) do
    if message.type == "leaveRoom" then
      reasons[#reasons + 1] = message.content.reason
    end
  end
  return reasons
end

local function testNothingHappensWithoutARequest()
  local server = newServer()
  server.restart:update(START_TIME + 10000)
  assert(not server.restart:isUnderWay())
end

testNothingHappensWithoutARequest()

local function testAWhenIdleRequestWaitsForOpenRoomsAndThenRestartsAtOnce()
  local server, folder = newServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  request(folder, ServerRestart.WHEN_IDLE_FILE_NAME)

  server.restart:update(START_TIME)
  server.restart:update(START_TIME + ServerRestart.MAX_ROOM_WAIT_SECONDS - 2)
  assert(not server.restart:isUnderWay(), "a room between two matches is still open")
  assert(isRequested(folder, ServerRestart.WHEN_IDLE_FILE_NAME), "the request should stand until it is acted on")

  server:closeRoom(room, "")
  server.restart:update(START_TIME + ServerRestart.MAX_ROOM_WAIT_SECONDS - 1)
  assert(server.restart:isUnderWay())
  assert(not isRequested(folder, ServerRestart.WHEN_IDLE_FILE_NAME), "taking the request away is what tells the one asking")
end

testAWhenIdleRequestWaitsForOpenRoomsAndThenRestartsAtOnce()

local function testARoomThatStaysOpenIsClosedAtTheLimitAndTheServerRestarts()
  local server, folder = newServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  ServerTesting.startGame(server, room)
  local players = {room.players[1], room.players[2]}
  request(folder, ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME)

  server.restart:update(START_TIME + ServerRestart.MAX_ROOM_WAIT_SECONDS)

  assert(server.restart:isUnderWay())
  assert(not isRequested(folder, ServerRestart.WHEN_IDLE_FILE_NAME))
  for _, player in ipairs(players) do
    local reasons = leaveReasonsFor(player)
    assert(#reasons == 1 and reasons[1] == ServerRestart.MESSAGE)
  end
end

testARoomThatStaysOpenIsClosedAtTheLimitAndTheServerRestarts()

local function testCallingARestartOffStartsTheLimitAnew()
  local server, folder = newServer()
  ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  request(folder, ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME)
  os.remove(folder .. "/" .. ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME + 1)

  request(folder, ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME + ServerRestart.MAX_ROOM_WAIT_SECONDS)
  assert(not server.restart:isUnderWay())
end

testCallingARestartOffStartsTheLimitAnew()

local function testNoRoomOpensWhileARestartWaitsAndPlayersAreToldWhy()
  local server, folder = newServer()
  ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  local carol = ServerTesting.login(server, ServerTesting.players[3])
  local dave = ServerTesting.login(server, ServerTesting.players[4])
  request(folder, ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME)
  ServerTesting.clearOutgoingMessages({carol, dave})

  server:create_room(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), carol, dave)

  assert(tableUtils.length(server.rooms) == 1, "only the room from before the request stays open")
  assert(carol.state == "lobby" and dave.state == "lobby")
  for _, player in ipairs({carol, dave}) do
    local reasons = leaveReasonsFor(player)
    assert(#reasons == 1 and reasons[1] == ServerRestart.NO_ROOMS_MESSAGE)
  end
end

testNoRoomOpensWhileARestartWaitsAndPlayersAreToldWhy()

local function lastLobbyStateFor(player)
  local lobbyState
  for _, message in ipairs((ServerTesting.takeSentMessages(player))) do
    if message.type == "lobbyStateV2" then
      lobbyState = message.content
    end
  end
  return lobbyState
end

local function testTheLobbyIsToldWhenNoRoomsCanOpenAndWhenTheyCanAgain()
  local server, folder = newServer()
  ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  local carol = ServerTesting.login(server, ServerTesting.players[3])
  server:broadCastLobbyIfChanged()
  ServerTesting.clearOutgoingMessages({carol})

  request(folder, ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME)
  server:broadCastLobbyIfChanged()
  assert(assert(lastLobbyStateFor(carol)).isClosedToNewRooms)

  os.remove(folder .. "/" .. ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME + 1)
  server:broadCastLobbyIfChanged()
  assert(not assert(lastLobbyStateFor(carol)).isClosedToNewRooms, "a withdrawn request opens the server again")
end

testTheLobbyIsToldWhenNoRoomsCanOpenAndWhenTheyCanAgain()

local function testABlockedServerReportsThatNoRoomIsOpenAndWaitsToBeTold()
  local server, folder = newServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  request(folder, ServerRestart.BLOCK_ROOMS_FILE_NAME)
  server.restart:update(START_TIME)
  assert(server.restart:isBlockingRooms())
  assert(not isRequested(folder, ServerRestart.NO_ROOMS_FILE_NAME))

  server:closeRoom(room, "")
  server.restart:update(START_TIME + 1)
  assert(isRequested(folder, ServerRestart.NO_ROOMS_FILE_NAME))
  assert(not server.restart:isUnderWay(), "it restarts once the other servers on the machine are ready too")

  os.remove(folder .. "/" .. ServerRestart.BLOCK_ROOMS_FILE_NAME)
  server.restart:update(START_TIME + 2)
  assert(not server.restart:isBlockingRooms())
  assert(not isRequested(folder, ServerRestart.NO_ROOMS_FILE_NAME))
end

testABlockedServerReportsThatNoRoomIsOpenAndWaitsToBeTold()

local function testABlockedServerClosesTheRoomsStillOpenAtTheLimit()
  local server, folder = newServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  local bob = room.players[1]
  request(folder, ServerRestart.BLOCK_ROOMS_FILE_NAME)
  server.restart:update(START_TIME)

  server.restart:update(START_TIME + ServerRestart.MAX_ROOM_WAIT_SECONDS)

  assert(next(server.rooms) == nil)
  assert(isRequested(folder, ServerRestart.NO_ROOMS_FILE_NAME))
  assert(not server.restart:isUnderWay())
  local reasons = leaveReasonsFor(bob)
  assert(#reasons == 1 and reasons[1] == ServerRestart.NO_ROOMS_MESSAGE)
end

testABlockedServerClosesTheRoomsStillOpenAtTheLimit()

local function testAnEmptyFreeForAllRoomDoesNotHoldUpARestart()
  local server, folder = newServer()
  server:openFreeForAllRoom()
  request(folder, ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME)
  assert(server.restart:isUnderWay())
end

testAnEmptyFreeForAllRoomDoesNotHoldUpARestart()

local function testNobodyGetsIntoTheFreeForAllRoomWhileARestartWaits()
  local server, folder = newServer()
  local room = server:openFreeForAllRoom()
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  local alice = ServerTesting.login(server, ServerTesting.players[2])
  server:addPlayerToRoom(bob, room)
  request(folder, ServerRestart.WHEN_IDLE_FILE_NAME)
  server.restart:update(START_TIME)
  assert(not server.restart:isUnderWay(), "Bob is still in the room")
  ServerTesting.clearOutgoingMessages({bob, alice})

  server:addPlayerToRoom(alice, room)

  assert(#room.players == 1 and room.players[1] == bob and alice.state == "lobby")
  local reasons = leaveReasonsFor(alice)
  assert(#reasons == 1 and reasons[1] == ServerRestart.NO_ROOMS_MESSAGE)
  assert(#leaveReasonsFor(bob) == 0)
end

testNobodyGetsIntoTheFreeForAllRoomWhileARestartWaits()

local function testTheFreeForAllRoomIsEmptiedAtTheLimitAndOpenAgainAfterTheBlock()
  local server, folder = newServer()
  local room = server:openFreeForAllRoom()
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  server:addPlayerToRoom(bob, room)
  request(folder, ServerRestart.BLOCK_ROOMS_FILE_NAME)
  server.restart:update(START_TIME)
  ServerTesting.clearOutgoingMessages({bob})

  server.restart:update(START_TIME + ServerRestart.MAX_ROOM_WAIT_SECONDS)
  assert(isRequested(folder, ServerRestart.NO_ROOMS_FILE_NAME))
  local reasons = leaveReasonsFor(bob)
  assert(#reasons == 1 and reasons[1] == ServerRestart.NO_ROOMS_MESSAGE)

  os.remove(folder .. "/" .. ServerRestart.BLOCK_ROOMS_FILE_NAME)
  server.restart:update(START_TIME + ServerRestart.MAX_ROOM_WAIT_SECONDS + 1)
  server:addPlayerToRoom(bob, room)
  assert(server.rooms[room.roomNumber] == room and room.players[1] == bob)
end

testTheFreeForAllRoomIsEmptiedAtTheLimitAndOpenAgainAfterTheBlock()

local function testRequestsFromBeforeTheServerStartedAreForgotten()
  local server, folder = newServer()
  for _, fileName in ipairs({ServerRestart.WHEN_IDLE_FILE_NAME, ServerRestart.NOW_FILE_NAME, ServerRestart.BLOCK_ROOMS_FILE_NAME}) do
    request(folder, fileName)
  end
  server.restart = ServerRestart(server, folder)
  server.restart:update(START_TIME)
  assert(not server.restart:isUnderWay(), "the server has just restarted")
  assert(not server.restart:isBlockingRooms())
end

testRequestsFromBeforeTheServerStartedAreForgotten()

local function testANowRequestEndsTheMatchAndTellsPlayersAndSpectatorsWhy()
  local server, folder = newServer()
  local room = ServerTesting.setupRoom(server, ServerTesting.players[1], ServerTesting.players[2])
  local spectator = ServerTesting.login(server, ServerTesting.players[3])
  ServerTesting.addSpectator(server, room, spectator)
  ServerTesting.startGame(server, room)
  local people = {room.players[1], room.players[2], spectator}
  request(folder, ServerRestart.NOW_FILE_NAME)

  server.restart:update(START_TIME + 1)

  assert(server.restart:isUnderWay())
  assert(not isRequested(folder, ServerRestart.NOW_FILE_NAME))
  for _, person in ipairs(people) do
    local reasons = leaveReasonsFor(person)
    assert(#reasons == 1 and reasons[1] == ServerRestart.MESSAGE, person.name .. " should be told why the room closed")
  end
end

testANowRequestEndsTheMatchAndTellsPlayersAndSpectatorsWhy()

local function testPlayersAreDisconnectedOnceTheyHadTimeToReadAndLoginsAreDeniedWithTheReason()
  local server, folder = newServer()
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  request(folder, ServerRestart.NOW_FILE_NAME)

  server.restart:update(START_TIME)
  assert(server.connectionToPlayer[bob.connection], "a close right after the message can drop the message")
  server.restart:update(START_TIME + ServerRestart.DISCONNECT_DELAY_SECONDS)
  assert(not server.connectionToPlayer[bob.connection])

  local connection = MockConnection()
  ServerTesting.players[1].connection = connection
  server:addConnection(connection)
  local login = ClientProtocol.requestLogin("1", "Bob", 10, "controller", "pacci", nil, nil, nil, nil, true, "with my name", nil)
  ServerTesting.receiveMessage(ServerTesting.players[1], login.messageText)
  server:update()

  local answer = ServerTesting.takeSentMessages(ServerTesting.players[1])[1]
  assert(answer.type == "loginResponse")
  assert(not answer.content.approved)
  assert(answer.content.reason == ServerRestart.MESSAGE)
  assert(answer.content.isServerRestarting, "this is what has clients log in again by themselves")
  assert(not server.connectionToPlayer[connection])
end

testPlayersAreDisconnectedOnceTheyHadTimeToReadAndLoginsAreDeniedWithTheReason()

local function testNoRoomOpensOnceTheRestartIsUnderWay()
  local server, folder = newServer()
  local bob = ServerTesting.login(server, ServerTesting.players[1])
  local alice = ServerTesting.login(server, ServerTesting.players[2])
  request(folder, ServerRestart.NOW_FILE_NAME)
  server.restart:update(START_TIME)

  ServerTesting.setupRoom(server, bob, alice, true)

  assert(next(server.rooms) == nil)
end

testNoRoomOpensOnceTheRestartIsUnderWay()

local function testTheServerExitsOnceItsPlayersWereTold()
  local server, folder = newServer()
  request(folder, ServerRestart.NOW_FILE_NAME)
  server.restart:update(START_TIME)
  server.restart:update(START_TIME + ServerRestart.EXIT_DELAY_SECONDS - 1)
  assert(not server.restart:shouldExit())
  server.restart:update(START_TIME + ServerRestart.EXIT_DELAY_SECONDS)
  assert(server.restart:shouldExit())
end

testTheServerExitsOnceItsPlayersWereTold()
