local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local save = require("client.src.save")
local DebugMenu = require("client.src.debug.DebugMenu")
local consts = require("common.engine.consts")
local fileUtils = require("client.src.FileUtils")
local analytics = require("client.src.analytics")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local SoundTestScene = require("client.src.scenes.SoundTestScene")
local SetUserIdMenuScene = require("client.src.scenes.SetUserIdMenuScene")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local RendererSetting = require("client.src.graphics.RendererSetting")
local ModManagementScene = require("client.src.scenes.ModManagementScene")
local system = require("client.src.system")
local JsonSafePrecision = require("common.data.JsonSafePrecision")
local logger = require("common.lib.logger")
local InputSource = require("client.src.input.InputSource")

-- Scene for the options menu, showing one of its screens at a time
---@class OptionsMenuScene : Scene
---@field menus table<string, Menu> the screens by name
---@field activeMenuName string the name of the screen shown
local OptionsMenuScene = class(function(self, sceneParams)
  self.music = {"main"}
  self.activeMenuName = "baseMenu"
  self:load(sceneParams)
end, Scene)

OptionsMenuScene.name = "OptionsMenuScene"

local SCROLL_STEP = 14

function OptionsMenuScene:loadScreens()
  local menus = {}

  menus.baseMenu = self:loadBaseMenu()
  menus.generalMenu = self:loadGeneralMenu()
  menus.graphicsMenu = self:loadGraphicsMenu()
  menus.audioMenu = self:loadSoundMenu()
  menus.debugMenu = self:loadDebugMenu()
  menus.aboutMenu = self:loadAboutMenu()
  menus.modifyUserIdMenu = self:loadModifyUserIdMenu()
  menus.systemInfo = self:loadInfoScreen(self:getSystemInfo())
  menus.aboutThemes = self:loadInfoScreen(save.read_txt_file("docs/themes.md"))
  menus.aboutCharacters = self:loadInfoScreen(save.read_txt_file("docs/characters.md"))
  menus.aboutStages = self:loadInfoScreen(save.read_txt_file("docs/stages.md"))
  menus.aboutPanels = self:loadInfoScreen(save.read_txt_file("docs/panels.md"))
  menus.aboutAttackFiles = self:loadInfoScreen(save.read_txt_file("docs/training.txt"))
  menus.installingMods = self:loadInfoScreen(save.read_txt_file("docs/installMods.md"))

  return menus
end

function OptionsMenuScene.exit(backButton)
  if not themes[config.theme].fullyLoaded then
    themes[config.theme]:load()
    for _, theme in pairs(themes) do
      if theme.id ~= config.theme and theme.fullyLoaded then
        -- unload previous theme to free resources
        theme:preload()
      end
    end
  end
  backButton:playValidationSfx()
  GAME.navigationStack:pop()
end

function OptionsMenuScene:updateMenuLanguage()
  for _, menu in pairs(self.menus) do
    menu:refreshLocalization()
  end
  for _, scene in ipairs(GAME.navigationStack.scenes) do
    scene:refreshLocalization()
  end
end

function OptionsMenuScene:switchToScreen(screenName)
  self.menus[self.activeMenuName]:detach()
  self.uiRoot:addChild(self.menus[screenName])
  self.uiRoot:focusChild(self.menus[screenName], InputSource.anyPlayer)
  self.activeMenuName = screenName
end

local function createToggleButtonGroup(configField, onChangeFn)
  return ui.MenuButtonGroup({
    buttons = {ui.MenuButtonGroupChoice({text = "op_off"}), ui.MenuButtonGroupChoice({text = "op_on"})},
    values = {false, true},
    selectedIndex = config[configField] and 2 or 1,
    onChange = function(group, value)
      group:playMoveSfx()
      config[configField] = value
      if onChangeFn then
        onChangeFn()
      end
    end
  })
end

local function createConfigSlider(configField, min, max, onValueChangeFn, value)
  return ui.MenuSlider({
    min = min,
    max = max,
    value = value or config[configField] or 0,
    onValueChange = function(slider)
      config[configField] = slider.value
      if onValueChangeFn then
        onValueChangeFn(slider)
      end
    end
  })
end

