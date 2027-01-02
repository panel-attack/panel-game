local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local DebugSettings = require("client.src.debug.DebugSettings")
local PuzzleMenuScene = require("client.src.scenes.PuzzleMenuScene")
local MatchSetupScene = require("client.src.scenes.MatchSetupScene")
local TrainingMenuScene = require("client.src.scenes.TrainingMenuScene")
local ChallengeModeMenuScene = require("client.src.scenes.ChallengeModeMenuScene")
local LobbyScene = require("client.src.scenes.LobbyScene")
local ReplayBrowserScene = require("client.src.scenes.ReplayBrowserScene")
local InputConfigMenuScene = require("client.src.scenes.InputConfigMenuScene")
local SetNameMenuScene = require("client.src.scenes.SetNameMenuScene")
local MenuScene = require("client.src.scenes.MenuScene")
local SettingsPages = require("client.src.scenes.SettingsPages")
local ModManagementScene = require("client.src.scenes.ModManagementScene")
local VersionLabels = require("client.src.scenes.components.VersionLabels")
local playerName = require("common.lib.playerName")
local InputSource = require("client.src.input.InputSource")

local MAX_LOCAL_PLAYERS = 4

-- Scene for the main menu: Home, whose rows open the menus below it, each a menu scene it owns, over the menu background, with
-- the version in the bottom right corner of each
---@class MainMenuScene : Scene
---@field settingsState SettingsState what Settings' pages keep while they aren't shown, such as the release stream picked
---@field page MenuPage
---@field menuRows MenuRows Home
local MainMenuScene = class(function(self, sceneParams)
  self:setMenuBackground()
  self.music = {"main"}
  self.settingsState = {}
  self.menuRows = ui.MenuRows({rows = function()
    return self:createHomeRows()
  end})
  local page = ui.MenuPage({content = self.menuRows, onBack = function()
    self:goBackFromHome()
  end})
  self:showPage(page)
  self.uiRoot:focusChild(page, InputSource.anyPlayer)
  self:addOverlaysTo(self)
end, Scene)

MainMenuScene.name = "MainMenuScene"
MainMenuScene.acceptsDroppedReplay = true

-- Opens a new replay browser showing the dropped replay over the menu shown
---@param replay ReplayV3
---@param fileName string
function MainMenuScene:openDroppedReplay(replay, fileName)
  GAME.navigationStack:push(ReplayBrowserScene({replay = replay, filename = fileName}))
end

-- Makes a local battle room of the mode and returns the scene that sets up its matches
---@param gameMode GameMode
---@return Scene? # nil when the battle room couldn't be made
local function startLocalGameMode(gameMode)
  GAME.battleRoom = BattleRoom.createLocalFromGameMode(gameMode)
  if GAME.battleRoom then
    return MatchSetupScene({battleRoom = GAME.battleRoom})
  end
end

---@param gameModeId GameModeID
---@return Scene? # nil when the battle room couldn't be made
local function startLocalMode(gameModeId)
  return startLocalGameMode(GameModes.getPreset(gameModeId))
end

-- Makes a local battle room for puzzles and returns the menu they are picked in
---@return Scene? # nil when the battle room couldn't be made
local function startMissions()
  GAME.battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_PUZZLE))
  if GAME.battleRoom then
    return PuzzleMenuScene({battleRoom = GAME.battleRoom})
  end
end

-- Returns the lobby, or first the scene asking for a valid name, as the server refuses names that break its rules and the login
-- would fail
---@param lobbyParams {serverIp: string, serverPort: integer?}
---@return Scene
function MainMenuScene:createLobbyScene(lobbyParams)
  if not playerName.validate(config.name) then
    return SetNameMenuScene({
      onNameSet = function()
        GAME.navigationStack:replace(LobbyScene(lobbyParams))
      end
    })
  end
  return LobbyScene(lobbyParams)
end

