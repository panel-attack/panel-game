local class = require("common.lib.class")
local TcpClient = require("client.src.network.TcpClient")
local MessageListener = require("client.src.network.MessageListener")
local ServerMessages = require("client.src.network.ServerMessages")
local ClientMessages = require("common.network.ClientProtocol")
local tableUtils = require("common.lib.tableUtils")
local NetworkProtocol = require("common.network.NetworkProtocol")
local logger = require("common.lib.logger")
local Signal = require("common.lib.signal")
local MatchSetupScene = require("client.src.scenes.MatchSetupScene")
local SoundController = require("client.src.music.SoundController")
local GameCatchUpScene = require("client.src.scenes.GameCatchUpScene")
local LoginRoutine = require("client.src.network.LoginRoutine")
local LeagueLadder = require("common.data.LeagueLadder")
local OnlineLeaderboard = require("client.src.network.OnlineLeaderboard")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local LevelData = require("common.data.LevelData")
local GameModes = require("common.data.GameModes")
local LobbyScene = require("client.src.scenes.LobbyScene")

---@enum NetClientStates
local states = { OFFLINE = 1, LOGIN = 2, ONLINE = 3, ROOM = 4, INGAME = 5, LEAVING_ROOM = 6 }
-- the longest logging out waits for the logout to be sent and the server to close the connection
local LOGOUT_TIMEOUT_SECONDS = 0.5

-- Most functions of NetClient are private as they only should get triggered via incoming server messages
--  that get automatically processed via NetClient:update

-- A player of the lobby as the client keeps them, their online player rebuilt from the message the server sent
---@class LobbyPlayer
---@field publicId PublicPlayerID
---@field name string
---@field state PlayerState
---@field roomNumber roomNumber?
---@field player OnlinePlayer

-- The lobby's players and rooms as the client keeps them from the server's update
---@class LobbyState
---@field players table<PublicPlayerID, LobbyPlayer>
---@field rooms table<roomNumber, LobbyRoomV2>
---@field isClosedToNewRooms boolean if no rooms can open because the server is about to restart

-- Empties the lobby data and tells the lobby, so it stops showing players and rooms until the server sends them again
local function resetLobbyData(self)
  ---@class PersonalizedLobbyDataV2
  ---@field players table<PublicPlayerID, LobbyPlayer>
  ---@field outgoingChallenges table<PublicPlayerID, table<GameModeID, boolean>>
  ---@field incomingChallenges table<PublicPlayerID, table<GameModeID, boolean>>
  ---@field rooms table<roomNumber, LobbyRoomV2>
  ---@field isClosedToNewRooms boolean if no rooms can open because the server is about to restart
  self.lobbyDataV2 = {
    players = {},
    outgoingChallenges = {},
    incomingChallenges = {},
    rooms = {},
    isClosedToNewRooms = false
  }
  self:emitSignal("lobbyStateV2Update", self.lobbyDataV2)
end

---@param self NetClient
---@param lobbyStateV2Message { content: LobbyState }
local function updateLobbyStateV2(self, lobbyStateV2Message)
  local lobbyStateV2 = lobbyStateV2Message.content
  if lobbyStateV2.players then
    self.lobbyDataV2.players = lobbyStateV2.players
  end

  -- if a player we challenged is not in lobby data or is in a room, they cannot accept our challenge anymore
  for publicId, player in pairs(self.lobbyDataV2.outgoingChallenges) do
    if not self.lobbyDataV2.players[publicId] then
      self.lobbyDataV2.outgoingChallenges[publicId] = nil
    elseif self.lobbyDataV2.players[publicId].roomNumber then
      self.lobbyDataV2.outgoingChallenges[publicId] = nil
    end
  end

  -- if a player that challenged us is not in lobby data or is in a room, we cannot accept their challenge anymore
  for publicId, player in pairs(self.lobbyDataV2.incomingChallenges) do
    if not self.lobbyDataV2.players[publicId] then
      self.lobbyDataV2.incomingChallenges[publicId] = nil
    elseif self.lobbyDataV2.players[publicId].roomNumber then
      self.lobbyDataV2.incomingChallenges[publicId] = nil
    end
  end

  self.lobbyDataV2.rooms = lobbyStateV2.rooms
  self.lobbyDataV2.isClosedToNewRooms = lobbyStateV2.isClosedToNewRooms

  self:emitSignal("lobbyStateV2Update", self.lobbyDataV2)
