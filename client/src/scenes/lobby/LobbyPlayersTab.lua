local ui = require("client.src.ui")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local GameModes = require("common.data.GameModes")
local LobbyRoomRows = require("client.src.scenes.lobby.LobbyRoomRows")
local ChallengeOverlay = require("client.src.scenes.lobby.ChallengeOverlay")

local WELCOME_SECONDS = 5
local PLAYER_ROW_TEXT_SIZES = {title = ui.MenuItem.TEXT_SIZES.title, subtitle = ui.MenuItem.TEXT_SIZES.subtitle, icon = 32}

---@param challenges table<PublicPlayerID, table<GameModeID, boolean>>
---@param publicId PublicPlayerID
---@return boolean # whether any challenge between the player and the one of the id is standing
local function isChallengeStanding(challenges, publicId)
  for _, isStanding in pairs(challenges[publicId] or {}) do
    if isStanding then
      return true
    end
  end
  return false
end

---@param player LobbyPlayer
---@return integer? # nil for a player without a versus rating
local function getVersusRating(player)
  local versusRating = player.player:getRating(GameModes.IDs.TWO_PLAYER_VS)
  return versusRating and versusRating.rating
end

-- Returns whether the first player is listed before the second: by versus rating, highest first, then those without one by
-- name, then by id
---@param players table<PublicPlayerID, LobbyPlayer>
---@param first PublicPlayerID
---@param second PublicPlayerID
---@return boolean
local function isListedBefore(players, first, second)
  local firstRating = getVersusRating(players[first])
  local secondRating = getVersusRating(players[second])
  if firstRating ~= secondRating then
    if firstRating and secondRating then
      return firstRating > secondRating
    end
    return firstRating ~= nil
  end
  local firstName, secondName = players[first].name, players[second].name
  if firstName ~= secondName then
    return firstName < secondName
  end
  return first < second
end

-- The lobby's tab of the players not in a room and the rooms, under a note from the lobby. Opening a player shows a card of
-- what they can be challenged to over the lobby.
---@class LobbyPlayersTab
---@field options MenuRowsTabOptions the tab as the lobby's menu shows it
---@field menuRows MenuRows? the lobby's menu, nil until it is made of the tabs
---@field netClient NetClient
---@field localPlayer Player you, whose own row is among the players
---@field screen UiElement the root of the lobby's scene, which the challenges show over
---@field challengeOverlay ChallengeOverlay? the challenges of that player, closed once a back took them away
---@field roomRows LobbyRoomRows the rows of the rooms under the players
---@field lobbyMessage string the note over the players: the server's welcome until a while after logging in
---@field shownHeading string? the note over the players the tab was last shown with
---@overload fun(netClient: NetClient, localPlayer: Player, screen: UiElement): LobbyPlayersTab
local LobbyPlayersTab = class(
---@param self LobbyPlayersTab
---@param netClient NetClient
---@param localPlayer Player
---@param screen UiElement
function(self, netClient, localPlayer, screen)
  self.netClient = netClient
  self.localPlayer = localPlayer
  self.screen = screen
  self.lobbyMessage = loc("lb_select_player")
  self.roomRows = LobbyRoomRows(netClient)
  self.options = {title = loc("lb_players"), icon = "multiplayer", rows = {}, hasOneLineRows = true,
                  textSizes = PLAYER_ROW_TEXT_SIZES, heading = function()
                    return self:getHeading()
                  end}
end)

---@param menuRows MenuRows the lobby's menu, which has the tab
function LobbyPlayersTab:setMenuRows(menuRows)
  self.menuRows = menuRows
end

---@return MenuRows? # the lobby's menu while it shows the tab, nil while it shows another
function LobbyPlayersTab:getShownMenuRows()
  local menuRows = self.menuRows
  if menuRows and menuRows.shown == self.options then
    return menuRows
  end
  return nil
end

-- Returns the row of a player in the lobby beside the picture of their league, their rating shimmering over its circle. Another
-- player's opens their challenges, its badge saying who challenged whom; yours is highlighted, and the selection passes over it.
---@param lobbyData PersonalizedLobbyDataV2
---@param publicId PublicPlayerID
---@return MenuRow
function LobbyPlayersTab:createPlayerRow(lobbyData, publicId)
  local player = lobbyData.players[publicId]
  local rating = getVersusRating(player)
  local leagueName = self.netClient:getLeagueName(rating)
  local row = {title = player.name, translate = false, key = "player" .. publicId, keepsIconRoom = true}
  if leagueName then
    row.iconImage = GAME.theme:loadLeaguePicture(leagueName)
  end
  if rating then
    row.createIconCaption = function()
      return ui.LeagueRatingCaption({rating = rating, leagueName = leagueName})
    end
  end
  if publicId == self.localPlayer.publicId then
    row.isOwn = true
    row.isSelectable = false
    return row
  end
  row.open = function()
    self:showChallenges(publicId)
  end
  if isChallengeStanding(lobbyData.incomingChallenges, publicId) then
    row.badge = loc("lb_received")
    row.isBadgeHighlighted = true
  elseif isChallengeStanding(lobbyData.outgoingChallenges, publicId) then
    row.badge = loc("lb_request")
    row.isBadgeDashed = true
  end
  return row
