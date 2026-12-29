local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local util = require("common.lib.util")
local GameModes = require("common.data.GameModes")

local WINDOW_SIZE = 60
local WINDOW_MARGIN = 10
local LINE_PITCH = Layout.TOUCH_TARGET_SIZE
local ALL_LEAGUES = "all"
local ACTIVE_DAYS_COUNTS = {7, 30, 90}

-- The lobby's tab of the server's leaderboard: a table of the ranked players the filters over it let through, around your own
-- line. It shows a window of the lines at a time, which follows the lines on the screen.
---@class LobbyLeaderboardTab
---@field netClient NetClient
---@field options MenuRowsTabOptions the tab as the lobby's menu shows it
---@field menuRows MenuRows? the lobby's menu, nil until it is made of the tabs
---@field leaderboard OnlineLeaderboard? nil before the server sent it
---@field lines LeaderboardLine[] the lines of the ranked players the filters let through, best first
---@field firstLine integer the place among the lines of the first line shown
---@field league string the name of the league whose players the leaderboard shows, or every league's when ALL_LEAGUES
---@field hasPickedLeague boolean whether the league shown was picked, rather than the player's own
---@overload fun(netClient: NetClient): LobbyLeaderboardTab
local LobbyLeaderboardTab = class(
---@param self LobbyLeaderboardTab
---@param netClient NetClient
function(self, netClient)
  self.netClient = netClient
  self.lines = {}
  self.firstLine = 1
  self.league = ALL_LEAGUES
  self.hasPickedLeague = false
  self.options = {title = loc("lb_leaderboard"), icon = "leaderboard", rows = {}, fixedRows = self:createFilterRows(),
                  card = ui.LeaderboardHeader({}), isTable = true, hasOneLineRows = true, textSizes = ui.MenuItem.TEXT_SIZES,
                  heading = function()
                    return not self.leaderboard and loc("lb_leaderboard_loading") or nil
                  end,
                  onEnter = function()
                    self.netClient:requestLeaderboard(GameModes.IDs.TWO_PLAYER_VS)
                  end}
end)

---@param menuRows MenuRows the lobby's menu, which has the tab
function LobbyLeaderboardTab:setMenuRows(menuRows)
  self.menuRows = menuRows
end

---@return MenuRows? # the lobby's menu while it shows the tab, nil while it shows another
function LobbyLeaderboardTab:getShownMenuRows()
  local menuRows = self.menuRows
  if menuRows and menuRows.shown == self.options then
    return menuRows
  end
  return nil
end

