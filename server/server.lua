-- socket is bundled with love so the client requires love's socket
-- and the server requires the socket from common/lib
---@diagnostic disable-next-line: different-requires
local socket = require("common.lib.socket")
local logger = require("common.lib.logger")
local class = require("common.lib.class")
local ServerProtocol = require("common.network.ServerProtocol")
local NetworkProtocol = require("common.network.NetworkProtocol")
json = require("common.lib.dkjson")
require("common.lib.mathExtensions")
require("common.lib.util")
require("common.lib.timezones")
require("common.lib.csprng")
require("server.stridx")
require("server.server_globals")
local Connection = require("server.Connection")
local Leaderboard = require("server.Leaderboard")
local Playerbase = require("server.PlayerBase")
local Room = require("server.Room")
local Boosts = require("server.Boosts")
local LeagueHealthLevelRule = require("server.LeagueHealthLevelRule")
local CountdownMatchStartRule = require("server.CountdownMatchStartRule")
local ClientMessages = require("server.ClientMessages")
local utf8 = require("common.lib.utf8Additions")
local tableUtils = require("common.lib.tableUtils")
local Player = require("server.Player")
local util = require("common.lib.util")
local FileIO = require("server.FileIO")
local ServerRestart = require("server.ServerRestart")
local GameModes = require("common.data.GameModes")
local OnlinePlayer = require("common.data.OnlinePlayer")
local playerName = require("common.lib.playerName")

local pairs = pairs
local ipairs = ipairs
local time = os.time

---@alias privateUserId string

-- Represents the full server object.
-- Currently we are transitioning variables into this, but to start we will use this to define API
---@class Server
---@field socket TcpSocket the master socket for accepting incoming client connections
---@field database ServerDB the database object
---@field connectionNumberIndex integer GLOBAL counter of the next available connection index
---@field roomNumberIndex integer the next available room number
---@field rooms table<roomNumber, Room>
---@field clock fun(): number the current time in seconds, more precise than time()
---@field proposals table<PublicPlayerID, table<PublicPlayerID, table<GameModeID, boolean>>> mapping of player name to a mapping of the players they have challenged for each game mode
---@field connections Connection[] mapping of connection number to connection
---@field socketToConnectionIndex table<TcpSocket, integer> mapping of sockets to their unique connectionNumberIndex
---@field connectionToPlayer table<Connection, ServerPlayer> Mapping of connections to the player they send for
---@field publicIdToPlayer table<PublicPlayerID, ServerPlayer> Mapping of publicId to the logged in ServerPlayer
---@field playerToRoom table<ServerPlayer, Room>
---@field spectatorToRoom table<ServerPlayer, Room>
---@field nameToPlayer table<string, ServerPlayer>
---@field lastProcessTime integer
---@field lastPingBroadcastTime integer
---@field lastFlushTime integer timestamp for when logs were last flushed to file
---@field lobbyChanged boolean if new lobby data should be sent out on the next loop
---@field playerbase table
---@field leaderboard Leaderboard
---@field persistence Persistence
---@field _shuttingDown boolean
---@field restart ServerRestart
---@field errorReportDirectory string the folder error report files are written to
---@field errorReportWindowsByAddress table<string, {startTime: integer, reportCount: integer}> each reporting address's current window and how many reports it sent in it
---@field bugReportWindow {startTime: integer, storedBytes: integer, loggedFull: boolean?} the current window of bug reports from every address and the bytes of them stored in it
local Server = class(
---@param self Server
---@param databaseParam ServerDB
  function(self, databaseParam, persistence)
    self.connectionNumberIndex = 1
    self.roomNumberIndex = 1
    self.rooms = {}
    self.proposals = {}
    self.connections = {}
    self.socketToConnectionIndex = {}
    self.connectionToPlayer = {}
    self.publicIdToPlayer = {}
    self.playerToRoom = {}
    self.spectatorToRoom = {}
    self.nameToPlayer = {}
    assert(databaseParam ~= nil)
    self.database = databaseParam
    self.persistence = persistence
    self.lastProcessTime = time()
    self.lastFlushTime = self.lastProcessTime
    self.lastPingBroadcastTime = self.lastProcessTime
    self.lobbyChanged = false
    self.clock = socket.gettime
    self._shuttingDown = false
    self.restart = ServerRestart(self, ".")
    self.errorReportDirectory = "reports"
    self.errorReportWindowsByAddress = {}
    self.bugReportWindow = {startTime = self.lastProcessTime, storedBytes = 0}

    initialize_mt_generator(self.persistence.getCsprngSeed())
    seed_from_mt(extract_mt())
    logger.debug("COMPRESS_REPLAYS_ENABLED: " .. (COMPRESS_REPLAYS_ENABLED and "true" or "false"))
    logger.debug("initialized!")
  end
)

-- How many error reports one address may send per window; a client stuck crashing in a loop sends dozens a second
Server.ERROR_REPORTS_PER_ADDRESS_PER_WINDOW = 10
Server.ERROR_REPORT_WINDOW_SECONDS = 60 * 60
Server.BUG_REPORT_BYTES_PER_WINDOW = 100 * 1000 * 1000
Server.BUG_REPORT_BYTES_PER_PLAYER = 200 * 1000 * 1000
Server.LOGGED_MESSAGE_MAXIMUM_BYTES = 1000
Server.MAX_SECONDS_TO_WAIT_FOR_MESSAGES = 1
Server.FREE_FOR_ALL_PLAYERS_PER_MATCH = 20

