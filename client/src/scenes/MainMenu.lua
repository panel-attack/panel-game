local Scene = require("client.src.scenes.Scene")
local consts = require("common.engine.consts")
local ui = require("client.src.ui")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local class = require("common.lib.class")
local SceneAnimation = require("client.src.graphics.SceneAnimation")
local Theme = require("client.src.mods.Theme")
local GameModes = require("common.data.GameModes")
local DebugSettings = require("client.src.debug.DebugSettings")
local EndlessMenu = require("client.src.scenes.EndlessMenu")
local PuzzleMenu = require("client.src.scenes.PuzzleMenu")
local TimeAttackMenu = require("client.src.scenes.TimeAttackMenu")
local CharacterSelectVsSelf = require("client.src.scenes.CharacterSelectVsSelf")
local TrainingMenu = require("client.src.scenes.TrainingMenu")
local ChallengeModeMenu = require("client.src.scenes.ChallengeModeMenu")
local Lobby = require("client.src.scenes.Lobby")
local LocalGameModeSelectionScene = require("client.src.scenes.LocalGameModeSelectionScene")
local ReplayBrowser = require("client.src.scenes.ReplayBrowser")
local InputConfigMenu = require("client.src.scenes.InputConfigMenu")
local SetNameMenu = require("client.src.scenes.SetNameMenu")
local OptionsMenu = require("client.src.scenes.OptionsMenu")
local DesignHelper = require("client.src.scenes.DesignHelper")
local system = require("client.src.system")
local playerName = require("common.lib.playerName")

local TimeAttackGame = require("client.src.scenes.TimeAttackGame")
local EndlessGame = require("client.src.scenes.EndlessGame")
local VsSelfGame = require("client.src.scenes.VsSelfGame")
local PuzzleGame = require("client.src.scenes.PuzzleGame")
local InputSource = require("client.src.input.InputSource")

-- Scene for the main menu, drawing the theme's main menu scene, or its main menu image when it has none
local MainMenu = class(function(self, sceneParams)
  self.sceneAnimation = SceneAnimation(Theme.MAIN_MENU_SCENE_FILE, nil, self.animator, themes[config.theme].images.bg_main)
  self.music = "main"
  self.menu = self:createMainMenu()
  self.uiRoot:addChild(self.menu)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)
end, Scene)

MainMenu.name = "MainMenu"

function MainMenu:switchToScene(scene, transition)
  self:playValidationSfx()
  GAME.navigationStack:push(scene, transition)
end

-- Makes a local battle room of the one player mode's preset, played in the game scene, and switches to the scene that sets it up
---@param gameModeId string the preset's id in GameModes.IDs
---@param gameScene table the scene class the battle room plays its games in
---@param setupScene table the scene class that sets the battle room up
function MainMenu:startLocalMode(gameModeId, gameScene, setupScene)
  GAME.battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(gameModeId), gameScene)
  if GAME.battleRoom then
    self:switchToScene(setupScene({battleRoom = GAME.battleRoom}))
  end
end

-- the server refuses names that break its rules so ask for a new one first instead of letting the login fail
function MainMenu:switchToLobby(lobbyParams)
  if not playerName.validate(config.name) then
    self:switchToScene(SetNameMenu({
      onNameSet = function()
        GAME.navigationStack:replace(Lobby(lobbyParams))
      end
    }))
  else
    self:switchToScene(Lobby(lobbyParams))
  end
end

-- The options may have switched the theme while the main menu waited under them, so it draws the new theme's scene or image
function MainMenu:refresh()
  self.sceneAnimation.fallbackImage = themes[config.theme].images.bg_main
  self.sceneAnimation:play(self.animator)
  if self.menu then
    self.menu:detach()
    self.menu = nil
  end

  self.menu = self:createMainMenu()
  self.uiRoot:addChild(self.menu)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)
end

