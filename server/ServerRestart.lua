local class = require("common.lib.class")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local FileIO = require("server.FileIO")

local WHEN_IDLE_FILE_NAME = "restartWhenIdle"
local NOW_FILE_NAME = "restartNow"
local BLOCK_ROOMS_FILE_NAME = "blockNewRooms"
local NO_ROOMS_FILE_NAME = "noRoomsOpen"

-- Restarts the server when a file in its folder asks for it: opens no new rooms until the last open one closes, which it has
-- them do after MAX_ROOM_WAIT_SECONDS, then tells everyone and has the process exit, for whatever keeps the server running to start it again.
-- server/README.md says how to ask for one.
---@class ServerRestart
---@field server Server
---@field whenIdlePath string the file that asks for a restart once no room is open
---@field nowPath string the file that asks for a restart that closes the open rooms
---@field blockRoomsPath string the file that asks for no new rooms, without a restart
---@field noRoomsPath string the file that says that no room is open while new ones are blocked
---@field blockedSince integer? since when no new rooms can open, nil while they can
---@field startTime integer? when players were told of the restart, nil until then
---@field hasDisconnectedPlayers boolean
---@field hasToldPlayers boolean if everyone had the time to hear of the restart
---@overload fun(server: Server, folder: string): ServerRestart
local ServerRestart = class(
---@param self ServerRestart
---@param server Server
---@param folder string where the request files appear
function(self, server, folder)
  self.server = server
  self.whenIdlePath = folder .. "/" .. WHEN_IDLE_FILE_NAME
  self.nowPath = folder .. "/" .. NOW_FILE_NAME
  self.blockRoomsPath = folder .. "/" .. BLOCK_ROOMS_FILE_NAME
  self.noRoomsPath = folder .. "/" .. NO_ROOMS_FILE_NAME
  self.blockedSince = nil
  self.startTime = nil
  self.hasDisconnectedPlayers = false
  self.hasToldPlayers = false
  self:removeLeftOverFiles()
end)

ServerRestart.WHEN_IDLE_FILE_NAME = WHEN_IDLE_FILE_NAME
ServerRestart.NOW_FILE_NAME = NOW_FILE_NAME
ServerRestart.BLOCK_ROOMS_FILE_NAME = BLOCK_ROOMS_FILE_NAME
ServerRestart.NO_ROOMS_FILE_NAME = NO_ROOMS_FILE_NAME
ServerRestart.MESSAGE = "The server is restarting and will be back in a moment."
ServerRestart.NO_ROOMS_MESSAGE = "The server is about to restart, so no new games can start until it is back."
ServerRestart.MAX_ROOM_WAIT_SECONDS = 30 * 60
-- Closing a connection right after sending on it can make the client's system drop what it hasn't read yet
ServerRestart.DISCONNECT_DELAY_SECONDS = 2
-- Leaves the disconnected clients time to log in again and be told that the server is restarting
ServerRestart.EXIT_DELAY_SECONDS = 7

-- Moves the restart along: blocks new rooms while asked to, starts the restart once it can, then disconnects the players
---@param currentTime integer
function ServerRestart:update(currentTime)
  local startTime = self.startTime
  if not startTime then
    self:updateBlockedRooms(currentTime)
    if self:claimRequest(currentTime) then
      self:beginRestart(currentTime)
    end
    return
  end

  if not self.hasDisconnectedPlayers and currentTime - startTime >= self.DISCONNECT_DELAY_SECONDS then
    self:disconnectPlayers()
  end
  self.hasToldPlayers = currentTime - startTime >= self.EXIT_DELAY_SECONDS
end

-- Returns whether the restart has begun, from when on the server takes no logins
---@return boolean
function ServerRestart:isUnderWay()
  return self.startTime ~= nil
end

-- Returns whether a room that opens now has to close again
---@return boolean
function ServerRestart:isBlockingRooms()
  return self.blockedSince ~= nil or self:isUnderWay()
end

-- Returns whether the process should end, which is what restarts the server
---@return boolean
function ServerRestart:shouldExit()
  return self.hasToldPlayers
end