end

-- Replaces the pings with the latest update's, keyed by public id
---@param self NetClient
---@param message { pingUpdate: { players: PingSummary[] } }
local function processPingUpdate(self, message)
  local pings = {}
  for _, player in ipairs(message.pingUpdate.players) do
    pings[player.publicId] = player
  end
  self.pings = pings
end

-- Logs out because the server asked for it, as the account is logging in on another computer
---@param self NetClient
local function processLogoutRequest(self)
  self:logout()
  self:emitSignal("loggedOutByServer")
end

-- Opens the room the server made: a match with another player, which calls for the player's attention with the window and the
-- notification sound, or a single player mode the player asked for, which opens quietly
local function openCreatedRoom(self, createRoomMessage)
  resetLobbyData(self)
  local room = BattleRoom.createFromServerMessage(createRoomMessage, self.leagueLadder)
  GAME.battleRoom = room
  self.room = room
  if #room.players > 1 then
    love.window.requestAttention()
    SoundController:playSfx(themes[config.theme].sounds.notification)
  end
  GAME.navigationStack:push(MatchSetupScene({battleRoom = room}))
  self.state = states.ROOM
end

local function processSpectatorListMessage(self, message)
  if self.room then
    self.room:setSpectatorList(message.spectators)
  end
end

---@param self NetClient
local function processGameResultMessage(self, message)
  local room = self.room
  if not room then
    return
  end

  for _, roomPlayer in ipairs(room.players) do
    local messagePlayer = message.gameResult[roomPlayer.playerNumber]
    roomPlayer:setWinCount(messagePlayer.winCount)

    if messagePlayer.ratingInfo then
      roomPlayer:setRatingInfo(messagePlayer.ratingInfo, self.leagueLadder)
    end
  end

  room:countPlayedMatch()
  self:setState(states.ROOM)
end

local function processLeaveRoomMessage(self, message)
  local room = self.room
  if room then
    -- the room is no longer ours from here on, so shutting it down doesn't ask the server to leave it again
    self.room = nil
    self.state = states.ONLINE

    if room.match then
      -- we're ending the game via an abort so we don't want to enter the standard onMatchEnd callback
      room.match:disconnectSignal("matchEnded", room)
      -- instead we actively abort the match ourselves
      room.match:abort()
    end

    room:shutdown()

    GAME.navigationStack:popToLowest(LobbyScene)

    if message.reason and message.reason ~= "" then
      -- the server sends a reason for leaveRoom only if a player (not a spectator) in the room leaves/crashes/disconnects
      -- the other player and spectators are told why in a notification, which doesn't hold them up on their way to the next match
      GAME.notificationCenter:show(message.reason, false)
    end
  end
end

-- The server confirming the leave the client asked for; the client shut the room down and left its scene back then
---@param self NetClient
---@param message table
local function processLeaveConfirmation(self, message)
  self:setState(states.ONLINE)
end

local function processTauntMessage(self, message)
  local room = self.room
  if not room then
    return
  end

  local tauntingPlayer = assert(tableUtils.first(room.players, function(player)
    return player.playerNumber == message.player_number
  end), "the server sent a taunt of a player who isn't in the room")
  characters[tauntingPlayer.settings.characterId]:playTaunt(message.type, message.index)
end

