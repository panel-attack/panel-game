-- provide an abstraction layer to convert messages as defined in common/network/ClientProtocol
-- into the format used by the server's internals
-- so that changes in the ClientProtocol only affect this abstraction layer and not server code
-- and changes in server code likewise only affect this abstraction layer instead of the ClientProtocol
require("common.lib.mathExtensions")
local logger = require("common.lib.logger")
local LevelData = require("common.data.LevelData")
local GameModes = require("common.data.GameModes")
local tableUtils = require("common.lib.tableUtils")

local ClientMessages = {}

-- the most characters of a client's release version the server keeps
ClientMessages.RELEASE_VERSION_LENGTH_LIMIT = 100

---@type table<InputMethod, boolean>
local INPUT_METHODS = {controller = true, touch = true}

-- Returns if a client's report of what a player did has everything it needs
---@param performance any
---@return boolean
local function isValidPerformance(performance)
  return type(performance) == "table"
    and math.isWholeNumber(performance.framesSurvived)
    and math.isWholeNumber(performance.healthLeft)
    and type(performance.garbageLinesSent) == "number"
    and math.isWholeNumber(performance.garbageLinesSent * 2)
end

-- Returns if a value is a list with one valid value for each of the players
---@param values any
---@param playerCount integer
---@param isValid fun(value: any): boolean
---@return boolean
local function hasValidValueForEveryPlayer(values, playerCount, isValid)
  if type(values) ~= "table" or #values ~= playerCount then
    return false
  end
  return tableUtils.count(values, isValid) == playerCount
end

