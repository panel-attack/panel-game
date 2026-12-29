local Localization = require("client.src.localization")
Localization:init()
require("common.lib.Queue")
require("client.src.server_queue")
local CharacterLoader = require("client.src.mods.CharacterLoader")
local StageLoader = require("client.src.mods.StageLoader")
local PanelLoader = require("client.src.mods.PanelLoader")
local ModLoader = require("client.src.mods.ModLoader")
require("client.src.mods.Theme")

-- The main game object for tracking everything in Panel Attack.
-- Not to be confused with "Match" which is the current battle / instance of the game.
local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local LevelPresets = require("common.data.LevelPresets")
local class = require("common.lib.class")
local logger = require("common.lib.logger")
local analytics = require("client.src.analytics")
local inputManager = require("client.src.inputManager")
local PuzzleLibrary = require("client.src.PuzzleLibrary")
local save = require("client.src.save")
local fileUtils = require("client.src.FileUtils")
local Time = require("common.lib.Time")
local Scores = require("client.src.scores")
local ChallengeModeSave = require("client.src.ChallengeModeSave")
local handleShortcuts = require("client.src.Shortcuts")
local Player = require("client.src.Player")
local GameModes = require("common.data.GameModes")
local NetClient = require("client.src.network.NetClient")
local BootScene = require("client.src.scenes.BootScene")
local InputConfigMenuScene = require("client.src.scenes.InputConfigMenuScene")
local SoundController = require("client.src.music.SoundController")
require("client.src.BattleRoom")
local prof = require("common.lib.zoneProfiler")
local tableUtils = require("common.lib.tableUtils")
local system = require("client.src.system")
local ModController = require("client.src.mods.ModController")
local Character = require("client.src.mods.Character")

local RichPresence = require("client.lib.rich_presence.RichPresence")
local DebugSettings = require("client.src.debug.DebugSettings")
local TextButton = require("client.src.ui.TextButton")
local SettingsPages = require("client.src.scenes.SettingsPages")
local Scene = require("client.src.scenes.Scene")
local Label = require("client.src.ui.Label")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local NavigationStack = require("client.src.NavigationStack")
local OverlayStack = require("client.src.OverlayStack")
local ReplayBrowserScene = require("client.src.scenes.ReplayBrowserScene")
local NotificationCenter = require("client.src.ui.NotificationCenter")

local UPDATE_CHECK_INTERVAL_SECONDS = 900

-- Provides a scale that is on .5 boundary to make sure it renders well.
-- Useful for creating new canvas with a solid DPI
local function newCanvasSnappedScale(self)
  local result = math.max(1, math.floor(self.canvasXScale*2)/2)
  return result
end

---@class PanelAttack
---@field scores Scores
---@field challengeModeSave ChallengeModeSave
---@field netClient NetClient
---@field battleRoom BattleRoom?
---@field globalCanvas love.graphics.Texture
---@field isCanvasSizedToWindow boolean whether the canvas was last sized to the window, for the debug setting rather than 1280x720
---@field muteSound boolean
---@field rich_presence table
---@field input InputManager
---@field backgroundColor number[]
---@field updater table?
---@field isUpdateAvailable boolean whether the updater found a new version of the running release stream, for the main menu's
--- version line
---@field nextUpdateCheckTime number the timer's time after which the updater is next asked for new versions
---@field isUpdateCheckAnswered boolean whether the updater's answer to the last ask is in isUpdateAvailable
---@field automaticScales number[]
---@field config UserConfig
---@field puzzleSets table<string, PuzzleSet>
---@field lastReplayPath string? the file the last replay was saved to
---@field lastFinishedMatchReplay ReplayV3? the replay of the match that ended last, played or watched, which a bug report sends along
---@field crashTrace string?
---@field theme Theme
---@field focused boolean
---@field connected_server_ip string?
---@field connected_server_port integer?
---@field localPlayer Player
---@field uiRoot UiElement holds everything the game draws, sized to the canvas
---@field overlayStack OverlayStack the scenes shown over the navigation stack, such as a bug report
---@field debugSettingsScene MenuScene? the debug settings last opened on the overlay stack
---@field notificationCenter NotificationCenter notifications shown above every scene, in uiRoot after the navigation stack
---@overload fun(): PanelAttack
local Game = class(
  function(self)
    self.scores = Scores.createFromScoreFile()
    self.challengeModeSave = ChallengeModeSave.load("challengeMode")
    self.input = inputManager
    self.battleRoom = nil
    self.focused = true -- if the window is focused
    self.netClient = NetClient()
    self.server_queue = ServerQueue()
    self.config = config
    self.localization = Localization
    self.replay = {}
    self.rich_presence = RichPresence()
    self.rich_presence:initialize("902897593049301004")

    self.muteSound = false
    self.canvasX = 0
    self.canvasY = 0
    self.canvasXScale = 1
    self.canvasYScale = 1
    self.backgroundColor = { 0.0, 0.0, 0.0 }
    self.isCanvasSizedToWindow = false

    -- depends on canvasXScale
    self.globalCanvas = love.graphics.newCanvas(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, {dpiscale=newCanvasSnappedScale(self)})

    self.automaticScales = {1, 1.5, 2, 2.5, 3}
    -- specifies a time that is compared against self.timer to determine if GameScale should be shown
    self.showGameScaleUntil = 0
    self.needsAssetReload = false

    self.crashTrace = nil -- set to the trace of your thread before throwing an error if you use a coroutine

    self.isUpdateAvailable = false
    self.nextUpdateCheckTime = UPDATE_CHECK_INTERVAL_SECONDS
    self.isUpdateCheckAnswered = false

    self.pointer_hidden = false
    self.last_x = 0
    self.last_y = 0
    self.input_delta = 0.0

    -- time in seconds, can be used by other elements to track the passing of time beyond dt
    self.timer = love.timer.getTime()

    self.debugButton = nil

    self.uiRoot = UIElement({layoutRules = {sizing = Layout.fixedSize(self.globalCanvas:getDimensions())}})
    self.notificationCenter = NotificationCenter({})
  end
)