---@param self NetClient
---@param message { replay: ReplayV3, [string]: any }
local function processMatchStartMessage(self, message)
  local room = self.room
  if not room then
    return
  end

  for j, player in ipairs(room.players) do
    for i, metadata in ipairs(message.replay.metadata.stacks) do
      if player.playerNumber == metadata.stackIndex then
        if player.human then
          if metadata.level and metadata.level ~= player.settings.level then
            player:setLevel(metadata.level)
          end
        end
      end
    end

    for i, stackSettings in ipairs(message.replay.stacks) do
      if player.playerNumber == i then
        if player.human then
          ---@cast stackSettings ReplayStack
          if LevelData.validate(stackSettings.levelData) and not LevelData.__eq(stackSettings.levelData, player.settings.levelData) then
            setmetatable(stackSettings.levelData, LevelData)
            player:setLevelData(stackSettings.levelData)
          end

          if stackSettings.inputMethod ~= player.settings.inputMethod then
            -- since only one player can claim touch, touch is unclaimed every time we return to character select
            -- this also means they will send controller as their input method until they ready up
            -- if the remote touch player readies up AFTER the local client, we never get informed about the change in input method
            -- besides for the match start message itself
            -- likewise if the local player readies up with touch and then unreadies their inputMethod will flip back to controller so we even have to overwrite the local player setting
            -- so it's very important to set this here
            player:setInputMethod(stackSettings.inputMethod)
          end

          if player.isLocal then
            local lastUsedInputConfiguration = player.lastUsedInputConfiguration
            if not player.inputConfiguration then
              -- fallback in case the player lost their input config while the server sent the message
              if player.settings.inputMethod == "touch" then
                player:restrictInputs(GAME.input.getTouchInputConfiguration())
              elseif lastUsedInputConfiguration then
                if lastUsedInputConfiguration.deviceType == "touch" then
                  -- there is no configuration and the last one is a touch configuration
                  -- while we could assume that the player wanted to use touch after all, if the server reports the setting as controller, we can no longer change
                  -- because the other client already has us clocked as controller and the inputs have to match
                  -- there is no way to know which input configuration the player would want to use in this scenario so throw an error
                  error("Player's input configuration does not match input method " .. player.settings.inputMethod .. " sent by server.")
                else
                  player:restrictInputs(lastUsedInputConfiguration)
                end
              end
            end
          end
          -- other settings are not matched to the server's: they can only differ when a chosen mod is missing on this client
        end
      end
    end
  end

  if room.match then
    -- a match still in progress when receiving a match start means a spectator is behind on it or catching up to it
    -- deinit and nil to cancel it, and let go of its end so it can't end the new match should it still run to its end
    room.match:disconnectSignal("matchEnded", room)
    room.match:deinit()
    room.match = nil

    -- although the most important thing is replacing the on-going transition but startMatch already does that as a default
  end

  local match = room:startMatch(message.replay)
  self:setState(states.INGAME)
  if match.supportsPause and match:hasLocalPlayer() then
    match:connectSignal("pauseChanged", self, self.sendPauseToggle)
  end
end

---@param self NetClient
local function processRankedStatusMessage(self, message)
  local room = self.room
  if not room then
    return
  end

  local rankedStatus = message.ranked_match_approved or false
  local comments = ""
  if message.reasons then
    comments = comments .. table.concat(message.reasons, "\n")
  end
  if message.caveats then
    comments = comments .. table.concat(message.caveats, "\n")
  end
  room:updateRankedStatus(rankedStatus, comments)
end

local function processMenuStateMessage(player, message)
  local menuState = message.menu_state
  if menuState.playerNumber then
    if menuState.playerNumber == player.playerNumber then
      player:updateSettings(menuState)
    else
    end
  else
    player:updateSettings(menuState)
  end
end

---@param self NetClient
local function processInputMessage(self, message)
  local room = self.room
  if room and room.match then
    for type, data in pairs(message) do
      room.match:receiveInput(type, data)
    end
  end
end

---@param self NetClient
local function processChallengeUpdate(self, challengeUpdateMessage)
  if challengeUpdateMessage.challengeUpdate then
    local challengeUpdate = challengeUpdateMessage.challengeUpdate
    local challenges = self.lobbyDataV2.incomingChallenges[challengeUpdate.senderId] or {}
    challenges[challengeUpdate.gameModeId] = challengeUpdate.challengeActive
    self.lobbyDataV2.incomingChallenges[challengeUpdate.senderId] = challenges
    if challengeUpdate.challengeActive then
      love.window.requestAttention()
      SoundController:playSfx(themes[config.theme].sounds.notification)
    end
    self:emitSignal("lobbyStateV2Update", self.lobbyDataV2)
  end
end

-- Opens the online room the server let the client watch, catching up to its match if one is in progress
local function openWatchedRoom(self, spectateRequestGrantedMessage)
  -- a grant that arrives after the request timed out still made the server count the client as a spectator, so it is taken too
  self.pendingResponses.spectateResponse = nil
  resetLobbyData(self)
  local room = BattleRoom.createFromServerMessage(spectateRequestGrantedMessage, self.leagueLadder)
  GAME.battleRoom = room
  self.room = room
  if room.match then
    self.state = states.INGAME
    local matchScene = room:createScene(room:getSceneParameters(room.match))
    matchScene:load()
    room.matchScene = matchScene
    local catchUp = GameCatchUpScene(matchScene)
    -- character select goes under the match, so the pop on match end returns to it and not to the lobby; both pushes are
    -- done at once, so it isn't shown
    GAME.navigationStack:push(MatchSetupScene({battleRoom = room}))
    GAME.navigationStack:push(catchUp)
  else
    self.state = states.ROOM
    GAME.navigationStack:push(MatchSetupScene({battleRoom = room}))
  end