function MainMenu:createMainMenu()

  local menuItems = {
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_1_endless", icon = "endless", subtitle = "menu_endless_sub", onClick = function()
      self:startLocalMode(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGame, EndlessMenu)
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_1_puzzle", icon = "missions", subtitle = "menu_missions_sub", onClick = function()
      self:startLocalMode(GameModes.IDs.ONE_PLAYER_PUZZLE, PuzzleGame, PuzzleMenu)
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_1_time", icon = "timeAttack", subtitle = "menu_time_attack_sub", onClick = function()
      self:startLocalMode(GameModes.IDs.ONE_PLAYER_TIME_ATTACK, TimeAttackGame, TimeAttackMenu)
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_1_vs", icon = "vsYourself", subtitle = "menu_vs_yourself_sub", onClick = function()
      self:startLocalMode(GameModes.IDs.ONE_PLAYER_VS_SELF, VsSelfGame, CharacterSelectVsSelf)
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_1_training", icon = "training", subtitle = "menu_training_sub", onClick = function()
      self:switchToScene(TrainingMenu())
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_1_challenge_mode", icon = "challenge", subtitle = "menu_challenge_sub", onClick = function()
      self:switchToScene(ChallengeModeMenu())
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_2_vs_online", replacements = {""}, icon = "online", subtitle = "menu_online_sub",
      onClick = function()
        self:switchToLobby({serverIp = "panelattack.com"})
      end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_2_vs_local", icon = "multiplayer", subtitle = "menu_multiplayer_sub", onClick = function()
      self:switchToScene(LocalGameModeSelectionScene())
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_replay_browser", icon = "replays", subtitle = "menu_replays_sub", onClick = function()
      self:switchToScene(ReplayBrowser())
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_configure", icon = "controls", subtitle = "menu_controls_sub", onClick = function()
      self:switchToScene(InputConfigMenu())
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_set_name", icon = "profile", subtitle = "menu_name_sub", onClick = function()
      self:switchToScene(SetNameMenu())
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_options", icon = "settings", onClick = function()
      self:switchToScene(OptionsMenu())
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_fullscreen", replacements = {"\n(Alt+Enter)"}, icon = "graphics", onClick = function()
      self:playValidationSfx()
      GAME:toggleFullscreen()
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "mm_quit", icon = "quit", subtitle = "menu_quit_sub", onClick = function()
      love.event.quit()
    end})
  }

  local menu = ui.Menu.createCenteredMenu(menuItems)

  local debugMenuItems = {
    ui.ButtonMenuItem.createMainMenuRow({title = "Beta Server", translate = false, icon = "online", onClick = function()
      self:switchToLobby({serverIp = "betaserver.panelattack.com", serverPort = 59569})
    end}),
    ui.ButtonMenuItem.createMainMenuRow({title = "Localhost Server", translate = false, icon = "online", onClick = function()
      self:switchToLobby({serverIp = "Localhost"})
    end})
  }

  if DebugSettings.showDebugServers() then
    for i, menuItem in ipairs(debugMenuItems) do
      menu:addMenuItem(i + 7, menuItem)
    end
  end
  if DebugSettings.showDesignHelper() then
    menu:addMenuItem(#menu.menuItems, ui.ButtonMenuItem.createMainMenuRow({title = "Design Helper", translate = false, icon = "developer",
      onClick = function()
        self:switchToScene(DesignHelper())
      end}))
  end
  return menu
end

local nextUpdate = 900
local checked = false
local interval = 900
local updateAvailable = false
function MainMenu:checkForUpdates()
  if GAME.updater then
    if not updateAvailable and GAME.timer > nextUpdate then
      checked = false
      nextUpdate = nextUpdate + interval
      if GAME.updater.activeReleaseStream.name == GAME.updater.activeVersion.releaseStream.name then
        GAME.updater:getAvailableVersions(GAME.updater.activeReleaseStream)
      end
    end
    GAME.updater:update()
    if not checked and GAME.updater.state == GAME_UPDATER_STATES.idle then
      checked = true
      updateAvailable = GAME.updater:updateAvailable(GAME.updater.activeReleaseStream)
    end
  end
end

function MainMenu:updateSelf(dt)
  self:checkForUpdates()
end

function MainMenu:drawSelf()
  self.sceneAnimation:draw()
  local fontHeight = GraphicsUtil.getGlobalFont():getHeight()
  local infoYPosition = 705 - fontHeight / 2

  local loveString = system.loveVersionString()
  if loveString == "11.3.0" then
    GraphicsUtil.printf(loc("love_version_warning"), -5, infoYPosition, consts.CANVAS_WIDTH, "right")
    infoYPosition = infoYPosition - fontHeight
  end

  if GAME.updater then
    local version
    if updateAvailable then
      version = "New " .. GAME.updater.activeReleaseStream.name .. " version available! Restart the game to download!"
    else
      if DEBUG_ENABLED then
        version = "PA Version: debug"
      else
        version = "PA Version: " .. GAME.updater.activeReleaseStream.name .. " " .. (GAME.updater.activeVersion and GAME.updater.activeVersion.version or "dev")
      end
    end
    GraphicsUtil.printf(version, -5, infoYPosition, consts.CANVAS_WIDTH, "right")
    infoYPosition = infoYPosition - fontHeight


    local showUpdaterUpdateWarning = false
    if system.meetsLoveVersionRequirement(12, 0) and GAME.updater.version.major < 2 or (GAME.updater.version.major == 2 and GAME.updater.version.minor < 0) then
      showUpdaterUpdateWarning = true
    elseif GAME.updater.version.major == 1 and GAME.updater.version.minor < 2 then
      local _, _, vendor, _ = love.graphics.getRendererInfo( )
      local systemIsAffected = (love.system.getOS() == "Windows" and (vendor == "ATI Technologies Inc." or vendor == "AMD"))
      -- only contains a startup fix for the related systems so everyone else shouldn't have to update
      if systemIsAffected then
        showUpdaterUpdateWarning = true
      end
    end

    if showUpdaterUpdateWarning then
      GraphicsUtil.printf(loc("auto_updater_version_warning") .. " https://panelattack.com", -5, infoYPosition, consts.CANVAS_WIDTH, "right")
      infoYPosition = infoYPosition - fontHeight
    end
  end
end

return MainMenu
