local class = require("common.lib.class")
local ClientMessages = require("common.network.ClientProtocol")
local save = require("client.src.save")

local LOGIN_RETRY_SECONDS = 1
-- Must stay above the server's TIME_OUT in Connection, so that a client can log in again after losing its connection
local OTHER_CLIENT_LOGOUT_LIMIT_SECONDS = 15
local RESTART_RETRY_SECONDS = 3
local RESTART_LIMIT_SECONDS = 5 * 60

-- abstraction level function
-- returns things as a parameter list so the API in ClientProtocol can be more explicit about which parameters it expects
--  (which it cannot if things are passed as tables)
local function toLoginData(configuration, localPlayer, shouldLogOutOtherClient)
  local ps = localPlayer.settings
  local c = configuration
  return
    c.name,
    ps.level,
    ps.inputMethod,
    ps.panels,
    ps.selectedCharacterId,
    ps.characterId,
    ps.selectedStageId,
    ps.stageId,
    ps.wantsRanked,
    c.save_replays_publicly,
    GAME:releaseVersionName(),
    shouldLogOutOtherClient
end

-- Yields the progress message until the response is in or timed out
---@param response table
---@param progressMessage string
---@return table? # the server's answer, nil when it timed out
local function awaitResponse(response, progressMessage)
  local status, value = response:tryGetValue()
  while status == "waiting" do
    coroutine.yield(progressMessage)
    status, value = response:tryGetValue()
  end
  return value
end

-- Asks for the login again for as long as another client of the account is logged in, up to a limit, and returns the last answer.
-- A login by the player has the server ask that client to log out; a reconnect only waits, as the player may have moved on to it.
---@param tcpClient TcpClient
---@param userId privateUserId
---@param isReconnect boolean?
---@param progressMessage string
---@return table? # the server's answer, nil when it timed out
local function requestLogin(tcpClient, userId, isReconnect, progressMessage)
  local deadline = love.timer.getTime() + OTHER_CLIENT_LOGOUT_LIMIT_SECONDS
  while true do
    local request = ClientMessages.requestLogin(userId, toLoginData(config, GAME.localPlayer, not isReconnect))
    local answer = awaitResponse(tcpClient:sendRequest(request), progressMessage)
    if not answer or not answer.isAccountInUse or love.timer.getTime() >= deadline then
      return answer
    end
    if not isReconnect then
      progressMessage = loc("lb_waiting_for_logout")
    end
    local nextRequestTime = love.timer.getTime() + LOGIN_RETRY_SECONDS
    while love.timer.getTime() < nextRequestTime do
      coroutine.yield(progressMessage)
    end
  end
end

-- Logs in over the connection the tcp client has
---@param tcpClient TcpClient
---@param ip string the address the account's user id is saved under
---@param isReconnect boolean?
---@param progressMessage string
---@return LoginResult
local function logInOverConnection(tcpClient, ip, isReconnect, progressMessage)
  local result = {loggedIn = false, message = ""}
  local response = tcpClient:sendRequest(ClientMessages.requestVersionCompatibilityCheck())
  local compatibility = awaitResponse(response, progressMessage)

  if not compatibility then
    result.message = loc("nt_conn_timeout")
    result.isUnanswered = true
    return result
  elseif not compatibility.versionCompatible then
    result.message = loc("nt_ver_err")
    return result
  end

  local userId = save.read_user_id_file(ip)
  if not userId then
    userId = "need a new user id"
  end

  local answer = requestLogin(tcpClient, userId, isReconnect, progressMessage)

  if not answer then
    result.message = loc("nt_conn_timeout")
    result.isUnanswered = true
  elseif answer.login_successful then
    result.loggedIn = true
    if answer.new_user_id then
      save.write_user_id_file(answer.new_user_id, GAME.connected_server_ip)
      result.message = loc("lb_user_new", config.name)
    elseif answer.name_changed then
      result.message = loc("lb_user_update", answer.old_name, answer.new_name)
    else
      result.message = loc("lb_welcome_back", config.name)
    end
    if answer.server_notice then
      result.message = result.message .. "\n" .. (answer.server_notice:gsub("\\n", "\n"))
    end
    if answer.publicId then
      GAME.localPlayer.publicId = answer.publicId
    end
    result.serverTime = answer.serverTime
    result.leagueRanges = answer.leagueRanges
  elseif answer.isAccountInUse and not isReconnect then
    result.message = loc("lb_logout_failed")
  else
    result.isServerRestarting = answer.isServerRestarting
    result.message = loc("lb_error_msg") .. "\n" .. answer.reason
    if answer.ban_duration then
      result.message = result.message .. "\n" .. answer.ban_duration
    end
  end
  return result