end

---@param self NetClient
local function handleGameAbort(self, gameAbortMessage)
  local room = self.room
  if room and self.state == states.INGAME and not room.match then
    -- the match already ended here and its game over screen returns to character select on its own,
    -- but the server sends no result for an aborted match
    self.state = states.ROOM
  elseif room and self.state == states.INGAME then
    -- we're ending the game via an abort so we don't want to enter the standard onMatchEnd callback
    room.match:disconnectSignal("matchEnded", room)
    -- instead we actively abort the match ourselves
    room.match:abort()
    room.match:deinit()
    -- and return the room to character select the way the callback would have
    room:endMatch()
    self.state = states.ROOM
    if gameAbortMessage.source ~= GAME.localPlayer.name then
      -- only pop if the local player is not the source of the abort, whom the server always names
      -- otherwise this might obscure the network error
      local infoMessage = loc("game_abort", gameAbortMessage.source)
      if gameAbortMessage.reason and gameAbortMessage.reason == "latency_error" then
        infoMessage = infoMessage .. ": " .. loc("ss_latency_error")
      end
      local transition = MessageTransition(love.timer.getTime(), 5, infoMessage, false)
      GAME.navigationStack:pop(transition)
    end
  end
end

local OPPONENT_INPUT = NetworkProtocol.serverMessageTypes.opponentInput.prefix
local SECOND_OPPONENT_INPUT = NetworkProtocol.serverMessageTypes.secondOpponentInput.prefix

-- The key that marks each message the net client takes out of the queue, in the order a message's keys are checked.
-- Responses to requests are none of these and stay in the queue for the request waiting on them.
local MESSAGE_KEYS = {
  OPPONENT_INPUT, SECOND_OPPONENT_INPUT, "create_room", "lobbyStateV2", "challengeUpdate", "spectate_request_granted", "menu_state",
  "ranked_match_approved", "leave_room", "match_start", "taunt", "gameResult", "spectators", "gameAbort", "pingUpdate",
  "logoutRequest",
}

local function createListener(self, messageType, callback)
  local listener = MessageListener(messageType)
  listener:subscribe(self, callback)
  return listener
end

local function createListeners(self)
  local messageListeners = {}
  messageListeners[OPPONENT_INPUT] = createListener(self, OPPONENT_INPUT, processInputMessage)
  messageListeners[SECOND_OPPONENT_INPUT] = createListener(self, SECOND_OPPONENT_INPUT, processInputMessage)
  messageListeners.create_room = createListener(self, "create_room", openCreatedRoom)
  messageListeners.lobbyStateV2 = createListener(self, "lobbyStateV2", updateLobbyStateV2)
  messageListeners.challengeUpdate = createListener(self, "challengeUpdate", processChallengeUpdate)
  messageListeners.spectate_request_granted = createListener(self, "spectate_request_granted", openWatchedRoom)
  messageListeners.ranked_match_approved = createListener(self, "ranked_match_approved", processRankedStatusMessage)
  messageListeners.leave_room = createListener(self, "leave_room", processLeaveRoomMessage)
  messageListeners.leaveConfirmation = createListener(self, "leave_room", processLeaveConfirmation)
  messageListeners.match_start = createListener(self, "match_start", processMatchStartMessage)
  messageListeners.taunt = createListener(self, "taunt", processTauntMessage)
  messageListeners.gameResult = createListener(self, "gameResult", processGameResultMessage)
  messageListeners.spectators = createListener(self, "spectators", processSpectatorListMessage)
  messageListeners.gameAbort = createListener(self, "gameAbort", handleGameAbort)
  messageListeners.pingUpdate = createListener(self, "pingUpdate", processPingUpdate)
  messageListeners.logoutRequest = createListener(self, "logoutRequest", processLogoutRequest)

  return messageListeners
end