function Server:start()
  logger.info("Starting up server with port: " .. (SERVER_PORT or 49569))
  local s = socket.bind("*", SERVER_PORT or 49569)
  if s then
    self.socket = s
  else
    error("Failed to create server socket. Check if there are any other instances blocking the port")
  end
  self.socket:settimeout(0)

  logger.debug(os.time())
end

function Server:stop()
  self._shuttingDown = true
  self.socket:close()
  self.socket = nil
end

---@param filePath string
---@param playerData table<privateUserId, string>?
function Server:initializePlayerData(filePath, playerData)
  if not self.playerbase then
    self.persistence.setPlayerIdsPath(filePath)
    if not playerData then
      playerData = self.persistence.getPlayerData()
    else
    end

    -- we don't want to design the API for persistence around the fact that we always need the entire playerData to write to disk
    -- so hand it a reference so the design can be more atomic
    self.persistence.setPlayerDataRef(playerData)

    self.playerbase = Playerbase(playerData, self.persistence)
  else
    logger.warn("Tried to load player data when the server already had player data loaded!\n" .. debug.traceback())
  end
end

---@param gameMode GameMode
---@param filePath string
---@param data table?
function Server:initializeLeaderboard(gameMode, filePath, data)
  if not self.leaderboard then
    self.persistence.setLeaderboardPath(filePath)
    self.leaderboard = Leaderboard(gameMode, self.persistence)
    if not data then
      data = self.persistence.getLeaderboardData()
    else
    end
    if data then
      self.leaderboard:importData(data)
    end
    if self.playerbase then
      self.leaderboard:assignPublicIds(self.playerbase.privateIdToPublicId)
    end

    self.persistence.persistLeaderboard(self.leaderboard)
    logger.debug("leaderboard report: " .. json.encode(self.leaderboard:get_report(self)))
  else
    logger.warn("Tried to load leaderboard data when the server already had its leaderboard loaded!\n" .. debug.traceback())
  end
end

function Server:importDatabase()
  local usedNames = {}
  local cleanedPlayerData = {}
  for key, value in pairs(self.playerbase.players) do
    local name = value
    while usedNames[name] ~= nil do
      name = name .. math.random(1, 9999)
    end
    cleanedPlayerData[key] = value
    usedNames[name] = true
  end

  self.database:beginTransaction() -- this stops the database from attempting to commit every statement individually 
  logger.info("Importing leaderboard.csv to database")
  for k, v in pairs(cleanedPlayerData) do
    local rating = 0
    if self.leaderboard.players[k] then
      rating = self.leaderboard.players[k].rating
    end
    self.database:insertNewPlayer(k, v)
    self.database:insertPlayerELOChange(k, rating, 0)
  end

  local gameMatches = FileIO.readCsvFile("GameResults.csv")
  if gameMatches then
    logger.info("Importing GameResults.csv to database")
    for row, result in ipairs(gameMatches) do
      local parsedPlayer1ID = tostring(result[1])
      local parsedPlayer2ID = tostring(result[2])
      local parsedOutcome = tonumber(result[3])
      local parsedRanked = tonumber(result[4])
      if parsedPlayer1ID and parsedPlayer2ID and parsedOutcome and parsedRanked then
        local player1Won = parsedOutcome == 1
        local ranked = parsedRanked == 1
        local gameID = self.database:insertGame(ranked)
        assert(gameID)
        if player1Won then
          self.database:insertPlayerGameResult(parsedPlayer1ID, gameID, nil,  1)
          self.database:insertPlayerGameResult(parsedPlayer2ID, gameID, nil,  2)
        else
          self.database:insertPlayerGameResult(parsedPlayer2ID, gameID, nil,  1)
          self.database:insertPlayerGameResult(parsedPlayer1ID, gameID, nil,  2)
        end
      else
        logger.warn("Skipping malformed GameResults.csv row " .. row)
      end
    end
  end
  self.database:commitTransaction()
end

function Server:setLobbyChanged()
  self.lobbyChanged = true
end

---@alias LobbyPlayerV2 { publicId: PublicPlayerID, name: string, state: string, ratings: table<GameModeID, number?>, roomNumber: roomNumber?, player: OnlinePlayerMessage }
---@alias LobbyRoomV2 { roomNumber: roomNumber, state: string, gameModeId: GameModeID, players: PublicPlayerID[], spectators: PublicPlayerID[], wins: integer[], gameStartTime: osdateparam? }
---@alias LobbyStateV2 { players: table<PublicPlayerID, LobbyPlayerV2>, rooms: table<roomNumber, LobbyRoomV2>, isClosedToNewRooms: boolean }

---@return LobbyStateV2
function Server:lobbyStateV2()
  local players = {}
  local rooms = {}

  for publicId, player in pairs(self.publicIdToPlayer) do
    local modeRatings = {}
    if self.leaderboard then
      modeRatings = self.leaderboard:getModeRatings(player.userId)
    end
    local ratings = {}
    for gameModeId, modeRating in pairs(modeRatings) do
      ratings[gameModeId] = modeRating.rating
    end
    players[publicId] = {
      publicId = publicId,
      name = player.name,
      state = player.state,
      ratings = ratings,
      player = OnlinePlayer(publicId, player.name, modeRatings):toMessage(),
    }
  end

  for _, room in pairs(self.rooms) do
    local lobbyRoom = {
      roomNumber = room.roomNumber,
      state = room:getState(),
      gameModeId = GameModes.nameToGameModeId[room.gameMode.name],
      players = {},
      spectators = {},
      wins = {},
    }

    local game = room.game
    if game then
      lobbyRoom.gameStartTime = os.date("*t", to_UTC(game.creationTime))
    end

    for i, player in ipairs(room.players) do
      players[player.publicPlayerID].roomNumber = room.roomNumber
      lobbyRoom.players[i] = player.publicPlayerID
      lobbyRoom.wins[i] = room.win_counts[i]
    end

    for i, spectator in ipairs(room.spectators) do
      players[spectator.publicPlayerID].roomNumber = room.roomNumber
      lobbyRoom.spectators[i] = spectator.publicPlayerID
    end

    rooms[lobbyRoom.roomNumber] = lobbyRoom
  end

  return { players = players, rooms = rooms, isClosedToNewRooms = self.restart:isBlockingRooms() }
