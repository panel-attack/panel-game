local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local DebugSettings = require("client.src.debug.DebugSettings")
local EndlessMenuScene = require("client.src.scenes.EndlessMenuScene")
local PuzzleMenuScene = require("client.src.scenes.PuzzleMenuScene")
local TimeAttackMenuScene = require("client.src.scenes.TimeAttackMenuScene")
local CharacterSelectVsSelfScene = require("client.src.scenes.CharacterSelectVsSelfScene")
local CharacterSelect2pScene = require("client.src.scenes.CharacterSelect2pScene")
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

local TimeAttackGameScene = require("client.src.scenes.TimeAttackGameScene")
local EndlessGameScene = require("client.src.scenes.EndlessGameScene")
local VsSelfGameScene = require("client.src.scenes.VsSelfGameScene")
local PuzzleGameScene = require("client.src.scenes.PuzzleGameScene")
local GameBaseScene = require("client.src.scenes.GameBaseScene")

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
  self.page = ui.MenuPage({content = self.menuRows, onBack = function()
    self:goBackFromHome()
  end})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)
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

-- Makes a local battle room of the mode's preset, played in the game scene, and returns the scene that sets it up
---@param gameModeId string the preset's id in GameModes.IDs
---@param gameScene table the scene class the battle room plays its games in
---@param setupScene table the scene class that sets the battle room up
---@return Scene? # nil when the battle room couldn't be made
local function startLocalMode(gameModeId, gameScene, setupScene)
  GAME.battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(gameModeId), gameScene)
  if GAME.battleRoom then
    return setupScene({battleRoom = GAME.battleRoom})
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
    {icon = "missions", title = "menu_missions", subtitle = "menu_missions_sub", opens = function()
      return startLocalMode(GameModes.IDs.ONE_PLAYER_PUZZLE, PuzzleGameScene, PuzzleMenuScene)
    end},
    {icon = "endless", title = "menu_endless", subtitle = "menu_endless_sub", opens = function()
      return startLocalMode(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGameScene, EndlessMenuScene)
    end},
    {icon = "timeAttack", title = "menu_time_attack", subtitle = "menu_time_attack_sub", opens = function()
      return startLocalMode(GameModes.IDs.ONE_PLAYER_TIME_ATTACK, TimeAttackGameScene, TimeAttackMenuScene)
    end},
    {icon = "vsYourself", title = "menu_vs_yourself", subtitle = "menu_vs_yourself_sub", opens = function()
      return startLocalMode(GameModes.IDs.ONE_PLAYER_VS_SELF, VsSelfGameScene, CharacterSelectVsSelfScene)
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
      return startLocalMode(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene)
    end},
    {icon = "timeAttack", title = "menu_time_attack", subtitle = "menu_time_attack_2p_sub", opens = function()
      return startLocalMode(GameModes.IDs.TWO_PLAYER_TIME_ATTACK, TimeAttackGameScene, CharacterSelect2pScene)
    end},
  }})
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
    {icon = "about", title = "op_about", subtitle = "menu_about_sub", opens = function()
      return SettingsPages.createAboutScene(self)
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