local LOBBY_MESSAGES = { create_room = true, lobbyStateV2 = true, challengeUpdate = true }
-- a match also keeps the character select messages for the room's return to it
local MATCH_KEPT_MESSAGES = shallowcpy(LOBBY_MESSAGES)
MATCH_KEPT_MESSAGES.menu_state = true
MATCH_KEPT_MESSAGES.ranked_match_approved = true

-- The messages a state leaves in the queue for a later state instead of dropping them
local KEPT_BY_STATE = {
  [states.ONLINE] = {},
  [states.ROOM] = LOBBY_MESSAGES,
  [states.INGAME] = MATCH_KEPT_MESSAGES,
  [states.LEAVING_ROOM] = LOBBY_MESSAGES,
}

-- The first of MESSAGE_KEYS the message has, nil for a response a request is waiting on
---@return string?
local function messageKey(message)
  for _, key in ipairs(MESSAGE_KEYS) do
    if message[key] ~= nil then
      return key
    end
  end
end

-- Hands the received messages to the current state's listeners in the order they arrived, each in the state the
-- messages before it left the client in.
-- A message the state has no listener for is dropped as left over from a room or match the client is done with,
-- unless the state keeps it for a later one in KEPT_BY_STATE.
---@param self NetClient
local function processMessages(self)
  local queue = self.tcpClient.receivedMessageQueue
  local walkAgain = true
  while walkAgain and self.listenersByState[self.state] do
    walkAgain = false
    local state = self.state
    for index, message in queue:getMessageIterator() do
      local key = messageKey(message)
      if key then
        local listener = self.listenersByState[state][key]
        if listener then
          queue:remove(index)
          listener:handle(message)
          if self.state ~= state then
            -- a message an earlier state kept may be for this one, so the walk starts over from the oldest
            walkAgain = true
            break
          end
        elseif not KEPT_BY_STATE[state][key] then
          queue:remove(index)
        end
      end
    end
  end
end

---@class NetClient : Signal
---@field tcpClient TcpClient
---@field pendingResponses table
---@field state NetClientStates
---@field lobbyListeners table<string, MessageListener>
---@field roomListeners table<string, MessageListener>
---@field matchListeners table<string, MessageListener>
---@field leavingRoomListeners table<string, MessageListener>
---@field listenersByState table<NetClientStates, table<string, MessageListener>> the listeners each state hands its messages to
---@field room BattleRoom?
---@field lobbyDataV2 PersonalizedLobbyDataV2
---@field serverTimeDelta integer in seconds
---@field pings table<PublicPlayerID, PingSummary>? each player's ping in the latest ping update, nil until one arrives
---@field hasSentErrorReport boolean if this run already sent the server an error report
---@field leagueLadder LeagueLadder? the leagues the server ranks by, nil for a server that sent none at login
---@overload fun(): NetClient
local NetClient = class(function(self)
  self.tcpClient = TcpClient()
  self.pendingResponses = {}
  self.state = states.OFFLINE
  self.serverTimeDelta = 0
  self.hasSentErrorReport = false

  local messageListeners = createListeners(self)

  self.lobbyListeners = {
    lobbyStateV2 = messageListeners.lobbyStateV2,
    create_room = messageListeners.create_room,
    challengeUpdate = messageListeners.challengeUpdate,
    spectate_request_granted = messageListeners.spectate_request_granted,
    pingUpdate = messageListeners.pingUpdate,
    logoutRequest = messageListeners.logoutRequest,
  }

  self.roomListeners = {
    ranked_match_approved = messageListeners.ranked_match_approved,
    leave_room = messageListeners.leave_room,
    match_start = messageListeners.match_start,
    spectators = messageListeners.spectators,
    gameResult = messageListeners.gameResult,
    pingUpdate = messageListeners.pingUpdate,
    logoutRequest = messageListeners.logoutRequest,
  }

  self.matchListeners = {
    [OPPONENT_INPUT] = messageListeners[OPPONENT_INPUT],
    [SECOND_OPPONENT_INPUT] = messageListeners[SECOND_OPPONENT_INPUT],
    leave_room = messageListeners.leave_room,
    taunt = messageListeners.taunt,
    -- for spectators catching up to an ongoing match, a match_start acts as a cancel
    match_start = messageListeners.match_start,
    spectators = messageListeners.spectators,
    gameResult = messageListeners.gameResult,
    gameAbort = messageListeners.gameAbort,
    pingUpdate = messageListeners.pingUpdate,
    logoutRequest = messageListeners.logoutRequest,
  }

  -- all listeners running between asking the server to leave a room and the server confirming it
  self.leavingRoomListeners = {
    leave_room = messageListeners.leaveConfirmation,
    pingUpdate = messageListeners.pingUpdate,
    logoutRequest = messageListeners.logoutRequest,
  }

  self.listenersByState = {
    [states.ONLINE] = self.lobbyListeners,
    [states.ROOM] = self.roomListeners,
    [states.INGAME] = self.matchListeners,
    [states.LEAVING_ROOM] = self.leavingRoomListeners,
  }

  self.room = nil

  Signal.turnIntoEmitter(self)
  self:createSignal("lobbyStateUpdate")
  self:createSignal("lobbyStateV2Update")
  self:createSignal("leaderboardUpdate")
  -- only fires for unintended disconnects
  self:createSignal("clientDisconnected")
  self:createSignal("loginFinished")
  self:createSignal("loggedOutByServer")

  resetLobbyData(self)
end)