end

---@param sender ServerPlayer
---@param receiver ServerPlayer
---@param gameModeId GameModeID
---@param challengeActive boolean
function Server:processChallengeUpdate(sender, receiver, gameModeId, challengeActive)
  if sender and sender.state == "lobby" and receiver and receiver.state == "lobby" then
    logger.debug(string.format("%s challenges %s to a game of %s", sender.name, receiver.name, gameModeId))
    local previouslyProposedGameModes = self.proposals[receiver.publicPlayerID] and self.proposals[receiver.publicPlayerID][sender.publicPlayerID]
    if previouslyProposedGameModes and previouslyProposedGameModes[gameModeId] then
      self:create_room(GameModes.getPreset(gameModeId), sender, receiver)
    else
      self:updateChallenge(sender, receiver, gameModeId, challengeActive)
      receiver:sendJson(ServerProtocol.sendChallengeUpdate(sender, receiver, gameModeId, challengeActive))
    end
  else
    -- this message won't be handled because one of the parties is no longer in lobby
    -- related things would be handled in the state change / logout
  end
end

---@param sender ServerPlayer
---@param receiver ServerPlayer
---@param gameModeId GameModeID
---@param challengeActive boolean
function Server:updateChallenge(sender, receiver, gameModeId, challengeActive)
  local senderChallenges = self.proposals[sender.publicPlayerID] or {}
  senderChallenges[receiver.publicPlayerID] = senderChallenges[receiver.publicPlayerID] or {}
  senderChallenges[receiver.publicPlayerID][gameModeId] = challengeActive
  
  self.proposals[sender.publicPlayerID] = senderChallenges
end

---@param player ServerPlayer
function Server:clearProposals(player)
  self.proposals[player.publicPlayerID] = {}
  for _, challenges in pairs(self.proposals) do
    if challenges[player.publicPlayerID] then
      challenges[player.publicPlayerID] = nil
    end
  end
end

-- Opens a room for the players. While a restart keeps new rooms from opening it closes again at once, as the reason a room
-- closed is the only thing released clients show a player in the lobby.
---@param gameMode GameMode
---@param ... ServerPlayer
function Server:create_room(gameMode, ...)
  self:setLobbyChanged()
  local players = {...}
  local leaderboard
  if self.leaderboard and tableUtils.deep_content_equal(gameMode, self.leaderboard.gameMode) then
    leaderboard = self.leaderboard
  end

  if #players > 1 then
    -- no delay is enabled only to reduce the chances of hitting rollback and rollback only exists in multiplayer
    for _, player in ipairs(players) do
---@diagnostic disable-next-line: invisible
      player.connection:enableNoDelay(true)
    end
  end

  local newRoom = Room(self.roomNumberIndex, players, gameMode, leaderboard, self.clock)
  self:addRoom(newRoom)
  for _, player in ipairs(players) do
    self:clearProposals(player)
    self.playerToRoom[player] = newRoom
  end
  if self.restart:isBlockingRooms() then
    self:closeRoom(newRoom, ServerRestart.NO_ROOMS_MESSAGE)
  end
end

-- Follows the matches of the room, which took the next free room number
---@param room Room
function Server:addRoom(room)
  room:connectSignal("matchStart", self, self.setLobbyChanged)
  room:connectSignal("matchEnd", self, self.processGameEnd)
  room:connectSignal("pauseToggled", self, self.setLobbyChanged)
  self.roomNumberIndex = self.roomNumberIndex + 1
  self.rooms[room.roomNumber] = room
  self:setLobbyChanged()
end

-- Opens a free for all room, which stays open as long as the server runs
---@param playersPerMatch integer? how many play at once at most
---@param hasBoosts boolean? whether boosts make up for how strong players are, true if nil
---@return Room
function Server:openFreeForAllRoom(playersPerMatch, hasBoosts)
  local maxPlayers = playersPerMatch or self.FREE_FOR_ALL_PLAYERS_PER_MATCH
  local boosts
  if hasBoosts ~= false then
    boosts = Boosts(self.persistence)
  end
  local room = Room(self.roomNumberIndex, {}, GameModes.createFreeForAll(maxPlayers), nil, self.clock, {
    name = "Free for all",
    matchStartRule = CountdownMatchStartRule(maxPlayers, self.clock),
    levelRule = LeagueHealthLevelRule(self.leaderboard, boosts),
    hasTaunts = false,
  })
  self:addRoom(room)
  return room
end

-- Puts the player in the open room, withdrawing the challenges they sent and got. While a restart keeps new rooms from opening
-- they are taken out again at once, which tells them why.
---@param player ServerPlayer
---@param room Room
function Server:addPlayerToRoom(player, room)
  self:clearProposals(player)
  ---@diagnostic disable-next-line: invisible
  player.connection:enableNoDelay(true)
  self.playerToRoom[player] = room
  room:addPlayer(player)
  self:setLobbyChanged()
  if self.restart:isBlockingRooms() then
    self:removePlayerFromRoom(player, room, ServerRestart.NO_ROOMS_MESSAGE)
  end
end

