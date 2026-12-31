local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local InputSource = require("client.src.input.InputSource")
local LobbyPlayersTab = require("client.src.scenes.lobby.LobbyPlayersTab")
local LobbySinglePlayerTab = require("client.src.scenes.lobby.LobbySinglePlayerTab")
local LobbyLeaderboardTab = require("client.src.scenes.lobby.LobbyLeaderboardTab")

local PLAYERS_TAB_INDEX = 1

-- Online's lobby: tabs of the players and rooms in the lobby, the single player modes played on the server, and the leaderboard.
-- It logs in when it opens and again when the connection drops, passes what the server sends to its tabs, and logs out when it
-- is left.
---@class LobbyScene : Scene
---@field page MenuPage
---@field menuRows MenuRows the tabs
---@field playersTab LobbyPlayersTab
---@field singlePlayerTab MenuRowsTabOptions
---@field leaderboardTab LobbyLeaderboardTab
---@field isReconnectPending boolean? if the connection dropped unintentionally and the lobby logs back in on its next update
---@overload fun(sceneParams: {serverIp: string?, serverPort: integer?}): LobbyScene
local LobbyScene = class(
function(self, sceneParams)
  self.music = {"main"}
  self:setMenuBackground()
  self.playersTab = LobbyPlayersTab(GAME.netClient, GAME.localPlayer, self.uiRoot)
  self.leaderboardTab = LobbyLeaderboardTab(GAME.netClient)
  self.singlePlayerTab = LobbySinglePlayerTab.createOptions(GAME.netClient, GAME.localPlayer)
  self.menuRows = ui.MenuRows({translate = false,
                               tabs = {self.playersTab.options, self.singlePlayerTab, self.leaderboardTab.options}})
  self.playersTab:setMenuRows(self.menuRows)
  self.leaderboardTab:setMenuRows(self.menuRows)
  local page = ui.MenuPage({content = self.menuRows, onBack = function()
    self:exit()
  end})
  self:showPage(page)
  self.uiRoot:focusChild(page, InputSource.anyPlayer)
  self:load(sceneParams)
end, Scene)

LobbyScene.name = "LobbyScene"

---@return string
function LobbyScene:getTitle()
  return loc("menu_online")
end

-- Shows the lobby as it is now on coming back to it
function LobbyScene:refresh()
  self.menuRows:refresh()
end

-- Logs in unless the net client is connected already, listens to the server, and lists who is in the lobby
---@param sceneParams {serverIp: string?, serverPort: integer?}
function LobbyScene:load(sceneParams)
  if not GAME.netClient:isConnected() and sceneParams.serverIp then
    GAME.netClient:login(sceneParams.serverIp, sceneParams.serverPort)
  end

  GAME.netClient:connectSignal("lobbyStateV2Update", self, self.onLobbyStateUpdate)
  GAME.netClient:connectSignal("clientDisconnected", self, self.onDisconnect)
  GAME.netClient:connectSignal("leaderboardUpdate", self, self.onLeaderboardUpdate)
  GAME.netClient:connectSignal("loginFinished", self, self.onLoginFinish)
  GAME.netClient:connectSignal("loggedOutByServer", self, self.onLogoutByServer)
  self.playersTab:buildLobbyRows(GAME.netClient.lobbyDataV2)
  self:showLoginState()
end

-- Stops hearing from the server, so a lobby that was left never acts on the stack again
function LobbyScene:onLeave()
  GAME.netClient:disconnectSubscriber(self)
end

-- Logs out and goes back to the screen the lobby was opened from
function LobbyScene:exit()
  GAME.netClient:logout()
  GAME.navigationStack:pop()
end

---@param lobbyData PersonalizedLobbyDataV2
function LobbyScene:onLobbyStateUpdate(lobbyData)
  self.playersTab:showLobby(lobbyData)
  if self.menuRows.shown == self.singlePlayerTab then
    self.menuRows:refreshHeading()
  end
end

---@param leaderboard OnlineLeaderboard
function LobbyScene:onLeaderboardUpdate(leaderboard)
  self.leaderboardTab:showLeaderboard(leaderboard)
end

-- Shows the server's welcome, or leaves the lobby, from whichever of its menus is shown, with the reason the login failed
---@param result {loggedIn: boolean, message: string}
function LobbyScene:onLoginFinish(result)
  if result.loggedIn then
    self.playersTab:showWelcome(result.message)
  else
    local messageTransition = MessageTransition(love.timer.getTime(), 5, result.message, false)
    GAME.navigationStack:popFrom(self, messageTransition)
  end
end

-- Leaves the lobby, from whichever scene over it is shown, saying that the account logged in elsewhere
function LobbyScene:onLogoutByServer()
  GAME.navigationStack:popFrom(self, MessageTransition(love.timer.getTime(), 5, "lb_logged_in_elsewhere"))
end

-- An unintended disconnect logs back in on the lobby's next update, which only runs while the lobby is the active scene.
-- A room's scene returns to the lobby on the same disconnect, so this always reconnects once that transition finishes.
---@param voluntary boolean
function LobbyScene:onDisconnect(voluntary)
  self.isReconnectPending = not voluntary
end

-- Takes no presses or touches but back until logging in is through, so back gives up the login, and takes away the challenges of a
-- player who may not be in the lobby the login finds. The players' tab, whose note says how far the login is, shows while the
-- server restarts.
function LobbyScene:showLoginState()
  local isLoggingIn = GAME.netClient:isLoggingIn()
  if self.page.bodyArea.isEnabled == isLoggingIn then
    self.page:setBodyEnabled(not isLoggingIn)
  end
  if isLoggingIn then
    self.playersTab:closeChallenges()
  end
  local tabs = self.menuRows.tabs
  if tabs and tabs:getPickedIndex() ~= PLAYERS_TAB_INDEX and GAME.netClient:isWaitingForServerRestart() then
    tabs:pickTabBeside(PLAYERS_TAB_INDEX - tabs:getPickedIndex())
  end
end

function LobbyScene:updateSelf(dt)
  if self.isReconnectPending then
    self.isReconnectPending = false
    GAME.netClient:login(GAME.connected_server_ip, GAME.connected_server_port, true)
  end
  self:showLoginState()
  self.playersTab:update()
  self.leaderboardTab:update()
end

return LobbyScene