---@return boolean
function ServerRestart:isAnyRoomOpen()
  return next(self.server.rooms) ~= nil
end

-- Returns whether the open rooms had all the time to close that they get
---@param currentTime integer
---@return boolean
function ServerRestart:isRoomWaitOver(currentTime)
  local blockedSince = self.blockedSince
  return blockedSince ~= nil and currentTime - blockedSince >= self.MAX_ROOM_WAIT_SECONDS
end

-- Blocks new rooms for as long as a file asks for it, tells the lobby when that changes, and reports when no room is open to
-- the one who asked for the block
---@param currentTime integer
function ServerRestart:updateBlockedRooms(currentTime)
  local isBlockRequested = FileIO.fileExists(self.blockRoomsPath)
  local hasBlockedRooms = isBlockRequested or FileIO.fileExists(self.whenIdlePath)
  if hasBlockedRooms ~= self:isBlockingRooms() then
    self.blockedSince = nil
    if hasBlockedRooms then
      self.blockedSince = currentTime
    end
    self.server:setLobbyChanged()
  end

  if isBlockRequested and self:isRoomWaitOver(currentTime) then
    self:closeRooms(self.NO_ROOMS_MESSAGE)
  end

  local isReported = FileIO.fileExists(self.noRoomsPath)
  local shouldReport = isBlockRequested and not self:isAnyRoomOpen()
  if shouldReport and not isReported then
    self:createNoRoomsReport()
  elseif isReported and not shouldReport then
    self:removeFile(self.noRoomsPath)
  end
end

function ServerRestart:createNoRoomsReport()
  local file, reason = io.open(self.noRoomsPath, "w")
  if file then
    file:close()
  else
    logger.error("Can't report that no room is open: " .. tostring(reason))
  end
end

-- Takes away the request that can be acted on now, which tells the one who asked that the restart has begun.
-- A request withdrawn before it is taken away counts as never made.
---@param currentTime integer
---@return boolean # if there was such a request
function ServerRestart:claimRequest(currentTime)
  if FileIO.fileExists(self.nowPath) then
    return self:removeFile(self.nowPath)
  end
  local canRestart = not self:isAnyRoomOpen() or self:isRoomWaitOver(currentTime)
  if canRestart and FileIO.fileExists(self.whenIdlePath) then
    return self:removeFile(self.whenIdlePath)
  end
  return false
end

---@param path string
---@return boolean # if the file was there and is gone now
function ServerRestart:removeFile(path)
  local isRemoved, reason = os.remove(path)
  if not isRemoved then
    logger.error("Can't remove a restart file: " .. tostring(reason))
  end
  return isRemoved == true
end

-- Forgets what was asked of the server before it started, as it has just restarted
function ServerRestart:removeLeftOverFiles()
  for _, path in ipairs({self.whenIdlePath, self.nowPath, self.blockRoomsPath, self.noRoomsPath}) do
    if FileIO.fileExists(path) then
      self:removeFile(path)
    end
  end
end

---@param currentTime integer
function ServerRestart:beginRestart(currentTime)
  logger.info("Restarting as requested, with " .. tableUtils.length(self.server.rooms) .. " room(s) open")
  self.startTime = currentTime
  self:closeRooms(self.MESSAGE)
end

-- Closes every room, telling the people in it why
---@param reason string
function ServerRestart:closeRooms(reason)
  local rooms = {}
  for _, room in pairs(self.server.rooms) do
    rooms[#rooms + 1] = room
  end
  for _, room in ipairs(rooms) do
    self.server:closeRoom(room, reason)
  end
end

-- Closes the players' connections. Their clients log in again right away, and the denial of that login has them wait for the
-- restart; clients from before that show its reason, the only way to tell a player in their lobby anything.
function ServerRestart:disconnectPlayers()
  self.hasDisconnectedPlayers = true
  local connections = {}
  for connection in pairs(self.server.connectionToPlayer) do
    connections[#connections + 1] = connection
  end
  for _, connection in ipairs(connections) do
    self.server:closeConnection(connection, self.MESSAGE)
  end
end

return ServerRestart