-- Takes the player out of the open room, back to the lobby
---@param player ServerPlayer
---@param room Room
---@param reason string? what the player who leaves is told
function Server:removePlayerFromRoom(player, room, reason)
  ---@diagnostic disable-next-line: invisible
  player.connection:enableNoDelay(false)
  self.playerToRoom[player] = nil
  room:removePlayer(player, reason)
  self:setLobbyChanged()
end

-- Takes everyone out of the open room, which ends its match
---@param room Room
---@param reason string what the players are told
function Server:removeEveryoneFromRoom(room, reason)
  for i = #room.players, 1, -1 do
    self:removePlayerFromRoom(room.players[i], room, reason)
  end
end

---@param room Room
function Server:closeRoom(room, reason)
  for _, player in ipairs(room.players) do
    self.playerToRoom[player] = nil
    ---@diagnostic disable-next-line: invisible
    player.connection:enableNoDelay(false)
  end

  for _, player in ipairs(room.spectators) do
    self.spectatorToRoom[player] = nil
  end

  if self.rooms[room.roomNumber] then
    self.rooms[room.roomNumber] = nil
  end

  room:close(reason)
  self:setLobbyChanged()
end

---@param name string
---@return privateUserId?
function Server:createNewUser(name)
  local user_id = nil
  while not user_id or self.playerbase.players[user_id] do
    user_id = self:generate_new_user_id()
  end
  if self.playerbase:addPlayer(user_id, name) then
    return user_id
  end
end

function Server:changeUsername(privateUserID, username)
  self.playerbase:updatePlayer(privateUserID, username)
  if self.leaderboard.players[privateUserID] then
    self.leaderboard.players[privateUserID].user_name = username
  end
end

---@return privateUserId new_user_id
function Server:generate_new_user_id()
  local new_user_id = cs_random()
  local result = tostring(new_user_id)
  assert(result)
  return result
end

-- Checks if a logging in player is banned based off their IP.
---@param ip string
---@return DB_Ban?
function Server:getBanByIP(ip)
  return self.database:getBanByIP(ip)
end

---@param ip string
---@param reason string
---@param completionTime integer
---@return DB_Ban?
function Server:insertBan(ip, reason, completionTime)
  return self.database:insertBan(ip, reason, completionTime)
end

function Server:update()

  if not self._shuttingDown then
    self:acceptNewConnections()
  end

  self:updateConnections()
  self:processMessages()
  self:updateRooms()

  -- Only check once a second to avoid over checking
  -- (we are relying on time() returning a number rounded to the second)
  local currentTime = time()
  if currentTime ~= self.lastProcessTime then
    self:flushLogs(currentTime)
    self.lastProcessTime = currentTime
    self.restart:update(currentTime)
    if currentTime - self.lastPingBroadcastTime >= Connection.PING_INTERVAL then
      self:broadcastPings()
      self.lastPingBroadcastTime = currentTime
    end
  end

  self:broadCastLobbyIfChanged()
end

-- Accept any new connections to the server
function Server:acceptNewConnections()
  local newConnectionSocket = self.socket:accept()
  if newConnectionSocket then
    newConnectionSocket:settimeout(0)
    logger.debug("Accepted connection " .. self.connectionNumberIndex)
    local connection = Connection(newConnectionSocket, self.connectionNumberIndex, socket.gettime)
    self.socketToConnectionIndex[newConnectionSocket] = self.connectionNumberIndex
    self:addConnection(connection)
  end
end

function Server:addConnection(connection)
  self.connections[self.connectionNumberIndex] = connection
  self.connectionNumberIndex = self.connectionNumberIndex + 1
end

-- Returns how long the server may wait for messages before the first room has something to do
---@return number
function Server:getSecondsToWaitForMessages()
  local now = self.clock()
  local seconds = self.MAX_SECONDS_TO_WAIT_FOR_MESSAGES
  for _, room in pairs(self.rooms) do
    seconds = math.min(seconds, room:getNextUpdateTime() - now)
  end
  return math.max(0, seconds)
end