end

-- Connects and logs in again every few seconds until the restarted server answers, for as long as a restart may take
---@param tcpClient TcpClient still connected to the server that is about to restart
---@param ip string
---@param port integer
---@param isReconnect boolean?
---@return LoginResult
local function logInAfterRestart(tcpClient, ip, port, isReconnect)
  local progressMessage = loc("lb_server_restarting")
  local address = tcpClient:getServerAddress() or ip
  local deadline = love.timer.getTime() + RESTART_LIMIT_SECONDS
  tcpClient:resetNetwork()
  while love.timer.getTime() < deadline do
    local nextTryTime = love.timer.getTime() + RESTART_RETRY_SECONDS
    while love.timer.getTime() < nextTryTime do
      coroutine.yield(progressMessage)
    end
    tcpClient:startConnecting(address, port)
    local connectDeadline = love.timer.getTime() + RESTART_RETRY_SECONDS
    local isConnected = tcpClient:finishConnecting()
    while not isConnected and love.timer.getTime() < connectDeadline do
      coroutine.yield(progressMessage)
      isConnected = tcpClient:finishConnecting()
    end
    if isConnected then
      local result = logInOverConnection(tcpClient, ip, isReconnect, progressMessage)
      if not result.isServerRestarting and not result.isUnanswered then
        return result
      end
    end
    tcpClient:resetNetwork()
  end
  return {loggedIn = false, message = loc("lb_restart_too_long")}
end

-- returns the result of the login with a message to display for the user
-- not meant to be called directly as it may block update for a good while, hence local, use the LoginRoutine instead!
---@param loginRoutine LoginRoutine
---@return LoginResult
local function login(loginRoutine)
  local tcpClient, ip, port, isReconnect = loginRoutine.tcpClient, loginRoutine.ip, loginRoutine.port, loginRoutine.isReconnect
  if not tcpClient:connectToServer(ip, port) then
    return {loggedIn = false, message = loc("ss_could_not_connect")}
  end
  GAME.connected_server_ip = ip
  GAME.connected_server_port = port

  local result = logInOverConnection(tcpClient, ip, isReconnect, loc("lb_login"))
  if result.isServerRestarting then
    loginRoutine.isServerRestarting = true
    result = logInAfterRestart(tcpClient, ip, port, isReconnect)
  end
  return result
end

---@class LoginResult
---@field loggedIn boolean
---@field message string what to tell the player
---@field isServerRestarting boolean? if the login was denied since the server is about to restart
---@field isUnanswered boolean? if the server took the connection but never answered
---@field serverTime integer?
---@field leagueRanges table[]?

-- A wrapper class around the login process
-- Allows to advance the login process bit by bit via calling progress
---@class LoginRoutine
---@field tcpClient TcpClient
---@field routine thread
---@field ip string
---@field port integer
---@field isReconnect boolean? if the client logs in again by itself after losing its connection, rather than the player logging in
---@field isServerRestarting boolean if the login waits for the server to come back from a restart, without a connection at times
---@overload fun(tcpClient: TcpClient, ip: string, port: integer, isReconnect: boolean?): LoginRoutine
local LoginRoutine = class(
---@param self LoginRoutine
function(self, tcpClient, ip, port, isReconnect)
  self.tcpClient = tcpClient
  self.routine = coroutine.create(login)
  self.ip = ip
  self.port = port
  self.isReconnect = isReconnect
  self.isServerRestarting = false
end)

-- returns false and the current progress of the login process as a string message while in progress
-- returns true and a result table {loggedIn = val, message = "msg"} when finishing and on further queries
function LoginRoutine:progress()
  if coroutine.status(self.routine) == "dead" then
    return true, self.result
  else
    local success, status = coroutine.resume(self.routine, self)
    if success then
      if type(status) == "table" then
        self.result = status
        if self.result.loggedIn == false then
          self.tcpClient:resetNetwork()
        end
        return true, status
      else
        self.status = status
        return false, status
      end
    else
      GAME.crashTrace = debug.traceback(self.routine)
      error(status)
    end
  end
end


return LoginRoutine