NetClient.STATES = states

function NetClient:leaveRoom()
  if self:isConnected() and self.room then
    self.tcpClient:sendRequest(ClientMessages.leaveRoom())

    -- the server keeps sending messages for the room until it hears of the leave, and none of them may reach the room
    -- the server's confirmation of the leave puts the client back in ONLINE, see processLeaveConfirmation
    self.room = nil
    self:setState(states.LEAVING_ROOM)
  end
end

---@param winners table[] the match's winners
---@param gameOverClock integer? the frame the game was decided on, nil when no stack lost
function NetClient:reportLocalGameResult(winners, gameOverClock)
  if #winners == 2 then
    -- we need to translate the result for the server to understand it
    -- two winners means a draw which the server thinks of as 0
    self.tcpClient:sendRequest(ClientMessages.reportLocalGameResult(0, gameOverClock))
  elseif #winners == 1 then
    self.tcpClient:sendRequest(ClientMessages.reportLocalGameResult(winners[1].playerNumber, gameOverClock))
  end
end

function NetClient:sendTauntUp(index)
  if self:isConnected() then
    self.tcpClient:sendRequest(ClientMessages.sendTaunt("up", index))
  end
end

function NetClient:sendTauntDown(index)
  if self:isConnected() then
    self.tcpClient:sendRequest(ClientMessages.sendTaunt("down", index))
  end
end

function NetClient:sendInput(input)
  if self:isConnected() then
    local message = NetworkProtocol.markedMessageForTypeAndBody(NetworkProtocol.clientMessageTypes.playerInput.prefix, input)
    self.tcpClient:send(message)
  end
end

---@param clientMatch ClientMatch
function NetClient:sendPauseToggle(clientMatch)
  local room = self.room
  if self:isConnected() and room and room.roomNumber then
    self.tcpClient:sendRequest(ClientMessages.sendPauseToggle(room.roomNumber, clientMatch.isPaused))
  end
end

---@param gameModeId GameModeID?
function NetClient:requestLeaderboard(gameModeId)
  if not self.pendingResponses.leaderboardUpdate then
    gameModeId = gameModeId or GameModes.IDs.TWO_PLAYER_VS
    self.pendingResponses.leaderboardUpdate = self.tcpClient:sendRequest(ClientMessages.requestLeaderboard(gameModeId))
  end
end

---@param opponentId PublicPlayerID
---@param gameModeId GameModeID
function NetClient:challengePlayerById(opponentId, gameModeId)
  self.lobbyDataV2.outgoingChallenges[opponentId] = self.lobbyDataV2.outgoingChallenges[opponentId] or {}
  self.tcpClient:sendRequest(ClientMessages.updateChallengeStatus(GAME.localPlayer.publicId, opponentId, gameModeId, true))
  self.lobbyDataV2.outgoingChallenges[opponentId][gameModeId] = true
  self:emitSignal("lobbyStateV2Update", self.lobbyDataV2)
end