Game.newCanvasSnappedScale = newCanvasSnappedScale

function Game:load()
  DebugSettings.init()
  PuzzleLibrary.cleanupDefaultPuzzles(consts.PUZZLES_SAVE_DIRECTORY)

  self.updater = GAME_UPDATER or nil
  local updater = self.updater
  if updater then
    logger.debug("Launching game with updater")
    local success = pcall(updater.init, updater)
    if not success then
      logger.debug("updater:init failed")
      self.updater = nil
    end
  else
    logger.debug("Launching game without updater")
  end

  inputManager:load()

  self:resetNavigationStack()
  self.globalCanvas = love.graphics.newCanvas(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, {dpiscale=GAME:newCanvasSnappedScale()})
end

-- Puts an empty navigation stack on the screen in place of the one there, with the overlay's and the notifications over it
function Game:resetNavigationStack()
  if self.navigationStack then
    self.navigationStack:detach()
    self.overlayStack:detach()
  end
  self.notificationCenter:detach()
  self.navigationStack = NavigationStack({})
  self.overlayStack = OverlayStack({})
  self.uiRoot:addChild(self.navigationStack)
  self.uiRoot:addChild(self.overlayStack)
  self.uiRoot:addChild(self.notificationCenter)
end

-- Opens the scene that loads the mods and then shows the title screen or main menu, over them what a player sees on a first run.
-- It is laid out at once, as the updater can draw the game before its first update.
function Game:openBootScene()
  self.navigationStack:push(BootScene({setupRoutine = self.setupRoutine}))
  self.uiRoot:layOut()
end

local function detectHardwareProblems()
  local compatible, problem, reason = system.isCompatible()

  if not compatible and problem and reason then
    love.window.showMessageBox(problem, reason, "warning")
  end
end