end

-- Makes the tab's rows the players not in a room by their rating, you among them so the players above and below you show, then
-- the rooms
---@param lobbyData PersonalizedLobbyDataV2
function LobbyPlayersTab:buildLobbyRows(lobbyData)
  local rows = {}
  local publicIds = {}
  local othersCount = 0
  for publicId, player in pairs(lobbyData.players) do
    if not player.roomNumber then
      publicIds[#publicIds + 1] = publicId
      if publicId ~= self.localPlayer.publicId then
        othersCount = othersCount + 1
      end
    end
  end
  table.sort(publicIds, function(first, second)
    return isListedBefore(lobbyData.players, first, second)
  end)
  for _, publicId in ipairs(othersCount > 0 and publicIds or {}) do
    rows[#rows + 1] = self:createPlayerRow(lobbyData, publicId)
  end
  for _, roomRow in ipairs(self.roomRows:createRows(lobbyData)) do
    rows[#rows + 1] = roomRow
  end
  self.options.rows = rows
end

-- Lists the lobby anew and shows it while the tab is shown, keeping the selected row. The challenges showing follow it, and close
-- when their player leaves the lobby or goes into a room.
---@param lobbyData PersonalizedLobbyDataV2
function LobbyPlayersTab:showLobby(lobbyData)
  self:buildLobbyRows(lobbyData)
  local menuRows = self:getShownMenuRows()
  if menuRows then
    menuRows:refresh()
  end
  local challengeOverlay = self.challengeOverlay
  if challengeOverlay and not challengeOverlay.isClosed then
    local player = lobbyData.players[challengeOverlay.publicId]
    if player and not player.roomNumber then
      challengeOverlay:showLobby(lobbyData)
    else
      self:closeChallenges()
    end
  end
end

-- Shows the card of what the player can be challenged to over the lobby until a back takes it away
---@param publicId PublicPlayerID
function LobbyPlayersTab:showChallenges(publicId)
  local challengeOverlay = ChallengeOverlay(self.netClient, self.localPlayer, self.netClient.lobbyDataV2, publicId)
  self.challengeOverlay = challengeOverlay
  challengeOverlay:show(self.screen)
end

---@return boolean # whether a player's challenges show over the lobby
function LobbyPlayersTab:hasChallengesShowing()
  local challengeOverlay = self.challengeOverlay
  return challengeOverlay ~= nil and not challengeOverlay.isClosed
end

-- Takes the challenges showing away, picking none
function LobbyPlayersTab:closeChallenges()
  local challengeOverlay = self.challengeOverlay
  if challengeOverlay and not challengeOverlay.isClosed then
    challengeOverlay:takeAway()
  end
end

-- Shows the server's welcome over the players until a while after logging in
---@param message string
function LobbyPlayersTab:showWelcome(message)
  self.lobbyMessage = message:gsub("\n", " ")
end

---@return string # the note over the players: what logging in has got to, the server's welcome, then what to do in the lobby
function LobbyPlayersTab:getHeading()
  if self.netClient:isLoggingIn() then
    return self.netClient.loginState or loc("lb_login")
  end
  return self.lobbyMessage
end

-- Shows the note over the players again when it changed: what logging in has got to, or the server's welcome turning into what
-- to do in the lobby once it has shown a while
function LobbyPlayersTab:showHeading()
  if not self.netClient:isLoggingIn() and GAME.timer > self.netClient.loginTime + WELCOME_SECONDS then
    local messageKey = "lb_select_player"
    if tableUtils.length(self.netClient.lobbyDataV2.players) <= 1 then
      messageKey = "lb_alone"
    end
    self.lobbyMessage = loc(messageKey)
  end
  local heading = self:getHeading()
  if heading ~= self.shownHeading then
    self.shownHeading = heading
    local menuRows = self:getShownMenuRows()
    if menuRows then
      menuRows:refresh()
    end
  end
end

-- Keeps the note over the players and the playing rooms' times current while the tab shows
function LobbyPlayersTab:update()
  self:showHeading()
  local menuRows = self:getShownMenuRows()
  if menuRows then
    self.roomRows:showTimes(menuRows)
  end
end

return LobbyPlayersTab