function NetClient:withdrawChallengeForId(opponentId, gameModeId)
  if self.lobbyDataV2.outgoingChallenges[opponentId] then
    self.tcpClient:sendRequest(ClientMessages.updateChallengeStatus(GAME.localPlayer.publicId, opponentId, gameModeId, false))
    self.lobbyDataV2.outgoingChallenges[opponentId] = self.lobbyDataV2.outgoingChallenges[opponentId] or {}
    self.lobbyDataV2.outgoingChallenges[opponentId][gameModeId] = false
    self:emitSignal("lobbyStateV2Update", self.lobbyDataV2)
  end
end

function NetClient:requestSpectate(roomNumber)
  if not self.pendingResponses.spectateResponse then
    self.pendingResponses.spectateResponse = self.tcpClient:sendRequest(ClientMessages.requestSpectate(config.name, roomNumber))
  end
end

---@param gameMode GameMode
function NetClient:requestRoom(gameMode)
  if self:isConnected() then
    self.tcpClient:sendRequest(ClientMessages.sendRoomRequest(gameMode))
  end
end

---@param reason ("latency")? why the match was aborted, nil when the player chose to leave it
function NetClient:sendMatchAbort(reason)
  if self:isConnected() then
    self.tcpClient:sendRequest(ClientMessages.sendMatchAbort(nil, reason))
    if self.state == states.INGAME then
      self:setState(states.ROOM)
    end
  end
end

local function sendPlayerSettings(player)
  GAME.netClient.tcpClient:sendRequest(ClientMessages.sendPlayerSettings(ServerMessages.toServerMenuState(player)))
end

function NetClient:sendPlayerSettings(player)
  self.tcpClient:sendRequest(ClientMessages.sendPlayerSettings(ServerMessages.toServerMenuState(player)))
end

---@param rating number? a player's rating, nil for a player without one
---@return string? # the name of the rating's league, nil without a rating or without the league ladder the server sends at login
function NetClient:getLeagueName(rating)
  local leagueLadder = self.leagueLadder
  if leagueLadder then
    return leagueLadder:getLeagueName(rating)
  end
  return nil
end

-- Makes the player's style modern and tells the server, as the server's games are played modern
---@param player Player
function NetClient:useModernStyle(player)
  if player.settings.style ~= GameModes.Styles.MODERN then
    player:setStyle(GameModes.Styles.MODERN)
    self:sendPlayerSettings(player)
  end
end

-- the settings of a local player that the server and the other clients in the room need to hear about
local PLAYER_SETTINGS_SIGNALS = {
  "characterIdChanged", "selectedCharacterIdChanged", "stageIdChanged", "selectedStageIdChanged", "panelIdChanged",
  "wantsRankedChanged", "wantsReadyChanged", "difficultyChanged", "startingSpeedChanged", "levelChanged",
  "levelDataChanged", "inputMethodChanged", "hasLoadedChanged",
}

function NetClient:registerPlayerUpdates(room)
  local listener = MessageListener("menu_state")
  for _, player in ipairs(room.players) do
    if player.isLocal then
      -- seems a bit silly to subscribe a player to itself but it works and the player doesn't have to become part of the closure
      for _, signalName in ipairs(PLAYER_SETTINGS_SIGNALS) do
        player:connectSignal(signalName, player, sendPlayerSettings)
      end
    else
      listener:subscribe(player, processMenuStateMessage)
    end
  end
  self.roomListeners.menu_state = listener
end

-- Undoes registerPlayerUpdates once the room is over, so the local player sends nothing for a room it left and
-- the next room doesn't add a second set of callbacks
function NetClient:unregisterPlayerUpdates(room)
  for _, player in ipairs(room.players) do
    if player.isLocal then
      for _, signalName in ipairs(PLAYER_SETTINGS_SIGNALS) do
        player:disconnectSignal(signalName, player, sendPlayerSettings)
      end
    end
  end
end

-- Sends the server a report of the error that stopped the game; only the first one per run, because an error screen
-- that fails again would otherwise report every frame
---@param errorData table
---@param server string
---@param port integer
function NetClient:sendErrorReport(errorData, server, port)
  if self.hasSentErrorReport then
    return
  end
  self.hasSentErrorReport = true
  if not self:isConnected() then
    self.tcpClient:connectToServer(server, port)
  end
  self.tcpClient:sendRequest(ClientMessages.sendErrorReport(errorData))
  self.tcpClient:resetNetwork()
  self:setState(states.OFFLINE)
end

-- Returns whether the client is logging in to the server, connected but not yet given a lobby
---@return boolean
function NetClient:isLoggingIn()
  return self.state == states.LOGIN