-- Process any data on all active connections
function Server:updateConnections()
  local socketsToRead = {self.socket}
  -- Make a list of all the sockets we want to send messages to
  -- the server socket cannot "send" in the traditional sense, only accept incoming connections (which is in the read domain) so it is not added here
  local socketsToSend = {}
  for _, v in pairs(self.connections) do
    if v.outgoingMessageQueue:len() > 0 then
      -- socket.select(_, socketsToSend) only checks if at least one socket in the table is generally ready to send even if there is no data to be sent
      -- predictably that is immediately true for most client sockets most of the time
      -- so only check for sockets we actually have something to send for because sockets ready for sending will make the select return instantly
      --  causing us to loop very busily even though there is possibly nothing to do
      socketsToSend[#socketsToSend+1] = v.socket
    end
    -- whereas for read, we can check for all of them because they will only make select return if there is actually something to read
    socketsToRead[#socketsToRead + 1] = v.socket
  end

  -- Wait to see if there is any socket to read / write on
  -- the waiting time is only until at least one socket has data to read or a socket we want to send data on is ready so it's not actually stalling unless there is no data anyway
  socketsToRead, socketsToSend = socket.select(socketsToRead, socketsToSend, self:getSecondsToWaitForMessages())

  for _, connection in pairs(self.connections) do
    local canRead = not not socketsToRead[connection.socket]
    local canSend = not not socketsToSend[connection.socket]
    local success = connection:update(self.lastProcessTime, canRead, canSend)
    if not success then
      local player = self.connectionToPlayer[connection]
      local reason = "disconnect"
      if player then
        reason = player.name .. "'s connection failed"
      end
      self:closeConnection(connection, reason)
    end
  end
end

local function error_printer(msg, layer)
	logger.error((debug.traceback("Error: " .. tostring(msg), 1+(layer or 1)):gsub("\n[^\n]+$", "")))
end

local function handleError(msg)
  msg = tostring(msg)

	error_printer(msg, 2)

  local trace = debug.traceback()
  ---@type any
  local sanitizedMsgTable = {}
	for char in msg:gmatch(utf8.charpattern) do
		table.insert(sanitizedMsgTable, char)
	end
	local sanitizedmsg = table.concat(sanitizedMsgTable)

	local err = {}

	table.insert(err, "Error\n")
	table.insert(err, sanitizedmsg)

	if #sanitizedmsg ~= #msg then
		table.insert(err, "Invalid UTF-8 string in error message.")
	end

	table.insert(err, "\n")

	for l in trace:gmatch("(.-)\n") do
		if not l:match("boot.lua") then
			l = l:gsub("stack traceback:", "Traceback\n")
			table.insert(err, l)
		end
	end

	local p = table.concat(err, "\n")

	p = p:gsub("\t", "")
	p = p:gsub("%[string \"(.-)\"%]", "%1")

  logger.error(p)
end

-- Updates the rooms that have something to do now. An error in a room's match ends that match instead of the server.
function Server:updateRooms()
  local now = self.clock()
  for _, room in pairs(self.rooms) do
    if now >= room:getNextUpdateTime() then
      if not xpcall(function() room:update() end, handleError) then
        room:dropMatch()
      end
    end
  end
end

-- Hands a player's inputs to the match of their room. An error there ends that match instead of the server.
---@param inputQueue Queue
---@param player ServerPlayer
function Server:processInputs(inputQueue, player)
  local room = self.playerToRoom[player]
  local game = room and room.game
  if not game then
    return
  end
  local wasSuccessful = xpcall(function()
    for i = inputQueue.first, inputQueue.last do
      game:receiveInput(player, inputQueue[i])
    end
  end, handleError)
  if not wasSuccessful then
    room:dropMatch()
  end
end

function Server:processMessages()
  for index, connection in pairs(self.connections) do
    if connection.incomingInputQueue.last ~= -1 then
      local q = connection.incomingInputQueue
      local player = self.connectionToPlayer[connection]
      if player then
        self:processInputs(q, player)
      end
      q:shallowClear()
    end

    if connection.incomingMessageQueue.last ~= -1 then
      local q = connection.incomingMessageQueue
      local player = self.connectionToPlayer[connection]
      for i = q.first, q.last do
        local status, continue = xpcall(function() return self:processMessage(q[i], connection) end, handleError)
        if status then
          if not continue then
            break
          end
        else
          if player then
            logger.error("Incoming message from " .. (player.name or connection.index) .. " in state " .. (player.state or "unknown") .. " caused an error." .. "\nJ-Message:\n" .. ClientMessages.hidePrivateIds(q[i]):sub(1, self.LOGGED_MESSAGE_MAXIMUM_BYTES))
            local room = self.playerToRoom[player]
            if room then
              logger.error("Room state during error:\n" .. room:toString())
            end
          else
            logger.error("Incoming message from " .. connection.index .. " caused an error." .. "\nJ-Message:\n" .. ClientMessages.hidePrivateIds(q[i]):sub(1, self.LOGGED_MESSAGE_MAXIMUM_BYTES))
          end
        end
      end
      q:clear()
    end
  end
end

---@param connection Connection
---@return boolean? # if messages from this connection should continue to get processed
function Server:processMessage(message, connection)
  if connection.closesOnceSent then
    return false
  end
  message = json.decode(message)
  message = ClientMessages.sanitizeMessage(message)

  if message.error_report then -- Error report is checked for first so that a full login is not required
    self:handleErrorReport(message.error_report, connection.socket:getpeername())
    -- After sending the error report, the client will throw the error, so end the connection.
    local player = self.connectionToPlayer[connection]
    if player then
      self:closeConnection(connection, player.name ..  " crashed")
    else
      self:closeConnection(connection)
    end
    return false
  elseif message.bug_report then
    local saved = self:handleBugReport(message.bug_report, connection.socket:getpeername())
    connection:sendJson(ServerProtocol.sendBugReportResult(saved))
    connection.closesOnceSent = true
    return false
  elseif self.restart:isUnderWay() then
    if message.login_request then
      connection:sendJson(ServerProtocol.denyLogin(ServerRestart.MESSAGE, nil, nil, true))
    end
    return false
  elseif not connection.loggedIn then
    if message.login_request then
      local IP_logging_in, port = connection.socket:getpeername()
      if not IP_logging_in or not port then
        self:closeConnection(connection, "disconnected while logging in")
        return false
      elseif self:login(connection, message.user_id, message.name, IP_logging_in, port, message.engine_version, message) then
        return true
      else
        return false
      end
    else
      self:closeConnection(connection, "login while logged in")
      return false
    end
  else
    local player = self.connectionToPlayer[connection]
    local room = self.playerToRoom[player]
    if message.logout then
      self:closeConnection(connection, player.name .. " logged out")
      return false
    elseif player.state == "lobby" and message.challengeUpdate then
      local receiver = self.publicIdToPlayer[message.challengeUpdate.receiverId]
      if message.challengeUpdate.senderId == player.publicPlayerID and receiver then
        self:processChallengeUpdate(player, receiver, message.challengeUpdate.gameModeId, message.challengeUpdate.challengeActive)
        return true
      end
    elseif player.state == "lobby" and message.roomRequest then
      self:create_room(message.gameMode, player)
      return true
    elseif message.leaderboard_request then
      connection:sendJson(ServerProtocol.sendLeaderboard(self.leaderboard:get_report(self, player.userId),
                                                         self.leaderboard:getRankedPlayers(self)))
      return true
    elseif message.spectate_request then
      self:handleSpectateRequest(message, player)
      return true
    elseif message.playerSettings then
      -- Note this also starts the game if everything is ready from both players character select settings
      player:updateSettings(message.playerSettings)
      return true
    elseif message.matchMessage then
      local game = room and room.game
      if game then
        game:processMessage(message.matchMessage, player)
      end
      return true
    elseif room and room.hasTaunts and player.state == "playing" and message.taunt then
      room:handleTaunt(message, player)
      return true
    elseif room and message.matchAbort then
      room:handleGameAbort(player)
      return true
    elseif room and message.leave_room then
      self:handleLeaveRoom(player, player.name .. " left")
      return true
    elseif (player.state == "playing" or player.state == "paused") and message.type == "pauseToggle" then
      self.rooms[message.roomNumber]:togglePause(player, message.paused)
      return true
    elseif (player.state == "spectating") and message.leave_room then
      local watchedRoom = self.spectatorToRoom[player]
      self.spectatorToRoom[player] = nil
      if watchedRoom and watchedRoom:remove_spectator(player) then
        self:setLobbyChanged()
        return true
      end
    elseif message.unknown then
      self:closeConnection(connection)
      return false
    end
  end
  return false
end

-- Writes the error report to a file, unless its address has already sent its limit of reports for this window
---@param errorReport table
---@param ipAddress string? the address the report came from
function Server:handleErrorReport(errorReport, ipAddress)
  if not self:acceptsErrorReportFrom(ipAddress or "unknown address") then
    return
  end
  logger.warn("Received an error report.")
  if not FileIO.write_error_report(errorReport, self.errorReportDirectory, time()) then
    logger.error("The error report was either too large or had an I/O failure when attempting to write the file.")
  end
end

-- Writes the bug report to a file next to the error reports, unless its address has already sent its limit of reports
-- for this window, which bug reports and error reports share, every address together has stored their limit of bytes, or the
-- player has stored theirs
---@param bugReport table
---@param ipAddress string? the address the report came from
---@return boolean # if the report was written
function Server:handleBugReport(bugReport, ipAddress)
  if type(bugReport) ~= "table" or not self:acceptsErrorReportFrom(ipAddress or "unknown address") or not self:hasRoomForBugReports()
     or not self:hasRoomForBugReportFrom(bugReport.name) then
    return false
  end
  logger.warn("Received a bug report.")
  local written, writtenBytes = FileIO.writeBugReport(bugReport, self.errorReportDirectory, time())
  if not written then
    logger.error("The bug report was either too large, malformed or had an I/O failure when attempting to write the file.")
    return false
  end
  self.bugReportWindow.storedBytes = self.bugReportWindow.storedBytes + writtenBytes
  return true
end

-- Whether every address together has stored fewer bytes of bug reports than their limit in this window, logging once
-- when they reach it
---@return boolean
function Server:hasRoomForBugReports()
  local now = time()
  local window = self.bugReportWindow
  if now - window.startTime >= self.ERROR_REPORT_WINDOW_SECONDS then
    window = {startTime = now, storedBytes = 0}
    self.bugReportWindow = window
  end
  if window.storedBytes < self.BUG_REPORT_BYTES_PER_WINDOW then
    return true
  end
  if not window.loggedFull then
    window.loggedFull = true
    logger.warn("Dropping bug reports for the rest of the " .. self.ERROR_REPORT_WINDOW_SECONDS .. " second window: " .. window.storedBytes .. " bytes of them were stored")
  end
  return false
end

-- Whether the largest bug report still fits in the bytes that may be stored under the player's name
---@param name any the name the report has, as the client sent it
---@return boolean
function Server:hasRoomForBugReportFrom(name)
  local storedBytes = FileIO.getStoredBugReportBytes(name, self.errorReportDirectory)
  if storedBytes + FileIO.BUG_REPORT_MAXIMUM_BYTES <= self.BUG_REPORT_BYTES_PER_PLAYER then
    return true
  end
  logger.warn("Dropping a bug report from " .. FileIO.errorReportFileNameField(name, "Unknown") .. ": " .. storedBytes .. " bytes of their bug reports are stored")
  return false
end

-- Counts a report from ipAddress against its window, logging once when the address goes over the limit
---@param ipAddress string
---@return boolean # if the report is within the address's limit
function Server:acceptsErrorReportFrom(ipAddress)
  local now = time()
  local window = self.errorReportWindowsByAddress[ipAddress]
  if not window or now - window.startTime >= self.ERROR_REPORT_WINDOW_SECONDS then
    window = {startTime = now, reportCount = 0}
    self.errorReportWindowsByAddress[ipAddress] = window
  end
  window.reportCount = window.reportCount + 1
  if window.reportCount == self.ERROR_REPORTS_PER_ADDRESS_PER_WINDOW + 1 then
    logger.warn("Dropping error reports from " .. ipAddress .. " for the rest of its " .. self.ERROR_REPORT_WINDOW_SECONDS .. " second window: it sent more than " .. self.ERROR_REPORTS_PER_ADDRESS_PER_WINDOW)
  end
  return window.reportCount <= self.ERROR_REPORTS_PER_ADDRESS_PER_WINDOW
end

-- Flush the log so we can see new info periodically. The default caches for huge amounts of time.
function Server:flushLogs(currentTime)
  if currentTime - self.lastFlushTime > 60 then
    pcall(
      function()
        io.stdout:flush()
      end
    )
    self.lastFlushTime = currentTime
  end
end

-- Tells each player whose client understands ping updates the current and average ping of every player online,
-- except players in a match, where nothing shows pings
function Server:broadcastPings()
  local players = {}
  for _, player in pairs(self.publicIdToPlayer) do
    players[#players + 1] = player
  end
  table.sort(players, function(a, b)
    return a.publicPlayerID < b.publicPlayerID
  end)
  local update = ServerProtocol.pingUpdate(players)
  local encoded = NetworkProtocol.markedMessageForTypeAndBody(update.messageType.prefix, json.encode(update.messageText))

  for _, player in ipairs(players) do
    if player.understandsPingUpdates and player.state ~= "playing" then
      player:send(encoded)
    end
  end
end

function Server:broadCastLobbyIfChanged()
  if self.lobbyChanged then
    local lobbyStateV2 = self:lobbyStateV2()
    local messageV2 = ServerProtocol.lobbyStateV2(lobbyStateV2.players, lobbyStateV2.rooms, lobbyStateV2.isClosedToNewRooms)
    for _, connection in pairs(self.connections) do
      local player = self.connectionToPlayer[connection]
      if player and player.state == "lobby" then
        connection:sendJson(messageV2)
      end
    end
    self.lobbyChanged = false
  end
end

---@param connection Connection
---@param userId privateUserId?
---@param name string
---@param ipAddress string
---@param port integer
---@param engineVersion string
---@param loginMessage ServerIncomingLoginMessage
---@return boolean # whether the login was successful
function Server:login(connection, userId, name, ipAddress, port, engineVersion, loginMessage)
  local message = {}

  logger.debug("New login attempt:  " .. ipAddress .. ":" .. port)

  local playerBan = self:getBanByIP(ipAddress)
  if playerBan then
    local secondsRemaining = (playerBan.completionTime - os.time())

    reason = playerBan.reason
    banDuration = "Ban Remaining: " .. util.toDayHourMinuteSecondString(secondsRemaining)

    self:markBanAsSeen(playerBan.banID)
    logger.warn("Login denied because of ban: " .. playerBan.reason)
    connection:sendJson(ServerProtocol.denyLogin(reason, banDuration))

    return false
  end

  local loginApproved, denyReason, loggedInPlayer = self:canLogin(userId, name, ipAddress, engineVersion)

  if not loginApproved or not userId then
    if loggedInPlayer and loginMessage.shouldLogOutOtherClient and loggedInPlayer.understandsLogoutRequests then
      loggedInPlayer:sendJson(ServerProtocol.requestLogout())
    end
    connection:sendJson(ServerProtocol.denyLogin(denyReason, nil, loggedInPlayer ~= nil))
    return false
  else
    if userId == "need a new user id" then
      assert(self.playerbase:nameTaken("", name) == false)
      userId = self:createNewUser(name)
      if not userId then
        connection:sendJson(ServerProtocol.denyLogin("Failed to assign public player ID, please try again"))
        return false
      else
        logger.info("New user: " .. name .. " was created")
        message.new_user_id = userId
      end
    end

    -- Name change is allowed because it was already checked above
    if self.playerbase.players[userId] ~= name then
      local oldName = self.playerbase.players[userId]
      self:changeUsername(userId, name)

      logger.warn(oldName .. " changed name to " .. name)

      message.name_changed = true
      message.old_name = oldName
      message.new_name = name
    end

    local player = Player(userId, connection, name, self.playerbase.privateIdToPublicId[userId])
    player.save_replays_publicly = loginMessage.save_replays_publicly
    -- clients from before ping updates never take a message type they don't know out of their queue, which also stops
    -- their dropOldInputMessages at it, so only clients that say they understand it get pingUpdate
    player.understandsPingUpdates = loginMessage.understandsPingUpdates
    player.understandsLogoutRequests = loginMessage.understandsLogoutRequests
    player.releaseVersion = loginMessage.release_version
    player:setState("lobby")
    assert(player.publicPlayerID ~= nil)
    player:updateSettings(loginMessage.playerSettings)
    self.connectionToPlayer[connection] = player
    self.publicIdToPlayer[player.publicPlayerID] = player
    self.nameToPlayer[name] = player
    if self.leaderboard then
      self.leaderboard:update_timestamp(userId)
    end
    self:logIP(player, ipAddress)
    self.database:insertLogin(player.publicPlayerID, player.releaseVersion)
    self:setLobbyChanged()

    local serverNotices = self:getMessages(player)
    local serverUnseenBans = self:getUnseenBans(player)
    if tableUtils.length(serverNotices) > 0 or tableUtils.length(serverUnseenBans) > 0 then
      local noticeString = ""
      for messageID, serverNotice in pairs(serverNotices) do
        noticeString = noticeString .. serverNotice .. "\n\n"
        self:markMessageAsSeen(messageID)
      end
      for banID, reason in pairs(serverUnseenBans) do
        noticeString = noticeString .. "A ban was issued to you for: " .. reason .. "\n\n"
        self:markBanAsSeen(banID)
      end
      message.server_notice = noticeString
    end

    message.login_successful = true
    local leagueRanges
    if self.leaderboard then
      leagueRanges = self.leaderboard.leagueLadder:getRanges()
    end
    connection:sendJson(ServerProtocol.approveLogin(player.publicPlayerID, message.server_notice, message.new_user_id, message.new_name,
                                                    message.old_name, leagueRanges))

    logger.warn(connection.index .. " Login from " .. name .. " with ip: " .. ipAddress .. " publicPlayerID: " .. player.publicPlayerID .. " release version: " .. player.releaseVersion)
    return true
  end
end

---@return boolean loginApproved if the player can log in
---@return string denyReason why the player cannot log in, empty if login was approved
---@return ServerPlayer? loggedInPlayer the player already logged in to the account, when that is why the player cannot log in
function Server:canLogin(userID, name, IP_logging_in, engineVersion)
  local denyReason = nil
  local loggedInPlayer = nil
  local nameIsValid, invalidNameReason = playerName.validate(name)
  if engineVersion ~= ENGINE_VERSION and not ANY_ENGINE_VERSION_ENABLED then
    denyReason = "Please update your game, server expects engine version: " .. ENGINE_VERSION
  elseif not nameIsValid then
    denyReason = invalidNameReason
  elseif not userID then
    denyReason = "Client did not send a user ID in the login request"
  elseif userID == "need a new user id" then
    if self.playerbase:nameTaken("", name) then
      denyReason = "That player name is already taken"
      logger.warn("Login failure: Player tried to create a new user with an already taken name: " .. name)
    end
  elseif not self.playerbase.players[userID] then
    denyReason = "The user ID provided was not found on this server"
    playerBan = self:insertBan(IP_logging_in, denyReason, os.time() + 60)
    logger.warn("Login failure: " .. name .. " specified an invalid user ID")
  elseif self.playerbase.players[userID] ~= name and self.playerbase:nameTaken(userID, name) then
    denyReason = "That player name is already taken"
    logger.warn("Login failure: " .. self.playerbase.players[userID] .. " tried to use already taken name: " .. name)
  elseif self.publicIdToPlayer[self.playerbase.privateIdToPublicId[userID]] then
    loggedInPlayer = self.publicIdToPlayer[self.playerbase.privateIdToPublicId[userID]]
    denyReason = "This account is already logged in. Close the game where it is open, or try again in 15 seconds if you lost connection."
  end

  if denyReason then
    return false, denyReason, loggedInPlayer
  else
    return true, ""
  end
end

---@param message table
---@param player ServerPlayer
function Server:handleSpectateRequest(message, player)
  local requestedRoom = self.rooms[message.spectate_request.roomNumber]

  if player.state ~= "lobby" then
    logger.debug("player " .. player.name .. " tried to join room " .. message.spectate_request.roomNumber .. " while " .. player.state)
  elseif requestedRoom and requestedRoom.isOpen then
    self:addPlayerToRoom(player, requestedRoom)
  elseif requestedRoom then
    local roomState = requestedRoom:getState()
    if (roomState == "character select" or roomState == "playing" or roomState == "paused") then
      logger.debug("adding " .. player.name .. " to room nr " .. message.spectate_request.roomNumber)
      self.spectatorToRoom[player] = requestedRoom
      requestedRoom:add_spectator(player)
      self:setLobbyChanged()
    else
      logger.warn("tried to join room in invalid state " .. roomState)
    end
  else
    -- TODO: tell the client the join request failed, couldn't find the room.
    logger.warn("couldn't find room")
  end
end

function Server:handleLeaveRoom(player, reason)
  local room = self.playerToRoom[player]
  if room and room.isOpen then
    self:removePlayerFromRoom(player, room, reason)
  elseif room then
    self:closeRoom(room, reason)
  else
    room = self.spectatorToRoom[player]
    if room then
      room:remove_spectator(player)
      self.spectatorToRoom[player] = nil
    end
  end
end

---@param connection Connection
---@param reason string? why the player is getting disconnected
function Server:closeConnection(connection, reason)
  local player = self.connectionToPlayer[connection]
  logger.info("Closing connection " .. connection.index .. " to " .. (player and player.name or "noname"))

  self.socketToConnectionIndex[connection.socket] = nil
  self.connections[connection.index] = nil
  self.connectionToPlayer[connection] = nil
  connection.loggedIn = false
  connection:close()
  if player then
    self.publicIdToPlayer[player.publicPlayerID] = nil
    self.nameToPlayer[player.name] = nil
    self:setLobbyChanged()
    self:clearProposals(player)
    self:handleLeaveRoom(player, reason)
    self.playerToRoom[player] = nil
    self.spectatorToRoom[player] = nil
  end
end

---@param game ServerGame
function Server:processGameEnd(game)
  logger.debug("Processing game end")
  self:setLobbyChanged()

  -- this is a sufficient criteria only by incidence as it remains the only 2 player online game mode so far
  -- there needs to be a better mechanism to validate whether a game should be persisted / persisted for a leaderboard
  -- as the current persistGame somewhat assumes both (explicit player number and that the game was played to determine a winner/placement)
  if game and game.complete and game.replay.metadata.gameModeName == "VS" then
    self.persistence.persistGame(game)
  elseif game and game.complete and game.replay.metadata.gameModeName == GameModes.gameModeIdToName[GameModes.IDs.FREE_FOR_ALL] then
    self.persistence.persistReplay(game)
  end
end

---@param player ServerPlayer
---@param ipAddress string
function Server:logIP(player, ipAddress)
  self.database:insertIPID(ipAddress, player.publicPlayerID)
end

-- gets the messages for that player
---@param player ServerPlayer
---@return table<integer, string>
function Server:getMessages(player)
  return self.database:getPlayerMessages(player.publicPlayerID)
end

-- gets the bans for that player they did not see yet
---@param player ServerPlayer
---@return table<BanID, string>
function Server:getUnseenBans(player)
  return self.database:getPlayerUnseenBans(player.publicPlayerID)
end

---@param banId integer
function Server:markBanAsSeen(banId)
  self.database:playerBanSeen(banId)
end

---@param messageId integer
function Server:markMessageAsSeen(messageId)
  self.database:playerMessageSeen(messageId)
end

return Server