---@type table<string, fun(content: table): MatchMessage?>
local MATCH_SANITIZERS = {
  matchLoaded = function(content)
    return {matchNumber = content.matchNumber, hasLoaded = true}
  end,
  matchResult = function(content)
    local places, performances, gameOverClock = content.places, content.performances, content.gameOverClock
    local arePlacesValid = type(places) == "table" and hasValidValueForEveryPlayer(places, #places, math.isWholeNumber)
    local isGameOverClockValid = gameOverClock == nil or math.isWholeNumber(gameOverClock)
    if arePlacesValid and isGameOverClockValid and hasValidValueForEveryPlayer(performances, #places, isValidPerformance) then
      return {matchNumber = content.matchNumber, result = {places = places, performances = performances, gameOverClock = gameOverClock}}
    end
  end,
}

-- Returns the message without the private IDs in it, which let whoever reads them log in as the player
---@param messageJson string
---@return string
function ClientMessages.hidePrivateIds(messageJson)
  return (messageJson:gsub('(user_id"%s*:%s*"?)[^",}]*', "%1hidden"))
end

-- central sanitization function that picks a sanitization function based on the presence of key fields
function ClientMessages.sanitizeMessage(clientMessage)
  if clientMessage.login_request then
    return ClientMessages.sanitizeLoginRequest(clientMessage)
  elseif clientMessage.challengeUpdate then
    return ClientMessages.sanitizeChallengeUpdate(clientMessage)
  elseif clientMessage.menu_state then
    return ClientMessages.sanitizeMenuState(clientMessage.menu_state)
  elseif clientMessage.spectate_request then
    return ClientMessages.sanitizeSpectateRequest(clientMessage)
  elseif clientMessage.leaderboard_request then
    return ClientMessages.sanitizeLeaderboardRequest(clientMessage)
  elseif clientMessage.leave_room then
    return ClientMessages.sanitizeLeaveRoom(clientMessage)
  elseif clientMessage.taunt then
    return ClientMessages.sanitizeTaunt(clientMessage)
  elseif clientMessage.logout then
    return {logout = clientMessage.logout}
  elseif clientMessage.type and clientMessage.type == "roomRequest" then
    return ClientMessages.sanitizeRoomRequest(clientMessage)
  elseif clientMessage.type and clientMessage.type == "matchAbort" then
    return ClientMessages.sanitizeMatchAbort(clientMessage)
  elseif clientMessage.type and clientMessage.type == "pauseToggle" then
    return ClientMessages.sanitizePauseToggle(clientMessage)
  elseif clientMessage.type and MATCH_SANITIZERS[clientMessage.type] then
    return ClientMessages.sanitizeMatchMessage(clientMessage)
  elseif clientMessage.error_report then
    return {error_report = clientMessage.error_report}
  elseif clientMessage.bug_report then
    return {bug_report = clientMessage.bug_report}
  else
    local errorMsg = "Received an unexpected message"
    local messageJson = json.encode(clientMessage)
    if messageJson and type(messageJson) == "string" and messageJson:len() > 10000 then
      errorMsg = errorMsg .. " with " .. messageJson:len() .. " characters"
    else
      errorMsg = errorMsg .. ":\n  " .. ClientMessages.hidePrivateIds(tostring(messageJson))
    end
    logger.error(errorMsg)
    return { unknown = true}
  end
end

---@class ServerIncomingPlayerSettings
---@field cursor string?
---@field stage string?
---@field stage_is_random string?
---@field ready boolean?
---@field character string?
---@field character_is_random string?
---@field panels_dir string?
---@field level integer?
---@field ranked boolean?
---@field inputMethod InputMethod?
---@field wants_ready boolean?
---@field loaded boolean?
---@field publicId integer?
---@field levelData LevelData?
---@field wants_ranked_match boolean?

---@return {playerSettings: ServerIncomingPlayerSettings}
function ClientMessages.sanitizeMenuState(playerSettings)
  local sanitized = {}

  sanitized.character = playerSettings.character
  sanitized.character_is_random = playerSettings.character_is_random
  sanitized.inputMethod = "controller"
  if INPUT_METHODS[playerSettings.inputMethod] then
    sanitized.inputMethod = playerSettings.inputMethod
  end
  sanitized.level = playerSettings.level
  sanitized.panels_dir = playerSettings.panels_dir
  sanitized.ready = playerSettings.ready -- nil when from login
  sanitized.stage = playerSettings.stage
  sanitized.stage_is_random = playerSettings.stage_is_random
  sanitized.wants_ranked_match = playerSettings.ranked
  sanitized.loaded = playerSettings.loaded
  sanitized.wants_ready = playerSettings.wants_ready
  if playerSettings.levelData and LevelData.validate(playerSettings.levelData) then
    sanitized.levelData = playerSettings.levelData
    setmetatable(sanitized.levelData, LevelData)
  end

  return {playerSettings = sanitized}
end

---@class ServerIncomingLoginMessage
---@field playerSettings ServerIncomingPlayerSettings
---@field login_request boolean
---@field understandsPingUpdates boolean true from clients that understand pingUpdate; older clients leave it in their queue
---@field understandsLogoutRequests boolean true from clients that log out when they get a logoutRequest
---@field shouldLogOutOtherClient boolean if a client already logged in to the account should be asked to log out
---@field user_id privateUserId
---@field engine_version string
---@field release_version string the name of the client's build, "Unknown" when the client didn't send one
---@field name string
---@field save_replays_publicly ("not at all" | "anonymously" | "with my name")

---@return ServerIncomingLoginMessage
function ClientMessages.sanitizeLoginRequest(loginRequest)
  ---@type ServerIncomingLoginMessage
  local sanitized = ClientMessages.sanitizeMenuState(loginRequest)
  sanitized.login_request = true
  sanitized.user_id = loginRequest.user_id
  sanitized.engine_version = loginRequest.engine_version
  if type(loginRequest.release_version) == "string" then
    sanitized.release_version = loginRequest.release_version:sub(1, ClientMessages.RELEASE_VERSION_LENGTH_LIMIT)
  else
    sanitized.release_version = "Unknown"
  end
  sanitized.name = loginRequest.name
  sanitized.save_replays_publicly = loginRequest.save_replays_publicly
  sanitized.understandsPingUpdates = loginRequest.understandsPingUpdates == true
  sanitized.understandsLogoutRequests = loginRequest.understandsLogoutRequests == true
  sanitized.shouldLogOutOtherClient = loginRequest.shouldLogOutOtherClient == true

  return sanitized
end

function ClientMessages.sanitizeChallengeUpdate(message)
  local sanitized =
  {
    challengeUpdate =
    {
      senderId = message.challengeUpdate.senderId,
      receiverId = message.challengeUpdate.receiverId,
      gameModeId = message.challengeUpdate.gameModeId,
      challengeActive = message.challengeUpdate.challengeActive,
    }
  }

  return sanitized
end

function ClientMessages.sanitizeSpectateRequest(spectateRequest)
  local sanitized =
  {
    spectate_request =
    {
      sender = spectateRequest.spectate_request.sender,
      roomNumber = spectateRequest.spectate_request.roomNumber,
    }
  }

  return sanitized
end

function ClientMessages.sanitizeLeaderboardRequest(leaderboardRequest)
  local sanitized =
  {
    leaderboard_request = leaderboardRequest.leaderboard_request,
    -- older clients don't send leaderboardType
    gameModeId = leaderboardRequest.leaderboardType or GameModes.IDs.TWO_PLAYER_VS,
  }

  return sanitized
end

function ClientMessages.sanitizeLeaveRoom(leaveRoom)
  local sanitized =
  {
    leave_room = leaveRoom.leave_room
  }

  return sanitized
end

function ClientMessages.sanitizeTaunt(taunt)
  local sanitized =
  {
    taunt = taunt.taunt,
    type = taunt.type,
    index = taunt.index
  }

  return sanitized
end

function ClientMessages.sanitizeRoomRequest(roomRequest)
  local sanitized =
  {
    roomRequest = true,
    gameMode = roomRequest.content.gameMode
  }

  return sanitized
end

function ClientMessages.sanitizeMatchAbort(matchAbort)
  local sanitized =
  {
    roomNumber = matchAbort.recipientId,
    matchAbort = true,
  }

  return sanitized
end

function ClientMessages.sanitizePauseToggle(pauseToggle)
  local sanitized =
  {
    roomNumber = pauseToggle.recipientId,
    paused = pauseToggle.content,
    type = "pauseToggle",
  }

  return sanitized
end

-- Checks what a client reports about a match and keeps only the fields the server uses
---@param message table
---@return table # with unknown set if the report is invalid
function ClientMessages.sanitizeMatchMessage(message)
  local sanitized
  if type(message.content) == "table" and math.isWholeNumber(message.content.matchNumber) then
    sanitized = MATCH_SANITIZERS[message.type](message.content)
  end
  if not sanitized then
    logger.error("Received an invalid " .. message.type .. " message")
    return {unknown = true}
  end
  return {matchMessage = sanitized}
end

return ClientMessages