function OptionsMenuScene:getSystemInfo()
  self.backgroundImage = themes[config.theme].images.bg_readme
  local rendererName, rendererVersion, graphicsCardVendor, graphicsCardName = love.graphics.getRendererInfo()
  local sysInfo = {}
  sysInfo[#sysInfo + 1] = {name = "Operating System", value = love.system.getOS()}
  sysInfo[#sysInfo + 1] = {name = "Renderer", value = rendererName .. " " .. rendererVersion}
  sysInfo[#sysInfo + 1] = {name = "Graphics Card", value = graphicsCardName}
  sysInfo[#sysInfo + 1] = {name = "LOVE Version", value = system.loveVersionString()}
  sysInfo[#sysInfo + 1] = {name = "Panel Attack Engine Version", value = consts.ENGINE_VERSION}
  sysInfo[#sysInfo + 1] = {name = "Panel Attack Release Version", value = GAME.updater and tostring(GAME.updater.activeVersion.version) or nil}
  sysInfo[#sysInfo + 1] = {name = "Save Data Directory Path", value = love.filesystem.getSaveDirectory()}
  sysInfo[#sysInfo + 1] = {name = "Characters [Visible/Enabled]", value = #visibleCharacters .. "/" .. tableUtils.length(characters)}
  sysInfo[#sysInfo + 1] = {name = "Stages [Visible/Enabled]", value = #visibleStages .. "/" .. tableUtils.length(stages)}
  sysInfo[#sysInfo + 1] = {name = "Total Panel Sets", value = #panels_ids}
  sysInfo[#sysInfo + 1] = {name = "Total Themes", value = #themeIds}

  local infoString = ""
  for index, info in ipairs(sysInfo) do
    infoString = infoString .. info.name .. ": " .. (info.value or "Unknown") .. "\n"
  end
  return infoString
end

function OptionsMenuScene:loadInfoScreen(text)
  local label = ui.Label.createBody({text = text, translate = false})
  local infoScreen = ui.ScrollText({
    label = label,
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, padding = {left = 6, top = 6}}
  })
  infoScreen.back = function()
    self:playCancelSfx()
    self.backgroundImage = themes[config.theme].images.bg_main
    self:switchToScreen("aboutMenu")
  end

  return infoScreen
end

function OptionsMenuScene:loadBaseMenu()
  local currentLanguageCode = Localization:getCurrentLanguageCode()
  local languageIndex = Localization:getLanguageIndex(currentLanguageCode)

  local languageCodes = {}
  local languageNames = {}
  for i, language in ipairs(Localization:getLanguages()) do
    languageCodes[#languageCodes + 1] = language.code
    languageNames[#languageNames + 1] = {text = language.name, translate = false}
  end

  local languageStepper = ui.Stepper({
    names = languageNames,
    values = languageCodes,
    selectedIndex = languageIndex,
    onChange = function(value)
      self:playMoveSfx()
      config.language_code = value
      GAME:setLanguage(value)
      self:updateMenuLanguage()
    end
  })

  -- Returns a compact row with the icon and the line under its title that opens the screen
  ---@param title string localization key of the row's title
  ---@param icon string
  ---@param subtitle string localization key of the line under the title
  ---@param screenName string
  ---@return ButtonMenuItem
  local function createScreenRow(title, icon, subtitle, screenName)
    return ui.ButtonMenuItem({title = title, icon = icon, subtitle = subtitle, onClick = function()
      self:playValidationSfx()
      self:switchToScreen(screenName)
    end})
  end

  local baseMenuOptions = {
      ui.StepperMenuItem({title = "op_language", icon = "language", stepper = languageStepper}),
      createScreenRow("op_general", "general", "menu_general_sub", "generalMenu"),
      createScreenRow("op_graphics", "graphics", "menu_graphics_sub", "graphicsMenu"),
      createScreenRow("op_audio", "audio", "menu_audio_sub", "audioMenu"),
      createScreenRow("op_debug", "developer", "menu_developer_sub", "debugMenu"),
      createScreenRow("op_about", "about", "menu_about_sub", "aboutMenu"),
      ui.ButtonMenuItem({title = "Modify User ID", translate = false, icon = "online", onClick = function()
        self:playValidationSfx()
        self:switchToScreen("modifyUserIdMenu")
      end}),
      ui.ButtonMenuItem({title = "mod_manage_title", icon = "mods", subtitle = "menu_mods_sub", onClick = function()
        self:playValidationSfx()
        GAME.navigationStack:push(ModManagementScene())
      end}),
      ui.ButtonMenuItem({title = "back", icon = "back", onClick = self.exit})
    }

  local menu = ui.Menu.createCenteredMenu(baseMenuOptions)
  return menu
end

function OptionsMenuScene:loadGeneralMenu()
  local saveReplaysPubliclyIndexMap = {["with my name"] = 1, ["anonymously"] = 2, ["not at all"] = 3}
  local publicReplayButtonGroup = ui.MenuButtonGroup({
    buttons = {
      ui.MenuButtonGroupChoice({text = "op_replay_public_with_name"}),
      ui.MenuButtonGroupChoice({text = "op_replay_public_anonymously"}),
      ui.MenuButtonGroupChoice({text = "op_replay_public_no"})
    },
    values = {"with my name", "anonymously", "not at all"},
    selectedIndex = saveReplaysPubliclyIndexMap[config.save_replays_publicly],
    onChange = function(group, value)
      self:playMoveSfx()
      config.save_replays_publicly = value
    end
  })

  local releaseStreamSelection

  if GAME.updater and GAME.updater.releaseStreams and GAME_UPDATER_STATES then
    ---@type string[]
    local releaseStreams = {}

    for name, _ in pairs(GAME.updater.releaseStreams) do
      releaseStreams[#releaseStreams+1] = name
    end

    -- in case the version was changed earlier and we return to options again, reset to the currently launched version
    -- this is so whatever the user leaves the setting on when quitting options that will be what is launched with next time
    GAME.updater:writeLaunchConfig(GAME.updater.activeVersion)

    local buttons = {}

    for i = 1, #releaseStreams do
      buttons[#buttons+1] = ui.MenuButtonGroupChoice({text = releaseStreams[i], translate = false})
    end

    local function updateReleaseStreamConfig(releaseStreamName)
      local releaseStream = GAME.updater.releaseStreams[releaseStreamName]
      local version = GAME.updater.getLatestInstalledVersion(releaseStream)
      if not version then
        if not GAME.updater:updateAvailable(releaseStream) then
          GAME.updater:getAvailableVersions(releaseStream)
          while GAME.updater.state ~= GAME_UPDATER_STATES.idle do
            GAME.updater:update()
          end
        end
        if GAME.updater:updateAvailable(releaseStream) then
          table.sort(releaseStream.availableVersions, function(a,b) return a.version > b.version end)
          version = releaseStream.availableVersions[1]
        else
          return false
        end
      end
      GAME.updater:writeLaunchConfig(version)

      return true
    end

    releaseStreamSelection = ui.MenuButtonGroup({
      buttons = buttons,
      values = releaseStreams,
      selectedIndex = tableUtils.indexOf(releaseStreams, GAME.updater.activeVersion.releaseStream.name),
      onChange = function(group, value)
        self:playMoveSfx()
        local success = updateReleaseStreamConfig(value)
        if not success then
          -- the stream has no versions, so the updater must not be left launching it; removing it selects another
          -- stream, which comes back through onChange
          group:removeButtonByValue(value)
        end
      end
    })
  end

  ---@type MenuItem[]
  local generalMenuOptions = {
    ui.ButtonGroupMenuItem({title = "op_fps", buttonGroup = createToggleButtonGroup("show_fps")}),
    ui.ButtonGroupMenuItem({title = "op_ingame_infos", buttonGroup = createToggleButtonGroup("show_ingame_infos")}),
    ui.ButtonGroupMenuItem({title = "op_analytics", buttonGroup = createToggleButtonGroup("enable_analytics", function()
      analytics.init()
    end)}),
    ui.ButtonGroupMenuItem({title = "op_replay_public", buttonGroup = publicReplayButtonGroup}),
  }

  if releaseStreamSelection then
    generalMenuOptions[#generalMenuOptions+1] = ui.ButtonGroupMenuItem({title = "Release Stream", translate = false,
                                                                         buttonGroup = releaseStreamSelection})
  end

  generalMenuOptions[#generalMenuOptions + 1] = ui.ButtonMenuItem({title = "back", onClick = function()
    self:playCancelSfx()
    self:switchToScreen("baseMenu")
    if GAME.updater and GAME.updater.releaseStreams then
      if releaseStreamSelection.value ~= GAME.updater.activeReleaseStream.name then
        -- in fullscreen the messagebox would pop behind the window leading to confusion
        -- so make sure to un-fullscreen before popping this one
        if love.window.getFullscreen() and love.system.getOS() == "Windows" then
          GAME:toggleFullscreen()
        end
        love.window.showMessageBox("Changing Release Stream", "Please restart the game to launch the selected release stream")
      end
    end
  end})

  local menu = ui.Menu.createCenteredMenu(generalMenuOptions)
  return menu
end

function OptionsMenuScene:loadGraphicsMenu()
  local themeIndex
  local themeNames = {}
  for i, v in ipairs(themeIds) do
    themeNames[#themeNames + 1] = {text = v, translate = false}
    if config.theme == v then
      themeIndex = i
    end
  end
  local themeStepper = ui.Stepper({
    names = themeNames,
    values = themeIds,
    selectedIndex = themeIndex,
    onChange = function(value)
      self:playMoveSfx()
      themes[value]:preload()
      config.theme = value
      GAME:setTheme(themes[value])
      SoundController:stopMusic()
      self:updateMenuLanguage()
      self.backgroundImage = themes[config.theme].images.bg_main
      GAME.navigationStack:applyMusic()
    end
  })

  local function scaleSettingsChanged()
    local newPixelWidth, newPixelHeight = love.graphics.getDimensions()
    logger.debug("Updating canvas scale from options")
    local positionChanged, scaleChanged = GAME:updateCanvasPositionAndScale(newPixelWidth, newPixelHeight)
    if scaleChanged then
      GAME:refreshCanvasAndImagesForNewScale()
      GAME.showGameScaleUntil = GAME.timer + 10
    end
  end

  local function getFixedScaleSlider()
    local slider = ui.MenuSlider({
      min = 0.5,
      max = 3,
      value = config.gameScaleFixedValue or 1,
      tickAmount = 0.01,
      onlyChangeOnRelease = true, -- performance is bad so don't change till release
      onValueChange = function(slider)
        config.gameScaleFixedValue = JsonSafePrecision.toSafePrecision(slider.value)
        scaleSettingsChanged()
      end
    })
    return slider
  end

  local fixedScaleSlider = ui.SliderMenuItem({title = "op_scale_fixed_value", slider = getFixedScaleSlider()})
  local function updateFixedButtonGroupVisibility()
    if config.gameScaleType ~= "fixed" then
      self.menus.graphicsMenu:removeMenuItem(fixedScaleSlider.id)
    else
      if self.menus.graphicsMenu:containsMenuItemID(fixedScaleSlider.id) == false then
        self.menus.graphicsMenu:addMenuItem(3, fixedScaleSlider)
      end
    end
  end

  local scaleTypeData = {
    {value = "auto", text = "op_scale_auto"}, {value = "fit", text = "op_scale_fit"}, {value = "fixed", text = "op_scale_fixed"}
  }
  for index, value in ipairs(scaleTypeData) do
    value.index = index
  end

  local scaleButtonGroup = ui.MenuButtonGroup({
    buttons = tableUtils.map(scaleTypeData, function(scaleType)
      return ui.MenuButtonGroupChoice({text = scaleType.text})
    end),
    values = tableUtils.map(scaleTypeData, function(scaleType)
      return scaleType.value
    end),
    selectedIndex = tableUtils.first(scaleTypeData, function(scaleType)
      return scaleType.value == config.gameScaleType
    end).index,
    onChange = function(group, value)
      self:playMoveSfx()
      config.gameScaleType = value
      updateFixedButtonGroupVisibility()
      scaleSettingsChanged()
    end
  })

  local function getShakeIntensitySlider()
    local slider = ui.MenuSlider({
      min = 50,
      max = 100,
      value = (config.shakeIntensity * 100) or 100,
      tickAmount = 5,
      onValueChange = function(slider)
        config.shakeIntensity = JsonSafePrecision.toSafePrecision(slider.value / 100)
      end
    })
    return slider
  end

  -- the renderer is chosen in love.conf, so a change only applies on the next launch
  local rendererButtonGroup = ui.MenuButtonGroup({
    buttons = {ui.MenuButtonGroupChoice({text = "op_renderer_auto"}), ui.MenuButtonGroupChoice({text = "OpenGL", translate = false})},
    values = RendererSetting.VALUES,
    selectedIndex = tableUtils.indexOf(RendererSetting.VALUES, config.renderer),
    onChange = function(group, value)
      group:playMoveSfx()
      config.renderer = value
    end
  })

  ---@type MenuItem[]
  local graphicsMenuOptions = {
    ui.StepperMenuItem({title = "op_theme", stepper = themeStepper}),
    ui.ButtonGroupMenuItem({title = "op_scale", buttonGroup = scaleButtonGroup}),
    ui.SliderMenuItem({title = "op_portrait_darkness", slider = createConfigSlider("portrait_darkness", 0, 100)}),
    ui.ButtonGroupMenuItem({title = "op_popfx", buttonGroup = createToggleButtonGroup("popfx")}),
    ui.ButtonGroupMenuItem({title = "op_renderTelegraph", buttonGroup = createToggleButtonGroup("renderTelegraph")}),
    ui.ButtonGroupMenuItem({title = "op_renderAttacks", buttonGroup = createToggleButtonGroup("renderAttacks")}),
    ui.SliderMenuItem({title = "op_shakeIntensity", slider = getShakeIntensitySlider()}),
  }
  -- LÖVE 11 has only OpenGL
  if love.getVersion() >= 12 then
    graphicsMenuOptions[#graphicsMenuOptions + 1] = ui.ButtonGroupMenuItem({title = "op_renderer", buttonGroup = rendererButtonGroup})
  end
  graphicsMenuOptions[#graphicsMenuOptions + 1] = ui.ButtonMenuItem({title = "back", onClick = function()
    GAME.showGameScaleUntil = GAME.timer
    self:playCancelSfx()
    self:switchToScreen("baseMenu")
  end})

  local menu = ui.Menu.createCenteredMenu(graphicsMenuOptions)
  if config.gameScaleType == "fixed" then
    menu:addMenuItem(3, fixedScaleSlider)
  end
  return menu
end

function OptionsMenuScene:loadSoundMenu()
  local musicFrequencyIndexMap = {["stage"] = 1, ["often_stage"] = 2, ["either"] = 3, ["often_characters"] = 4, ["characters"] = 5}
  local musicFrequencyStepper = ui.Stepper({
    names = {
      {text = "op_only_stage"}, {text = "op_often_stage"}, {text = "op_stage_characters"}, {text = "op_often_characters"},
      {text = "op_only_characters"}
    },
    values = {"stage", "often_stage", "either", "often_characters", "characters"},
    selectedIndex = musicFrequencyIndexMap[config.use_music_from],
    onChange = function(value)
      self:playMoveSfx()
      config.use_music_from = value
    end
  })

  local audioMenuOptions = {
    ui.SliderMenuItem({title = "op_vol", slider = createConfigSlider("master_volume", 0, 100, function(slider)
        SoundController:setMasterVolume(slider.value)
      end)}),
    ui.SliderMenuItem({title = "op_vol_sfx", slider = createConfigSlider("SFX_volume", 0, 100, function()
        SoundController:applyConfigVolumes()
      end)}),
    ui.SliderMenuItem({title = "op_vol_music", slider = createConfigSlider("music_volume", 0, 100, function()
        SoundController:applyConfigVolumes()
      end)}),
      ui.ButtonGroupMenuItem({title = "op_menu_music",
                              buttonGroup = createToggleButtonGroup("enableMenuMusic", function() GAME.navigationStack:applyMusic() end)}),
      ui.StepperMenuItem({title = "op_use_music_from", stepper = musicFrequencyStepper}),
      ui.ButtonGroupMenuItem({title = "op_music_delay", buttonGroup = createToggleButtonGroup("danger_music_changeback_delay")}),
    ui.ButtonMenuItem({title = "mm_music_test", onClick = function()
        GAME.navigationStack:push(SoundTestScene())
      end}),
    ui.ButtonMenuItem({title = "back", onClick = function()
        self:playCancelSfx()
        self:switchToScreen("baseMenu")
      end})
  }

  local menu = ui.Menu.createCenteredMenu(audioMenuOptions)
  return menu
end

function OptionsMenuScene:loadDebugMenu()
  local debugMenu = DebugMenu.makeDebugMenu({
    showBackButton = true,
    onBack = function()
      self:switchToScreen("baseMenu")
    end,
    layoutRules = {sizing = {vertical = ui.Menu.screenHeightSizing()}}
  })
  return debugMenu
end

function OptionsMenuScene:loadAboutMenu()
  local aboutMenuOptions = {
    ui.ButtonMenuItem({title = "op_about_themes", onClick = function()
          self:playValidationSfx()
          love.system.openURL("https://github.com/panel-attack/panel-game/blob/beta/docs/themes.md")
        end}),
    ui.ButtonMenuItem({title = "op_about_characters", onClick = function()
          self:playValidationSfx()
          love.system.openURL("https://github.com/panel-attack/panel-game/blob/beta/docs/characters.md")
        end}),
    ui.ButtonMenuItem({title = "op_about_stages", onClick = function()
          self:playValidationSfx()
          love.system.openURL("https://github.com/panel-attack/panel-game/blob/beta/docs/stages.md")
        end}),
    ui.ButtonMenuItem({title = "op_about_panels", onClick = function()
          self:playValidationSfx()
          love.system.openURL("https://github.com/panel-attack/panel-game/blob/beta/docs/panels.md")
        end}),
    ui.ButtonMenuItem({title = "op_about_puzzles", onClick = function()
          self:playValidationSfx()
          love.system.openURL("https://github.com/panel-attack/panel-game/blob/beta/docs/puzzles.md")
        end}),
    ui.ButtonMenuItem({title = "op_about_attack_files", onClick = function()
          self:playValidationSfx()
          love.system.openURL("https://github.com/panel-attack/panel-game/blob/beta/docs/training.txt")
        end}),
    ui.ButtonMenuItem({title = "op_about_installing_mods", onClick = function()
          self:playValidationSfx()
          love.system.openURL("https://github.com/panel-attack/panel-game/blob/beta/docs/installMods.md")
        end}),
    ui.ButtonMenuItem({title = "op_system_info", onClick = function()
          self:playValidationSfx()
          self:switchToScreen("systemInfo")
        end}),
    ui.ButtonMenuItem({title = "back", onClick = function()
          self:playCancelSfx()
          self:switchToScreen("baseMenu")
        end})
  }

  local menu = ui.Menu.createCenteredMenu(aboutMenuOptions)
  return menu
end

--- Builds the list of servers whose user ID can be modified.
--- The main server is always listed so an existing ID can be entered before the first login on a new device.
---@return Menu
function OptionsMenuScene:loadModifyUserIdMenu()
  local modifyUserIdOptions = {}
  local function addServerItem(serverIp)
    modifyUserIdOptions[#modifyUserIdOptions + 1] = ui.ButtonMenuItem({title = serverIp, translate = false, onClick = function()
        GAME.navigationStack:push(SetUserIdMenuScene({serverIp = serverIp}))
      end})
  end

  addServerItem(consts.SERVER_LOCATION)
  local userIDDirectories = fileUtils.getFilteredDirectoryItems("servers")
  for i = 1, #userIDDirectories do
    if userIDDirectories[i] ~= consts.SERVER_LOCATION and fileUtils.exists("servers/" .. userIDDirectories[i] .. "/user_id.txt") then
      addServerItem(userIDDirectories[i])
    end
  end
  modifyUserIdOptions[#modifyUserIdOptions + 1] = ui.ButtonMenuItem({title = "back", onClick = function()
        self:playCancelSfx()
        self:switchToScreen("baseMenu")
      end})

  return ui.Menu.createCenteredMenu(modifyUserIdOptions)
end

function OptionsMenuScene:load()
  self.menus = self:loadScreens()

  self.backgroundImage = themes[config.theme].images.bg_main
  self.uiRoot:addChild(self.menus.baseMenu)
  self.uiRoot:focusChild(self.menus.baseMenu, InputSource.anyPlayer)
end

function OptionsMenuScene:updateSelf(dt)
  self.backgroundImage:play(self.animator)
end

function OptionsMenuScene:drawSelf()
  self.backgroundImage:draw()
end

return OptionsMenuScene