function Game:cleanupOldVersions()
  local updater = self.updater
  if updater then
    local activeReleaseStream = updater.activeReleaseStream
    updater:getAvailableVersions(activeReleaseStream)
    while updater.state ~= GAME_UPDATER_STATES.idle do
      updater:update()
      coroutine.yield("Cleaning up old versions")
    end
    if activeReleaseStream.availableVersions and #activeReleaseStream.availableVersions > 0 then
      local toBeCleared = {}
      for _, installedVersionInfo in pairs(activeReleaseStream.installedVersions) do
        if not tableUtils.first(activeReleaseStream.availableVersions, function(availableVersionInfo)
          return availableVersionInfo.version == installedVersionInfo.version
        end) then
          -- never remove the version that is running right now, the game still reads its files
          if installedVersionInfo.version ~= updater.activeVersion.version then
            toBeCleared[#toBeCleared+1] = installedVersionInfo
          end
        end
      end

      for i, versionInfo in ipairs(toBeCleared) do
        pcall(updater.removeInstalledVersion, updater, versionInfo)
        coroutine.yield("Cleaning up old versions")
      end
    end
  end
end

-- this function writes configuration files to control updater behaviour on the next startup
function Game:writeReleaseStreamDefinition()
  local updater = self.updater
  if updater then
    local releaseStreamDefinition =
    {
      releaseStreams =
      {
        {
          name = "stable",
          versioningType = "timestamp",
          serverEndPoint = {
            type = "filesystem",
            url = "https://panelattack.com/downloads/updates/stable",
            prefix = "panel-"
          }
        },
        {
          name = "beta",
          versioningType = "timestamp",
          serverEndPoint = {
            type = "filesystem",
            url = "https://panelattack.com/downloads/updates/beta",
            prefix = "panel-beta-"
          }
        }
      },
      default = "stable"
    }

    -- this will only start to be active on next startup
    love.filesystem.write("releaseStreams.json", json.encode(releaseStreamDefinition))

    -- this is for the assumption that a release stream is being retired
    -- comment in / out as fit depending on release
    local retiredReleaseNames = {"canary"}

    if tableUtils.contains(retiredReleaseNames, updater.activeReleaseStream.name) then
      local launchDefinition =
      {
        activeReleaseStream = releaseStreamDefinition.default
      }
      love.filesystem.write("updater/launch.json", json.encode(launchDefinition))
    end
  end
end

-- Makes the theme the one the game is drawn in, and its text colors and body font the current ones
---@param theme Theme
function Game:setTheme(theme)
  self.theme = theme
  theme:applyTextColors()
  theme:applyGlobalFont()
end

function Game:setupRoutine()
  self:setLanguage(Localization:getCurrentLanguageCode())

  detectHardwareProblems()

  coroutine.yield(loc("ld_theme"))
  theme_init()
  self:setTheme(themes[config.theme])

  -- stages and panels before characters since they are part of their loading!
  coroutine.yield(loc("ld_stages"))
  StageLoader.initStages()

  coroutine.yield(loc("ld_panels"))
  PanelLoader.initPanels()

  coroutine.yield(loc("ld_characters"))
  CharacterLoader.initCharacters()

  coroutine.yield(loc("ld_analytics"))
  analytics.init()

  SoundController:applyConfigVolumes()

  self:createDirectoriesIfNeeded()
  self:reportHiddenPuzzles()

  self:cleanupOldVersions()
  self:writeReleaseStreamDefinition()

  self:initializeLocalPlayer()
  ModController:loadModFor(characters[GAME.localPlayer.settings.characterId], GAME.localPlayer, true)

  self:initializeDebugButton()
end

-- GAME.localPlayer is the standard player for battleRooms that don't get started from replays/spectate
-- it basically represents the player that is operating the client (and thus binds to its configuration)
function Game:initializeLocalPlayer()
  self.localPlayer = Player.createLocalPlayerFromConfig()
  self.localPlayer:connectSignal("selectedCharacterIdChanged", config, function(config, newId) config.character = newId end)
  self.localPlayer:connectSignal("selectedStageIdChanged", config, function(config, newId) config.stage = newId end)
  self.localPlayer:connectSignal("panelIdChanged", config, function(config, newId) config.panels = newId end)
  self.localPlayer:connectSignal("inputMethodChanged", config, function(config, inputMethod) config.inputMethod = inputMethod end)
  self.localPlayer:connectSignal("difficultyChanged", config, function(config, difficulty) config.endless_difficulty = difficulty end)
  self.localPlayer:connectSignal("levelChanged", config, function(config, level) config.level = level end)
  self.localPlayer:connectSignal("wantsRankedChanged", config, function(config, wantsRanked) config.ranked = wantsRanked end)

  self.localPlayer:connectSignal("endlessStyleChanged", config, function(config, style)
    if style == GameModes.Styles.MODERN then
      config.endless_level = config.level
    else
      config.endless_level = nil
    end
  end)

  self.localPlayer:connectSignal("levelDataChanged", config, function(config, levelData, player)
    local presetInfo = LevelPresets.getStyleAndPreset(levelData)
    if presetInfo then
      if presetInfo.style == GameModes.Styles.MODERN then
        config.level = presetInfo.level
        if config.endless_level then
          config.endless_level = presetInfo.level
        end
      else
        config.endless_difficulty = presetInfo.difficulty
      end
    end
  end)
end

-- Reads the player's puzzle files, so boot lists the puzzles they can't load on the mod validation screen
function Game:reportHiddenPuzzles()
  local puzzleLibrary = PuzzleLibrary(self.scores)
  puzzleLibrary:puzzleSetFromPath(consts.PUZZLES_SAVE_DIRECTORY)
  ModLoader.setInvalidFiles("puzzles", puzzleLibrary.problemsByFile)
end

function Game:createDirectoriesIfNeeded()
  coroutine.yield("Creating Folders")

  love.filesystem.createDirectory("characters")
  love.filesystem.createDirectory("panels")
  love.filesystem.createDirectory("themes")
  love.filesystem.createDirectory("stages")
  love.filesystem.createDirectory("training")

  local oldServerDirectory = consts.SERVER_SAVE_DIRECTORY .. consts.LEGACY_SERVER_LOCATION
  local newServerDirectory = consts.SERVER_SAVE_DIRECTORY .. consts.SERVER_LOCATION
  if not fileUtils.exists(newServerDirectory) then
    love.filesystem.createDirectory(newServerDirectory)

    -- Move the old user ID spot to the new folder (we won't delete the old one for backwards compatibility and safety)
    if fileUtils.exists(oldServerDirectory) then
      local userID = save.read_user_id_file(consts.LEGACY_SERVER_LOCATION)
      save.write_user_id_file(userID, consts.SERVER_LOCATION)
    end
  end

  fileUtils.recursiveCopy("client/assets/default_data/training", "training")
  local _, invalidAttackFiles = save.readAttackFiles("training")
  ModLoader.setInvalidFiles("training", invalidAttackFiles)

  if love.system.getOS() ~= "OS X" then
    fileUtils.recursiveRemoveFiles(".", ".DS_Store")
  end
end

function Game:updateMouseVisibility(dt)
  if love.mouse.getX() == self.last_x and love.mouse.getY() == self.last_y then
    if not self.pointer_hidden then
      if self.input_delta > consts.MOUSE_POINTER_TIMEOUT then
        self.pointer_hidden = true
        love.mouse.setVisible(false)
      else
        self.input_delta = self.input_delta + dt
      end
    end
  else
    self.last_x = love.mouse.getX()
    self.last_y = love.mouse.getY()
    self.input_delta = 0.0
    if self.pointer_hidden then
      self.pointer_hidden = false
      love.mouse.setVisible(true)
    end
  end
end

-- Fits the canvas to the window's new size, reloading the images and fonts for a new scale, after the match if one is on, and
-- showing the new scale for a while
---@param newWidth integer
---@param newHeight integer
---@param scaleShownSeconds number? how long a new scale is shown, 5 seconds when nil
function Game:handleResize(newWidth, newHeight, scaleShownSeconds)
  local _, scaleChanged = self:updateCanvasPositionAndScale(newWidth, newHeight)
  if scaleChanged then
    local battleRoom = self.battleRoom
    if battleRoom and battleRoom.match then
      self.needsAssetReload = true
    else
      self:refreshCanvasAndImagesForNewScale()
    end
    self.showGameScaleUntil = self.timer + (scaleShownSeconds or 5)
  end
end

-- Fits the game to the window's new size in pixels. A canvas that follows the window is resized first, as fitting the old one
-- would reload every image for a scale it has only until the next frame.
---@param newWidth integer
---@param newHeight integer
function Game:onWindowResize(newWidth, newHeight)
  self:resizeCanvasForDebugSetting()
  self:handleResize(newWidth, newHeight)
end

function Game:onJoystickAdded(joystick)
  local isNotConfigured = self.input:onJoystickAdded(joystick)
  local isControlsScreenOpen = self.navigationStack:isTopScene(InputConfigMenuScene)
  if isNotConfigured and not isControlsScreenOpen and not self.navigationStack:containsScene(BootScene)
      and (config.discordCommunityShown and config.language_code) and not self:hasOngoingMatch() then
    -- Not critically occupied, so push the InputConfigMenuScene on top
    self.navigationStack:push(InputConfigMenuScene({}))
  end
end

function Game:hasOngoingMatch()
  local battleRoom = GAME.battleRoom
  return battleRoom ~= nil and battleRoom.match ~= nil
end

function Game:onJoystickRemoved(joystick)
  self.input:onJoystickRemoved(joystick)
end

--- Has the scene owning the scene shown open a dropped replay, when it takes one
---@param file love.File
---@return boolean accepted
function Game:onFileDropped(file)
  local navigationStack = self.navigationStack
  local activeScene = nil
  if navigationStack and not navigationStack.transition then
    activeScene = navigationStack:getActiveScene()
  end
  if not activeScene or not activeScene:getOwner().acceptsDroppedReplay
    or self.netClient.state ~= NetClient.STATES.OFFLINE or self.battleRoom then
    logger.warn("Could not open dropped replay: replays can only be dropped on a menu or the replay browser while offline")
    if self.theme then
      self.theme:playCancelSfx()
    end
    return false
  end

  local replay = ReplayBrowserScene.createFromReplayFile(file)
  if not replay then
    self.theme:playCancelSfx()
    return false
  end

  local filename = file:getFilename()
  local displayName = filename:match("[^/\\]+$") or filename
  activeScene:getOwner():openDroppedReplay(replay, displayName)
  return true
end

-- Asks the updater for new versions of the running release stream every quarter of an hour until one is found, and keeps its
-- answer in isUpdateAvailable, whichever scene is shown
function Game:checkForUpdates()
  local updater = self.updater
  if not updater then
    return
  end
  if not self.isUpdateAvailable and self.timer > self.nextUpdateCheckTime then
    self.isUpdateCheckAnswered = false
    self.nextUpdateCheckTime = self.nextUpdateCheckTime + UPDATE_CHECK_INTERVAL_SECONDS
    if updater.activeReleaseStream.name == updater.activeVersion.releaseStream.name then
      updater:getAvailableVersions(updater.activeReleaseStream)
    end
  end
  updater:update()
  if not self.isUpdateCheckAnswered and updater.state == GAME_UPDATER_STATES.idle then
    self.isUpdateCheckAnswered = true
    self.isUpdateAvailable = updater:updateAvailable(updater.activeReleaseStream)
  end
end

-- Called every few fractions of a second to update the game
-- dt is the amount of time in seconds that has passed.
function Game:update(dt)
  self.timer = love.timer.getTime()

  prof.push("battleRoom update")
  local battleRoom = self.battleRoom
  if battleRoom then
    battleRoom:update(dt)
  end
  prof.pop("battleRoom update")
  self.netClient:update()
  self:checkForUpdates()

  handleShortcuts()
  self:resizeCanvasForDebugSetting()

  prof.push("uiRoot update")
  self.uiRoot:update(dt)
  prof.pop("uiRoot update")

  self:updateMouseVisibility(dt)
  SoundController:update()
  self.rich_presence:runCallbacks()

  -- the ui is laid out once before it is drawn, the shown scene's as part of it
  prof.push("layout")
  self.uiRoot:layOut()
  prof.pop("layout")
end

function Game:draw()
  -- Setting the canvas means everything we draw is drawn to the canvas instead of the screen
  love.graphics.setCanvas({self.globalCanvas, stencil = true})
  love.graphics.setBackgroundColor(unpack(self.backgroundColor))
  love.graphics.clear()

  self.uiRoot:draw()

  self:drawFPS()
  self:drawScaleInfo()

  love.graphics.setCanvas()

  love.graphics.setBlendMode("alpha", "premultiplied")
  -- now we draw the finished canvas at scale
  -- this way we don't have to worry about scaling singular elements, just draw everything at 1280x720 to the canvas
  love.graphics.draw(self.globalCanvas, self.canvasX, self.canvasY, 0, self.canvasXScale, self.canvasYScale, self.globalCanvas:getWidth() / 2, self.globalCanvas:getHeight() / 2)
  love.graphics.setBlendMode("alpha", "alphamultiply")
end

function Game:drawFPS()
  if self.config.show_fps or DebugSettings.forceFPS() then
    love.graphics.print("FPS: " .. love.timer.getFPS(), 1, 1)
  end
end

function Game:drawScaleInfo()
  if self.showGameScaleUntil > self.timer then
    local scaleString = "Scale: " .. self.canvasXScale .. " (" .. consts.CANVAS_WIDTH * self.canvasXScale .. " x " .. consts.CANVAS_HEIGHT * self.canvasYScale .. ")"
    local newPixelWidth = love.graphics.getWidth()

    if consts.CANVAS_WIDTH * self.canvasXScale > newPixelWidth then
      scaleString = scaleString .. " Clipped "
    end
    love.graphics.printf(scaleString, GraphicsUtil.getGlobalFontWithSize(30), 5, 5, 2000, "left")
  end
end

-- Names the running build by its release stream and the UTC time in its file name, such as "beta 2026-05-07_12-45-08".
-- The updater numbers a version by reading that time as local time, so its number differs between timezones;
-- reading the number back as local time recovers the file name's time on any machine.
---@return string
function Game:releaseVersionName()
  local updater = self.updater
  local activeVersion = updater and updater.activeVersion
  if not activeVersion then
    return "Unknown"
  end
  local version = activeVersion.version
  local versionName = tostring(version)
  if type(version) == "number" then
    versionName = Time.formatDate("%Y-%m-%d_%H-%M-%S", version)
  end
  return activeVersion.releaseStream.name .. " " .. versionName
end

-- Returns whether the auto updater is too old for this game or this system: older than 2.0 under LÖVE 12, or older than 1.2 on
-- Windows with an AMD graphics card, the only systems 1.2's startup fix is for
---@return boolean
function Game:isUpdaterOutdated()
  local updater = self.updater
  if not updater then
    return false
  end
  local version = updater.version
  if system.meetsLoveVersionRequirement(12, 0) and version.major < 2 then
    return true
  elseif version.major == 1 and version.minor < 2 then
    local _, _, vendor, _ = love.graphics.getRendererInfo()
    return love.system.getOS() == "Windows" and (vendor == "ATI Technologies Inc." or vendor == "AMD")
  end
  return false
end

function Game.errorData(errorString, traceBack)
  local errorData = system.getReportInfo()
  errorData.stack = traceBack
  errorData.error = errorString

  return errorData
end

function Game.detailedErrorLogString(errorData)
  local newLine = "\n"
  local now = os.date("*t", to_UTC(os.time()))
  local formattedTime = string.format("%04d-%02d-%02d %02d:%02d:%02d", now.year, now.month, now.day, now.hour, now.min, now.sec)

  local detailedErrorLogString = 
    "Stack Trace: " .. errorData.stack .. newLine ..
    "Username: " .. errorData.name .. newLine ..
    "Theme: " .. errorData.theme .. newLine ..
    "Error Message: " .. errorData.error .. newLine ..
    "Engine Version: " .. errorData.engine_version .. newLine ..
    "Build Version: " .. errorData.release_version .. newLine ..
    "Operating System: " .. errorData.operating_system .. newLine ..
    "Love Version: " .. errorData.love_version .. newLine ..
    "Renderer Info: " .. errorData.rendererInfo .. newLine ..
    "UTC Time: " .. formattedTime .. newLine ..
    "Scene: " .. (GAME.navigationStack.scenes[#GAME.navigationStack.scenes].name or "") .. newLine

    if errorData.matchInfo and not errorData.matchInfo.ended then
      detailedErrorLogString = detailedErrorLogString .. newLine ..
      "Match Info: " .. newLine ..
      "  Stage: " .. errorData.matchInfo.stage .. newLine ..
      "  Stack Interaction: " .. errorData.matchInfo.stackInteraction
      if errorData.matchInfo.timeLimit then
        detailedErrorLogString = detailedErrorLogString .. newLine ..
        "  Time Limit: " .. errorData.matchInfo.timeLimit
      end
      if errorData.matchInfo.doCountdown then
        detailedErrorLogString = detailedErrorLogString .. newLine ..
        "  Do Countdown: " .. tostring(errorData.matchInfo.doCountdown)
      end
      detailedErrorLogString = detailedErrorLogString .. newLine ..
      "  Stacks: "
      for i = 1, #errorData.matchInfo.stacks do
        local stack = errorData.matchInfo.stacks[i]
        detailedErrorLogString = detailedErrorLogString .. newLine ..
        "    P" .. i .. ": " .. newLine ..
        "      Player Number: " .. stack.playerNumber .. newLine ..
        "      Character: " .. stack.character .. newLine ..
        "      InputMethod: " .. stack.inputMethod .. newLine ..
        "      Rollback Count: " .. stack.rollbackCount .. newLine ..
        "      Rollback Frames Saved: " .. stack.rollbackCopyCount
      end
    elseif errorData.battleRoomInfo then
      detailedErrorLogString = detailedErrorLogString .. newLine ..
      "BattleRoom Info: " .. newLine ..
      "  Online: " .. errorData.battleRoomInfo.online .. newLine ..
      "  Spectating: " .. errorData.battleRoomInfo.spectating .. newLine ..
      "  All assets loaded: " .. errorData.battleRoomInfo.allAssetsLoaded .. newLine ..
      "  State: " .. errorData.battleRoomInfo.state .. newLine ..
      "  Players: "
      for i = 1, #errorData.battleRoomInfo.players do
        local player = errorData.battleRoomInfo.players[i]
        detailedErrorLogString = detailedErrorLogString .. newLine ..
        "    P" .. i .. ": " .. newLine ..
        "      Player Number: " .. player.playerNumber .. newLine ..
        "      Panels: " .. player.panelId  .. newLine ..
        "      Selected Character: " .. player.selectedCharacterId .. newLine ..
        "      Character: " .. player.characterId  .. newLine ..
        "      Selected Stage: " .. player.selectedStageId .. newLine ..
        "      Stage: " .. player.stageId .. newLine ..
        "      isLocal: " .. player.isLocal .. newLine ..
        "      wantsReady: " .. player.wantsReady
      end
    end

  return detailedErrorLogString
end

function Game:toggleFullscreen()
  local fullscreen = love.window.getFullscreen()
  love.window.setFullscreen(not fullscreen, "desktop")
  fullscreen = not fullscreen
  if not fullscreen and config.maximizeOnStartup and not love.window.isMaximized() then
    logger.debug("calling maximize via fullscreen toggle")
    love.window.maximize()
  end
  logger.debug("updating canvas scale from fullscreen toggle, toggling to " .. tostring(fullscreen))
  local newWidth, newHeight = love.graphics.getDimensions()
  self:updateCanvasPositionAndScale(newWidth, newHeight)
end

-- Returns the canvas's size, in the units scenes are laid out in
---@return number width
---@return number height
function Game:getCanvasSize()
  return self.globalCanvas:getDimensions()
end

-- Makes the canvas the given size, along with the game's ui root, which every element is sized from, and fits it to the
-- window again as a resize of the window does, reloading the images and fonts if that changes the scale
---@param width integer
---@param height integer
function Game:setCanvasSize(width, height)
  local previousCanvas = self.globalCanvas
  self.globalCanvas = love.graphics.newCanvas(width, height, {dpiscale = self:newCanvasSnappedScale()})
  previousCanvas:release()
  self.uiRoot:setLayoutRule("sizing", Layout.fixedSize(width, height))
  self:handleResize(love.graphics.getDimensions())
end

local windowFlags = {}

-- Returns the window's size in points, the units the design boards measure screens in, and how many pixels a point has.
-- LÖVE gives the size in points except on Android, where it is in pixels.
---@return number width
---@return number height
---@return number pixelsPerPoint
local function getWindowSizeInPoints()
  local width, height = love.window.getMode(windowFlags)
  if love.system.getOS() == "Android" then
    local pixelsPerPoint = love.window.getNativeDPIScale()
    return math.floor(width / pixelsPerPoint), math.floor(height / pixelsPerPoint), pixelsPerPoint
  end
  return width, height, love.graphics.getDimensions() / width
end

local SMALLEST_PHONE_SHORT_SIDE = 320

-- Sets the smallest width and height the player can make the window
---@param size integer
local function setWindowMinimumSize(size)
  local width, height = love.window.getMode()
  love.window.updateMode(width, height, {minwidth = size, minheight = size})
end

-- Sizes the canvas to the window while the debug setting asks for it, following the window's resizes down to the smallest
-- phone's short side square, which the window can't be made smaller than meanwhile, and back to 1280x720 when it's turned off
function Game:resizeCanvasForDebugSetting()
  local wasSizedToWindow = self.isCanvasSizedToWindow
  self.isCanvasSizedToWindow = DebugSettings.doesCanvasMatchWindow()
  if self.isCanvasSizedToWindow then
    if not wasSizedToWindow then
      setWindowMinimumSize(SMALLEST_PHONE_SHORT_SIDE)
    end
    local windowWidth, windowHeight = getWindowSizeInPoints()
    windowWidth = math.max(windowWidth - windowWidth % 2, SMALLEST_PHONE_SHORT_SIDE)
    windowHeight = math.max(windowHeight - windowHeight % 2, SMALLEST_PHONE_SHORT_SIDE)
    local canvasWidth, canvasHeight = self:getCanvasSize()
    if canvasWidth ~= windowWidth or canvasHeight ~= windowHeight then
      self:setCanvasSize(windowWidth, windowHeight)
    end
  elseif wasSizedToWindow then
    setWindowMinimumSize(1)
    self:setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  end
end

-- Returns the largest scale that shows the whole canvas in the window.
---@param windowWidth number
---@param windowHeight number
---@return number scale
function Game:getFitScale(windowWidth, windowHeight)
  local canvasWidth, canvasHeight = self.globalCanvas:getDimensions()
  return math.min(windowWidth / canvasWidth, windowHeight / canvasHeight)
end

-- Updates the scale and position values to use up the right size of the window based on the user's settings.
---@return boolean positionChanged
---@return boolean scaleChanged
function Game:updateCanvasPositionAndScale(newWindowWidth, newWindowHeight)
  logger.debug("Updating canvas scale with args " .. newWindowWidth .. "," .. newWindowHeight)

  local oldCanvasX = self.canvasX
  local oldCanvasY = self.canvasY
  local oldCanvasXScale = self.canvasXScale
  local oldCanvasYScale = self.canvasYScale

  -- we want to draw at integer coordinates to prevent weird interpolation
  if newWindowWidth % 2 > 0 then
    newWindowWidth = newWindowWidth - 1
  end

  if newWindowHeight % 2 > 0 then
    newWindowHeight = newWindowHeight - 1
  end

  -- the global canvas is drawn with centered origin so just by placing it in the middle of the screen will do the job fine, always
  self.canvasX = math.floor(newWindowWidth / 2)
  self.canvasY = math.floor(newWindowHeight / 2)

  if config.gameScaleType == "fit" then
    self.canvasXScale = self:getFitScale(newWindowWidth, newWindowHeight)
    self.canvasYScale = self.canvasXScale
  elseif config.gameScaleType == "fixed" then
    self.canvasXScale = config.gameScaleFixedValue
    self.canvasYScale = config.gameScaleFixedValue
  elseif self.isCanvasSizedToWindow then
    local _, _, pixelsPerPoint = getWindowSizeInPoints()
    self.canvasXScale = math.min(pixelsPerPoint, self:getFitScale(newWindowWidth, newWindowHeight))
    self.canvasYScale = self.canvasXScale
  elseif config.gameScaleType == "auto" then
    local availableScales = shallowcpy(self.automaticScales)
    -- a window too small for every step fits the canvas instead, as on phones whose system bars leave less than 720 pixels
    local newScale = self:getFitScale(newWindowWidth, newWindowHeight)
    for i= #availableScales, 1, -1 do
      local scale = availableScales[i]
      if (newWindowWidth >= self.globalCanvas:getWidth() * scale and newWindowHeight >= self.globalCanvas:getHeight() * scale) then
        newScale = scale
        break
      end
    end

    self.canvasXScale = newScale
    self.canvasYScale = newScale
  end

  local positionChanged = oldCanvasX ~= self.canvasX or oldCanvasY ~= self.canvasY
  local scaleChanged = not (math.floatsEqualWithPrecision(oldCanvasXScale, self.canvasXScale, 4) and math.floatsEqualWithPrecision(oldCanvasYScale, self.canvasYScale, 4))
  return positionChanged, scaleChanged
end

-- Reloads the canvas and all images / fonts for the new game scale, freeing the old ones first where nothing else holds them
function Game:refreshCanvasAndImagesForNewScale()
  if themes == nil or themes[config.theme] == nil then
    return -- EARLY RETURN, assets haven't loaded the first time yet
    -- they will load through the normal process
  end

  self:drawLoadingString(loc("ld_characters"))

  -- frees what the last reload left behind so the new images fit in graphics memory
  collectgarbage("collect")
  local previousCanvas = self.globalCanvas
  self.globalCanvas = love.graphics.newCanvas(previousCanvas:getWidth(), previousCanvas:getHeight(), {dpiscale=self:newCanvasSnappedScale()})
  previousCanvas:release()
  -- We need to reload all assets and fonts to get the new scaling info and filters

  themes[config.theme]:graphics_init()
  stages_reload_graphics()
  -- frees the theme and stage images just replaced before the panel sheets are drawn
  collectgarbage("collect")
  PanelLoader.initPanels()
  characters_reload_graphics()

  -- Reload loc to get the new font
  self:setLanguage(Localization:getCurrentLanguageCode())
end

-- Applies the game scale settings to the canvas, showing the new scale for a while when it changed
function Game:applyScaleSettings()
  logger.debug("Updating canvas scale from the settings")
  local pixelWidth, pixelHeight = love.graphics.getDimensions()
  self:handleResize(pixelWidth, pixelHeight, 10)
end

-- Loads the theme and makes it the configured one the game is drawn in, with the mods showing its pictures, and lets go of the
-- old theme, stopping its music. The scenes open keep the old theme's images until they are made again.
---@param themeId string
function Game:switchTheme(themeId)
  local oldTheme = self.theme
  themes[themeId]:load()
  config.theme = themeId
  self:setTheme(themes[themeId])
  Character.getRandom():graphics_init(false, false)
  StageLoader.reloadThemeImages()
  SoundController:stopMusic()
  if oldTheme ~= self.theme then
    oldTheme:unload()
  end
  -- images take graphics memory the collector doesn't count, so the old theme's are freed now
  collectgarbage("collect")
end

-- Transform from window coordinates to game coordinates
function Game:transform_coordinates(x, y)
  local newX, newY = (x - self.canvasX) / self.canvasXScale + self.globalCanvas:getWidth() / 2, (y - self.canvasY) / self.canvasYScale + self.globalCanvas:getHeight() / 2
  return newX, newY
end


function Game:drawLoadingString(loadingString) 
  local textMaxWidth = 300
  local textHeight = 40
  local x = 0
  local y = consts.CANVAS_HEIGHT/2 - textHeight/2
  local backgroundPadding = 10
  GraphicsUtil.drawRectangle("fill", consts.CANVAS_WIDTH / 2 - (textMaxWidth / 2) , y - backgroundPadding, textMaxWidth, textHeight, 0, 0, 0, 0.5)
  GraphicsUtil.printf(loadingString, x, y, consts.CANVAS_WIDTH, "center", nil, nil, 10)
end

-- no fallback files, for the language's own font while the game starts and hasn't loaded its themes
local NO_FALLBACK_PATHS = {}

function Game:setLanguage(lang_code)
  for i, v in ipairs(Localization.codes) do
    if v == lang_code then
      Localization.lang_index = i
      break
    end
  end

  if self.theme then
    self.theme:applyGlobalFont(self:newCanvasSnappedScale())
  else
    -- the game is starting and hasn't loaded its themes yet
    local languageFont = Localization.languageCodeToFontData[Localization:get_language()]
    GraphicsUtil.setGlobalFont(languageFont.fontPath, NO_FALLBACK_PATHS, languageFont.fontSize, self:newCanvasSnappedScale())
  end

  Localization:refresh_global_strings()
end

-- Opens the debug settings over the game, or closes them; nothing while something else is open over it
function Game:toggleDebugSettings()
  if self.overlayStack:isOpen() then
    if self.overlayStack.scenes[1] == self.debugSettingsScene then
      self.overlayStack:close()
    end
    return
  end
  self.debugSettingsScene = SettingsPages.createDeveloperScene(Scene({}))
  self.overlayStack:open(self.debugSettingsScene)
end

function Game:initializeDebugButton()
  if not DEBUG_ENABLED then
    return
  end

  self.debugButton = TextButton({
    label = Label.createBody({
      text = "Debug",
      translate = false,
    }),
    layoutRules = {
      sizing = Layout.fixedSize(40, 40),
      floating = Layout.floatAt("rightBottom", -10, -10),
    },
    onClick = function()
      self:toggleDebugSettings()
    end
  })

  self.uiRoot:addChild(self.debugButton)
end


return Game
