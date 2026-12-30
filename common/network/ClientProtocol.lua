local NetworkProtocol = require("common.network.NetworkProtocol")
local msgTypes = NetworkProtocol.clientMessageTypes
local consts = require("common.engine.consts")
local GameModes = require("common.data.GameModes")

local ClientProtocol = {}

-------------------------
-- login related requests
-------------------------

---@param userId privateUserId? the player's private id, nil for a player the server hasn't given one yet
---@param name string
---@param level integer? the player's selected level
---@param inputMethod InputMethod? "controller" when nil
---@param panels string? the id of the player's panel set
---@param bundleCharacter string? the id of the selected character, which may be a bundle the character is picked from
---@param character string? the id of the character the player plays
---@param bundleStage string? the id of the selected stage, which may be a bundle the stage is picked from
---@param stage string? the id of the stage the player plays on
---@param wantsRanked boolean?
---@param saveReplaysPublicly ("not at all" | "anonymously" | "with my name")?
---@param releaseVersion string? the name of the running build, such as "beta 2026-05-07_12-45-08"
---@param shouldLogOutOtherClient boolean? if the server should ask a client already logged in to the account to log out
function ClientProtocol.requestLogin(userId, name, level, inputMethod, panels, bundleCharacter, character, bundleStage, stage, wantsRanked,
                                     saveReplaysPublicly, releaseVersion, shouldLogOutOtherClient)
  local loginRequestMessage =
  {
    login_request = true,
    user_id = userId,
    engine_version = consts.ENGINE_VERSION,
    release_version = releaseVersion,
    name = name,
    level = level,
    inputMethod = inputMethod or "controller",
    panels_dir = panels,
    character_is_random = bundleCharacter,
    character = character,
    stage_is_random = bundleStage,
    stage = stage,
    ranked = wantsRanked,
    save_replays_publicly = saveReplaysPublicly,
    understandsPingUpdates = true,
    understandsLogoutRequests = true,
    shouldLogOutOtherClient = shouldLogOutOtherClient,
  }

  return {
    messageType = msgTypes.jsonMessage,
    messageText = loginRequestMessage,
    responseTypes = {"login_successful", "login_denied"}
  }
end

function ClientProtocol.logout()
  local logoutMessage = {logout = true}

  return {
    messageType = msgTypes.jsonMessage,
    messageText = logoutMessage,
  }
end

function ClientProtocol.requestVersionCompatibilityCheck()
  return {
    messageType = msgTypes.versionCheck,
    messageText = nil,
    responseTypes = {"versionCompatible"}
  }
end

-------------------------
-- Lobby related requests
-------------------------

---@param senderId PublicPlayerID
---@param receiverId PublicPlayerID
---@param gameModeId GameModeID
function ClientProtocol.updateChallengeStatus(senderId, receiverId, gameModeId, challengeActive)
  local playerChallengeV2Message =
  {
    challengeUpdate =
    {
      senderId = senderId,
      receiverId = receiverId,
      gameModeId = gameModeId,
      challengeActive = challengeActive,
    }
  }

  return {
    messageType = msgTypes.jsonMessage,
    messageText = playerChallengeV2Message,
  }
end

function ClientProtocol.requestSpectate(spectatorName, roomNumber)
  local spectateRequestMessage =
  {
    spectate_request =
    {
      sender = spectatorName,
      roomNumber = roomNumber
    }
  }

  return {
    messageType = msgTypes.jsonMessage,
    messageText = spectateRequestMessage,
    responseTypes = {"spectate_request_granted"}
  }
end

---@param gameModeId GameModeID
function ClientProtocol.requestLeaderboard(gameModeId)
  local leaderboardRequestMessage = {
    leaderboard_request = true,
    leaderboardType = gameModeId,
  }

  return {
    messageType = msgTypes.jsonMessage,
    messageText = leaderboardRequestMessage,
    responseTypes = {"leaderboardReport"}
  }
end

------------------------------
-- BattleRoom related requests
------------------------------
function ClientProtocol.leaveRoom()
  local leaveRoomMessage = {leave_room = true}
  return {
    messageType = msgTypes.jsonMessage,
    messageText = leaveRoomMessage,
  }
end

---@param outcome integer the winner's player number, 0 for a draw
---@param gameOverClock integer? the frame the game was decided on, nil when no stack lost
function ClientProtocol.reportLocalGameResult(outcome, gameOverClock)
  local gameResultMessage = {game_over = true, outcome = outcome, game_over_clock = gameOverClock}
  return {
    messageType = msgTypes.jsonMessage,
    messageText = gameResultMessage,
  }
end

function ClientProtocol.sendPlayerSettings(menuState)
  local menuStateMessage = {menu_state = menuState}
  return {
    messageType = msgTypes.jsonMessage,
    messageText = menuStateMessage,
  }
end

function ClientProtocol.sendTaunt(direction, index)
  local type = "taunt_" .. string.lower(direction) .. "s"
  local tauntMessage = {taunt = true, type = type, index = index}
  return {
    messageType = msgTypes.jsonMessage,
    messageText = tauntMessage,
  }
end

---@param gameMode GameMode
function ClientProtocol.sendRoomRequest(gameMode)
  local gameModeData = GameModes.getJSONData(gameMode)
  local roomRequestMessage = {
    recipient = "server",
    type = "roomRequest",
    content = { gameMode = gameModeData }
  }
  return {
    messageType = msgTypes.jsonMessage,
    messageText = roomRequestMessage
  }
end

-- Asks the server to end the match without a result
---@param roomNumber integer?
---@return {messageType: table, messageText: table}
function ClientProtocol.sendMatchAbort(roomNumber)
  local matchAbortMessage = {
    recipient = "room",
    recipientId = roomNumber,
    type = "matchAbort",
    content = true,
  }
  return {
    messageType = msgTypes.jsonMessage,
    messageText = matchAbortMessage
  }
end

---@param pause boolean if the client is paused
function ClientProtocol.sendPauseToggle(roomNumber, pause)
  local pauseToggleMessage = {
    recipient = "room",
    recipientId = roomNumber,
    type = "pauseToggle",
    content = pause,
  }

  return {
    messageType = msgTypes.jsonMessage,
    messageText = pauseToggleMessage
  }
end

-------------------------
-- miscellaneous requests
-------------------------

function ClientProtocol.sendErrorReport(errorData)
  local errorReportMessage = {error_report = errorData}
  return {
    messageType = msgTypes.jsonMessage,
    messageText = errorReportMessage,
  }
end

-- A bug report the player wrote and reviewed, sent on a connection of its own as the server answers it without a login
---@param bugReport table
function ClientProtocol.sendBugReport(bugReport)
  return {
    messageType = msgTypes.jsonMessage,
    messageText = {bug_report = bugReport},
  }
end

return ClientProtocol
