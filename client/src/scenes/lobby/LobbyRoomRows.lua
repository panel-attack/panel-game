local class = require("common.lib.class")

local ROOM_STATE_NAMES = {["character select"] = "lb_room_character_select", playing = "lb_room_playing", paused = "lb_room_paused"}
local ROOM_LINE_SEPARATOR = " · "
local COUNTDOWN_SECONDS = 3

---@param players table<PublicPlayerID, LobbyPlayer> the lobby's players
---@param publicId PublicPlayerID
---@param gameModeId GameModeID the room's mode
---@return string # the player's name with their rating in the mode, or their id when the lobby's data doesn't have them
local function getPlayerName(players, publicId, gameModeId)
  local player = players[publicId]
  if not player then
    return tostring(publicId)
  end
  local rating = player.player:getRating(gameModeId)
  if rating then
    return player.name .. " (" .. rating.rating .. ")"
  end
  return player.name
end

-- Returns a room's line: its players with their ratings in its mode and the games each has won between them, what they are
-- doing, and how long their game has run
---@param room LobbyRoomV2
---@param players table<PublicPlayerID, LobbyPlayer> the lobby's players
---@param serverTimeDelta number how many seconds this clock is ahead of the server's
---@return string
local function createRoomLine(room, players, serverTimeDelta)
  local names = {}
  for i, publicId in ipairs(room.players) do
    names[i] = getPlayerName(players, publicId, room.gameModeId)
  end
  local players = table.concat(names, " " .. loc("vs") .. " ")
  if #names == 2 and room.wins and room.wins[1] and room.wins[2] then
    players = names[1] .. " " .. room.wins[1] .. " – " .. room.wins[2] .. " " .. names[2]
  end
  local stateName = ROOM_STATE_NAMES[room.state]
  local stateText = tostring(room.state)
  if stateName then
    stateText = loc(stateName)
  end
  local parts = {players, stateText}
  if room.state == "playing" and room.gameStartTime then
    local seconds = math.max(0, os.difftime(to_UTC(os.time()), os.time(room.gameStartTime)) - COUNTDOWN_SECONDS
                                - serverTimeDelta)
    parts[#parts + 1] = string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
  end
  return table.concat(parts, ROOM_LINE_SEPARATOR)
end

-- The lobby's rooms as rows under a heading, each spectating its room, whose playing games' times go on while they show
---@class LobbyRoomRows
---@field netClient NetClient
---@field rows table<integer, MenuRow> the rows of the rooms, by room number
---@field rooms table<integer, LobbyRoomV2> the rooms the rows show, by room number
---@field players table<PublicPlayerID, LobbyPlayer> the lobby's players the rooms' lines name
---@field timesShownAt number? the os.time the playing rooms' lines were last written at
---@overload fun(netClient: NetClient): LobbyRoomRows
local LobbyRoomRows = class(
---@param self LobbyRoomRows
---@param netClient NetClient
function(self, netClient)
  self.netClient = netClient
  self.rows = {}
  self.rooms = {}
  self.players = {}
end)

-- Returns the rows of the lobby's rooms by their numbers, the first under a heading
---@param lobbyData PersonalizedLobbyDataV2
---@return MenuRow[]
function LobbyRoomRows:createRows(lobbyData)
  self.rows = {}
  self.rooms = {}
  self.players = lobbyData.players
  local roomNumbers = {}
  for _, room in pairs(lobbyData.rooms) do
    roomNumbers[#roomNumbers + 1] = room.roomNumber
    self.rooms[room.roomNumber] = room
  end
  table.sort(roomNumbers)
  local rows = {}
  for i, roomNumber in ipairs(roomNumbers) do
    local room = self.rooms[roomNumber]
    rows[i] = {title = createRoomLine(room, self.players, self.netClient.serverTimeDelta), translate = false,
               key = "room" .. roomNumber, open = function()
      self.netClient:requestSpectate(roomNumber)
    end}
    if i == 1 then
      rows[i].heading = loc("lb_spectate")
    end
    self.rows[roomNumber] = rows[i]
  end
  return rows
end

-- Writes the playing rooms' lines on the lobby's menu again once a second, as their games' times go on, the only part of a line that
-- changes without new lobby data
---@param menuRows MenuRows
function LobbyRoomRows:showTimes(menuRows)
  local now = os.time()
  if now == self.timesShownAt then
    return
  end
  self.timesShownAt = now
  for roomNumber, row in pairs(self.rows) do
    local room = self.rooms[roomNumber]
    if room.state == "playing" then
      row.title = createRoomLine(room, self.players, self.netClient.serverTimeDelta)
      local item = menuRows:findItem(row)
      if item then
        item.title:setText(row.title, nil, false)
      end
    end
  end
end

return LobbyRoomRows