end

-- Returns whether the login waits for the server to come back from a restart, which can take minutes
---@return boolean
function NetClient:isWaitingForServerRestart()
  local loginRoutine = self.loginRoutine
  if not loginRoutine or not self:isLoggingIn() then
    return false
  end
  return loginRoutine.isServerRestarting
end

function NetClient:isConnected()
  return self.tcpClient:isConnected()
end

---@param ip string
---@param port integer
---@param isReconnect boolean? if the client logs in again by itself after losing its connection, rather than the player logging in
function NetClient:login(ip, port, isReconnect)
  if not self:isConnected() then
    self.loginRoutine = LoginRoutine(self.tcpClient, ip, port, isReconnect)
    self:setState(states.LOGIN)
  end
end

function NetClient:logout()
  self.tcpClient:sendRequest(ClientMessages.logout())
  -- the server closes the connection when it reads the logout, which ends the wait right away; without the logout it
  -- would keep showing the player in the lobby until it noticed the connection was gone
  self.tcpClient:closeGracefully(LOGOUT_TIMEOUT_SECONDS)
  self:disconnect(true)
end

---@param voluntary boolean if the disconnect happened through player intent or not
function NetClient:disconnect(voluntary)
  self.room = nil
  self.tcpClient:resetNetwork()
  self:setState(states.OFFLINE)
  resetLobbyData(self)
  GAME.localPlayer:disconnectSubscriber(GAME.netClient)
  -- this is because the online updates are currently subscribed to the player itself
  -- that should probably get changed because while mildly convenient it is unexpected for the interaction
  GAME.localPlayer:disconnectSubscriber(GAME.localPlayer)
  self:emitSignal("clientDisconnected", voluntary)
end

function NetClient:update()
  if self.state == states.OFFLINE then
    return
  end

  if self.state == states.LOGIN then
    local done, result = self.loginRoutine:progress()
    if not done then
      self.loginState = result
    else
      if result.loggedIn then
        self:setState(states.ONLINE)
        self.loginState = result.message
        self.loginTime = love.timer.getTime()
        local t = os.time()
        self.serverTimeDelta = os.difftime(t, result.serverTime)
        if result.leagueRanges then
          self.leagueLadder = LeagueLadder(result.leagueRanges)
        else
          self.leagueLadder = nil
        end
        local date = os.date("*t")
        if date.isdst then
          self.serverTimeDelta = self.serverTimeDelta - 3600
        end
      else
        self.loginState = result.message
        self:setState(states.OFFLINE)
      end
      self:emitSignal("loginFinished", result)
    end
  end

  if self:isWaitingForServerRestart() then
    if self:isConnected() and not self.tcpClient:processIncomingMessages() then
      self.tcpClient:resetNetwork()
    end
    return
  end

  if not self.tcpClient:processIncomingMessages() then
    self:disconnect(false)
    return
  end

  processMessages(self)

  if self.state == states.ONLINE then
    if self.pendingResponses.leaderboardUpdate then
      local status, value = self.pendingResponses.leaderboardUpdate:tryGetValue()
      if status == "timeout" then
        GAME.theme:playCancelSfx()
        self.pendingResponses.leaderboardUpdate = nil
      elseif status == "received" then
        self:emitSignal("leaderboardUpdate", OnlineLeaderboard(value.leaderboardReport, self.leagueLadder,
                                                                  GAME.localPlayer.publicId))
        self.pendingResponses.leaderboardUpdate = nil
      end
    end
    if self.pendingResponses.spectateResponse then
      -- the grant is handled with the other messages, in the order it arrived, so all that is left here is the timeout
      local status = self.pendingResponses.spectateResponse:tryGetValue()
      if status == "timeout" then
        GAME.theme:playCancelSfx()
        self.pendingResponses.spectateResponse = nil
      end
    end
  end
end

-- A player's ping in the latest ping update, nil for a player it left out
---@param publicId PublicPlayerID
---@return PingSummary?
function NetClient:pingOf(publicId)
  local pings = self.pings
  return pings and pings[publicId]
end

---@param state NetClientStates
function NetClient:setState(state)
  logger.debug("Setting netclient state to " .. state)
  self.state = state
  if state == states.OFFLINE then
    self.pings = nil
  end
end

return NetClient