-- Returns the rows picking the league whose players the leaderboard shows, every league's or one's, when the server sent its
-- league ladder, and how many days ago the players' last ranked game was at most, which the config keeps, when the server sent
-- the days of their last ranked games
---@return MenuRow[]
function LobbyLeaderboardTab:createFilterRows()
  local rows = {}
  local leagueLadder = self.netClient.leagueLadder
  if leagueLadder then
    local leagueChoices = {{value = ALL_LEAGUES, text = "lb_all_leagues"}}
    for i = #leagueLadder.leagues, 1, -1 do
      local name = leagueLadder.leagues[i].name
      leagueChoices[#leagueChoices + 1] = {value = name, text = name, translate = false}
    end
    rows[#rows + 1] = ui.SettingRows.createPickerRow(loc("lb_league"), leagueChoices, function()
      return self.league
    end, function(league)
      self.league = league
      self.hasPickedLeague = true
      self:showFiltered()
    end)
  end
  local dayChoices = {}
  for i, days in ipairs(ACTIVE_DAYS_COUNTS) do
    dayChoices[i] = {value = days, text = loc("lb_last_days", days), translate = false}
  end
  dayChoices[#dayChoices + 1] = {value = 365, text = "lb_last_year"}
  dayChoices[#dayChoices + 1] = {value = 0, text = "lb_any_time"}
  rows[#rows + 1] = ui.SettingRows.createConfigPickerRow(loc("lb_last_ranked_game"), "leaderboardActiveDays", dayChoices,
                                                         function()
                                                           write_conf_file()
                                                           self:showFiltered()
                                                         end)
  return rows
end

---@return integer? # how many days ago the last ranked game of a player shown was at most, nil for every player
local function getActiveDays()
  if config.leaderboardActiveDays > 0 then
    return config.leaderboardActiveDays
  end
  return nil
end

-- Makes the tab's rows the lines the filters let through around the place, as many as it shows at most
---@param place integer
function LobbyLeaderboardTab:buildRowsAround(place)
  local count = #self.lines
  self.firstLine = util.bound(1, place - WINDOW_SIZE / 2, math.max(1, count - WINDOW_SIZE + 1))
  local rows = {}
  for linePlace = self.firstLine, math.min(count, self.firstLine + WINDOW_SIZE - 1) do
    local line = self.lines[linePlace]
    local player, rank = line.player, line.rank
    local name = player.onlinePlayer.name
    local leaguePicture = nil
    if player.leagueName then
      leaguePicture = GAME.theme:loadLeaguePicture(player.leagueName)
    end
    rows[#rows + 1] = {title = name, translate = false, isOwn = player.isOwn, createItem = function()
      return ui.LeaderboardMenuItem({rank = rank, name = name, rating = player.versusRating.rating, isOwn = player.isOwn,
                                     leaguePicture = leaguePicture, isShaded = linePlace % 2 == 0})
    end}
  end
  self.options.rows = rows
end

---@return integer? # the place among the lines of the player's own line, nil when the filters leave it out
function LobbyLeaderboardTab:findOwnLine()
  for place, line in ipairs(self.lines) do
    if line.player.isOwn then
      return place
    end
  end
  return nil
end

-- Shows the lines the filters let through: around the player's own, selected and in the middle of the screen, or from the first
-- when the filters leave it out. Does nothing until the server sent the leaderboard.
function LobbyLeaderboardTab:showFiltered()
  local leaderboard = self.leaderboard
  if not leaderboard then
    return
  end
  local leagueName = nil
  if self.league ~= ALL_LEAGUES then
    leagueName = self.league
  end
  self.lines = leaderboard:getLines(leagueName, getActiveDays())
  local ownPlace = self:findOwnLine()
  self:buildRowsAround(ownPlace or 1)
  local menuRows = self:getShownMenuRows()
  if not menuRows then
    return
  end
  menuRows:refresh()
  if #self.lines == 0 then
    return
  end
  local menu = menuRows.menu
  if ownPlace then
    local index = ownPlace - self.firstLine + 1
    menuRows:selectRowAt(index)
    menu:setScroll(0, menu.layoutRect.height / 2 - (index - 0.5) * LINE_PITCH)
  else
    menuRows:selectRowAt(1)
    menu:setScroll(0, 0)
  end
end

-- Keeps the ranked players and shows them filtered, at first to the player's own league, with their line selected. The filters
-- follow what the server sent: the league ladder, which comes with the login after the lobby opens, and the days of the last
-- ranked games.
---@param leaderboard OnlineLeaderboard
function LobbyLeaderboardTab:showLeaderboard(leaderboard)
  self.leaderboard = leaderboard
  self.options.fixedRows = self:createFilterRows()
  if not self.hasPickedLeague then
    self.league = ALL_LEAGUES
    local ownPlayer = leaderboard.ownPlayer
    if ownPlayer and ownPlayer.leagueName then
      self.league = ownPlayer.leagueName
    end
  end
  self:showFiltered()
end

-- Shows the lines around those on the screen when the screen, scrolled by the selection, a touch or the wheel, got close to an
-- end of the lines shown, keeping them where they are on the screen. A selection the lines shown left behind moves onto the
-- screen.
function LobbyLeaderboardTab:update()
  local menuRows = self:getShownMenuRows()
  if not self.leaderboard or not menuRows then
    return
  end
  local menu = menuRows.menu
  if not menu:hasCurrentLayout() then
    return
  end
  local firstLine = self.firstLine
  local lastLine = firstLine + #self.options.rows - 1
  local _, scrollY = menu:getFlowOffset()
  local topScreenLine = firstLine + math.floor(-scrollY / LINE_PITCH)
  local bottomScreenLine = math.min(lastLine, firstLine + math.ceil((menu.layoutRect.height - scrollY) / LINE_PITCH) - 1)
  local isNearTop = topScreenLine - firstLine < WINDOW_MARGIN and firstLine > 1
  local isNearBottom = lastLine - bottomScreenLine < WINDOW_MARGIN and lastLine < #self.lines
  if not (isNearTop or isNearBottom) then
    return
  end
  local selectedLine = util.bound(topScreenLine, firstLine + menu.selectedIndex - 1, bottomScreenLine)
  self:buildRowsAround(math.floor((topScreenLine + bottomScreenLine) / 2))
  menuRows:refresh()
  menu:setSelectedIndex(selectedLine - self.firstLine + 1)
  menu:setScroll(0, scrollY + (self.firstLine - firstLine) * LINE_PITCH)
end

return LobbyLeaderboardTab