-- Back at Home selects Quit, and back on Quit quits, as the main menu always did
function MainMenuScene:goBackFromHome()
  local rows = self.menuRows.shownRows
  local menu = self.menuRows.menu
  if menu.selectedIndex ~= #rows then
    menu:setSelectedIndex(#rows)
  else
    self.menuRows:openRow(rows[#rows])
  end
end

-- Home has no way back
---@return boolean
function MainMenuScene:isOfferingBack()
  return false
end

-- Follows debug rows turned on or off since Home was shown
function MainMenuScene:refresh()
  self.menuRows:refresh()
end

-- Shows the version in the bottom right corner of each of its menus, its hints kept left of it
---@param ownedScene Scene
function MainMenuScene:addOverlaysTo(ownedScene)
  ownedScene.uiRoot:addChild(VersionLabels({scene = ownedScene}))
end

---@return MenuScene
function MainMenuScene:createSinglePlayerScene()
  return MenuScene(self, {title = "menu_single_player", rows = {
    {icon = "challenge", title = "menu_challenge", subtitle = "menu_challenge_sub", opens = function()
      return ChallengeModeMenuScene()
    end},
    {icon = "missions", title = "menu_missions", subtitle = "menu_missions_sub", opens = startMissions},
    {icon = "endless", title = "menu_endless", subtitle = "menu_endless_sub", opens = function()
      return startLocalMode(GameModes.IDs.ONE_PLAYER_ENDLESS)
    end},
    {icon = "timeAttack", title = "menu_time_attack", subtitle = "menu_time_attack_sub", opens = function()
      return startLocalMode(GameModes.IDs.ONE_PLAYER_TIME_ATTACK)
    end},
    {icon = "vsYourself", title = "menu_vs_yourself", subtitle = "menu_vs_yourself_sub", opens = function()
      return startLocalMode(GameModes.IDs.ONE_PLAYER_VS_SELF)
    end},
    {icon = "training", title = "menu_training", subtitle = "menu_training_sub", opens = function()
      return TrainingMenuScene()
    end},
  }})
end

---@return MenuScene
function MainMenuScene:createMultiplayerScene()
  return MenuScene(self, {title = "menu_multiplayer", rows = {
    {icon = "versus", title = "menu_versus", subtitle = "menu_versus_sub", opens = function()
      return self:createVersusScene()
    end},
    {icon = "timeAttack", title = "menu_time_attack", subtitle = "menu_time_attack_2p_sub", opens = function()
      return startLocalMode(GameModes.IDs.TWO_PLAYER_TIME_ATTACK)
    end},
  }})
end

-- Returns the menu that asks how many players share this device
---@return MenuScene
function MainMenuScene:createVersusScene()
  local rows = {{icon = "versus", title = loc("menu_player_count", 2), translate = false, opens = function()
    return startLocalMode(GameModes.IDs.TWO_PLAYER_VS)
  end}}
  for playerCount = 3, MAX_LOCAL_PLAYERS do
    rows[#rows + 1] = {icon = "versus", title = loc("menu_player_count", playerCount), translate = false, opens = function()
      return startLocalGameMode(GameModes.createFreeForAll(playerCount))
    end}
  end
  return MenuScene(self, {title = "menu_versus", rows = rows})
end

-- Returns Settings: rows opening the pages General, Graphics, Audio, Language, Profile, Mods, About and Developer, and a row
-- opening the screen for Controls
---@return MenuScene
function MainMenuScene:createSettingsScene()
  return MenuScene(self, {title = "menu_settings", rows = {
    {icon = "general", title = "op_general", subtitle = "menu_general_sub", opens = function()
      return SettingsPages.createGeneralScene(self, self.settingsState)
    end},
    {icon = "graphics", title = "op_graphics", subtitle = "menu_graphics_sub", opens = function()
      return SettingsPages.createGraphicsScene(self, function(themeId)
        self:switchTheme(themeId)
      end)
    end},
    {icon = "audio", title = "op_audio", subtitle = "menu_audio_sub", opens = function()
      return SettingsPages.createAudioScene(self)
    end},
    {icon = "language", title = "op_language", badge = SettingsPages.getCurrentLanguageName, opens = function()
      return SettingsPages.createLanguageScene(self)
    end},
    {icon = "controls", title = "menu_controls", subtitle = "menu_controls_sub", opens = function()
      return InputConfigMenuScene()
    end},
    {icon = "profile", title = "menu_profile", subtitle = "menu_profile_sub", opens = function()
      return SettingsPages.createProfileScene(self)
    end},
    {icon = "mods", title = "menu_mods", subtitle = "menu_mods_sub", opens = function()
      return ModManagementScene()
    end},
    {icon = "about", title = "op_help", subtitle = "menu_help_sub", opens = function()
      return SettingsPages.createHelpScene(self)
    end},
    {icon = "developer", title = "menu_developer", subtitle = "menu_developer_sub", badge = function()
      return loc("menu_debug_only")
    end, isBadgeDashed = true, opens = function()
      return SettingsPages.createDeveloperScene(self)
    end},
  }})
end

-- Switches to the theme and puts a new main menu in place of this one, opening again the menus open above it, as a scene keeps
-- the images of the theme it was made in
---@param themeId string
function MainMenuScene:switchTheme(themeId)
  local stack = GAME.navigationStack
  local openedRowIndices = {}
  for i = stack:findScene(self), #stack.scenes - 1 do
    local menuRows = stack.scenes[i].menuRows
    if menuRows then
      openedRowIndices[#openedRowIndices + 1] = menuRows.menu.selectedIndex
    end
  end
  GAME:switchTheme(themeId)
  local mainMenu = MainMenuScene()
  mainMenu.settingsState = self.settingsState
  stack:replaceFrom(self, mainMenu)
  for _, rowIndex in ipairs(openedRowIndices) do
    local menuRows = stack:getActiveScene().menuRows
    if menuRows then
      menuRows:openRow(menuRows.shownRows[rowIndex])
    end
  end
end

-- Returns Home's rows, with the debug servers after Online when the debug settings show them
---@return MenuRow[]
function MainMenuScene:createHomeRows()
  local rows = {
    {icon = "singlePlayer", title = "menu_single_player", subtitle = "menu_single_player_sub", opens = function()
      return self:createSinglePlayerScene()
    end},
    {icon = "multiplayer", title = "menu_multiplayer", subtitle = "menu_multiplayer_sub", opens = function()
      return self:createMultiplayerScene()
    end},
    {icon = "online", title = "menu_online", subtitle = "menu_online_sub", opens = function()
      return self:createLobbyScene({serverIp = "panelattack.com"})
    end},
  }
  if DebugSettings.showDebugServers() then
    rows[#rows + 1] = {icon = "online", title = "Beta Server", translate = false, opens = function()
      return self:createLobbyScene({serverIp = "betaserver.panelattack.com", serverPort = 59569})
    end}
    rows[#rows + 1] = {icon = "online", title = "Localhost Server", translate = false, opens = function()
      return self:createLobbyScene({serverIp = "Localhost"})
    end}
  end
  rows[#rows + 1] = {icon = "replays", title = "menu_replays", subtitle = "menu_replays_sub", opens = function()
    return ReplayBrowserScene()
  end}
  rows[#rows + 1] = {icon = "settings", title = "menu_settings", subtitle = "menu_settings_sub", opens = function()
    return self:createSettingsScene()
  end}
  rows[#rows + 1] = {icon = "quit", title = "mm_quit", subtitle = "menu_quit_sub", open = function()
    love.event.quit()
  end}
  return rows
end

return MainMenuScene
