local ui = require("client.src.ui")
local analytics = require("client.src.analytics")
local SoundTestScene = require("client.src.scenes.SoundTestScene")
local SoundController = require("client.src.music.SoundController")
local RendererSetting = require("client.src.graphics.RendererSetting")
local ModManagementScene = require("client.src.scenes.ModManagementScene")
local SetNameMenuScene = require("client.src.scenes.SetNameMenuScene")
local SetUserIdMenuScene = require("client.src.scenes.SetUserIdMenuScene")
local SystemInfoScene = require("client.src.scenes.SystemInfoScene")
local MenuScene = require("client.src.scenes.MenuScene")
local system = require("client.src.system")
local DebugSettings = require("client.src.debug.DebugSettings")
local DebugMenu = require("client.src.debug.DebugMenu")
local JsonSafePrecision = require("common.data.JsonSafePrecision")

local PAGE_TEXT_SIZES = ui.MenuItem.TEXT_SIZES
local GUIDES_URL = "https://github.com/panel-attack/panel-game/blob/beta/docs/"
local GUIDES = {
  {title = "menu_guide_themes", page = "themes.md"},
  {title = "mod_manage_characters", page = "characters.md"},
  {title = "mod_manage_stages", page = "stages.md"},
  {title = "menu_guide_panels", page = "panels.md"},
  {title = "menu_guide_puzzles", page = "puzzles.md"},
  {title = "menu_guide_attack_files", page = "training.txt"},
  {title = "op_about_installing_mods", page = "installMods.md"},
}

-- What Settings' pages keep while they aren't shown, made once by the scene that opens Settings
---@class SettingsState
---@field pickedReleaseStream string? the release stream the updater launches next, nil until General is first entered
---@field releaseStreamChoices table[]? the release streams General offers, without those found to have no version to launch

-- The pages the main menu's Settings opens, each a menu scene of the scene that opens Settings, their rows in the smaller text of a
-- page of settings. General, Graphics, Audio and Developer change settings in place, and changing one applies it; config writes
-- them when the game quits. Language picks the language, and Profile, Mods and About open what their rows name.
local SettingsPages = {}

-- Writes every open scene's texts again, in the language and font now in use
local function refreshOpenScenes()
  for _, openScene in ipairs(GAME.navigationStack.scenes) do
    openScene:refreshLocalization()
  end
end

-- Makes the updater launch the latest version of the release stream next time, first asking the server for the stream's
-- versions when none is installed
---@param streamName string
---@return boolean # false when the stream has no version to launch
function SettingsPages.launchReleaseStream(streamName)
  local updater = GAME.updater
  local releaseStream = updater.releaseStreams[streamName]
  local version = updater.getLatestInstalledVersion(releaseStream)
  if not version then
    if not updater:updateAvailable(releaseStream) then
      updater:getAvailableVersions(releaseStream)
      while updater.state ~= GAME_UPDATER_STATES.idle do
        updater:update()
      end
    end
    if not updater:updateAvailable(releaseStream) then
      return false
    end
    table.sort(releaseStream.availableVersions, function(a, b)
      return a.version > b.version
    end)
    version = releaseStream.availableVersions[1]
  end
  updater:writeLaunchConfig(version)
  return true
end

-- Tells the player to restart the game when the release stream picked is not the one running
---@param streamName string
function SettingsPages.askForRestartOnAnotherReleaseStream(streamName)
  if streamName ~= GAME.updater.activeReleaseStream.name then
    -- in fullscreen the message box would pop up behind the window, so leave fullscreen first
    if love.window.getFullscreen() and love.system.getOS() == "Windows" then
      GAME:toggleFullscreen()
    end
    love.window.showMessageBox("Changing Release Stream", "Please restart the game to launch the selected release stream")
  end
end

-- Returns the names of the updater's release streams in its releaseStreams.json's order, or by name from an updater too old to
-- keep that order
---@return string[]
local function getReleaseStreamNames()
  local updater = GAME.updater
  if updater.releaseStreamNames then
    return updater.releaseStreamNames
  end
  local names = {}
  for name in pairs(updater.releaseStreams) do
    names[#names + 1] = name
  end
  table.sort(names)
  return names
end

-- Returns the row picking the release stream the updater launches next, in releaseStreams.json's order, starting from the one
-- picked. A stream without a version to launch is dropped from the choices, so the updater never launches nothing.
---@param state SettingsState
---@return MenuRow
local function createReleaseStreamRow(state)
  if not state.releaseStreamChoices then
    state.releaseStreamChoices = {}
    for _, name in ipairs(getReleaseStreamNames()) do
      state.releaseStreamChoices[#state.releaseStreamChoices + 1] = {value = name, text = name, translate = false}
    end
  end
  local choices = state.releaseStreamChoices
  local row = ui.SettingRows.createButtonGroupRow("Release stream", choices, function()
    return state.pickedReleaseStream
  end, function(streamName, group)
    if SettingsPages.launchReleaseStream(streamName) then
      state.pickedReleaseStream = streamName
    else
      for i, choice in ipairs(choices) do
        if choice.value == streamName then
          table.remove(choices, i)
          break
        end
      end
      group:removeButtonByValue(streamName)
    end
  end)
  row.translate = false
  return row
end

-- Returns General: what the game shows and sends, and the release stream when the game runs under the updater. The
-- stream left picked is launched next, and leaving General asks for a restart when it isn't the one running.
---@param owner Scene the scene that opens Settings
---@param state SettingsState
---@return MenuScene
function SettingsPages.createGeneralScene(owner, state)
  ---@type MenuSceneOptions
  local options = {title = "op_general", textSizes = PAGE_TEXT_SIZES, rows = {
    ui.SettingRows.createConfigSwitchRow("op_fps", "show_fps"),
    ui.SettingRows.createConfigSwitchRow("menu_ingame_info", "show_ingame_infos"),
    ui.SettingRows.createConfigSwitchRow("menu_analytics", "enable_analytics", function()
      analytics.init()
    end),
    ui.SettingRows.createPickerRow("op_replay_public", {
      {value = "with my name", text = "op_replay_public_with_name"},
      {value = "anonymously", text = "op_replay_public_anonymously"},
      {value = "not at all", text = "op_replay_public_no"},
    }, function()
      return config.save_replays_publicly
    end, function(value)
      config.save_replays_publicly = value
    end),
  }}
  if GAME.updater and GAME.updater.releaseStreams and GAME_UPDATER_STATES then
    if not state.pickedReleaseStream then
      state.pickedReleaseStream = GAME.updater.activeVersion.releaseStream.name
      GAME.updater:writeLaunchConfig(GAME.updater.activeVersion)
    end
    options.rows[#options.rows + 1] = createReleaseStreamRow(state)
    options.onLeave = function()
      SettingsPages.askForRestartOnAnotherReleaseStream(state.pickedReleaseStream)
    end
  end
  return MenuScene(owner, options)
end

-- Switches to the theme with only its menu graphics loaded, which leaving Graphics completes, and has the open scenes and the
-- scene showing the setting follow it
---@param themeId string
---@param scene Scene
local function switchTheme(themeId, scene)
  GAME:switchTheme(themeId)
  refreshOpenScenes()
  scene:refresh()
  GAME.navigationStack:applyMusic()
end

---@param getScene fun(): MenuScene returns the Graphics page's scene, whose rows a picked scale or renderer changes, whose music
--- follows a switched theme and over which the renderer's warning shows
---@return MenuRow[]
local function createGraphicsRows(getScene)
  local function showRowsAgain()
    getScene().page:refresh()
  end
  local themeChoices = {}
  for i, themeId in ipairs(themeIds) do
    themeChoices[i] = {value = themeId, text = themeId, translate = false}
  end
  local rows = {
    ui.SettingRows.createPickerRow("op_theme", themeChoices, function()
      return config.theme
    end, function(themeId)
      switchTheme(themeId, getScene())
    end),
    ui.SettingRows.createConfigPickerRow("op_scale", "gameScaleType", {
      {value = "auto", text = "op_scale_auto"}, {value = "fit", text = "op_scale_fit"}, {value = "fixed", text = "op_scale_fixed"},
    }, function()
      GAME:applyScaleSettings()
      showRowsAgain()
    end),
  }
  if config.gameScaleType == "fixed" then
    local scaleRange = {min = 0.5, max = 3, tickAmount = 0.01, onlyChangeOnRelease = true}
    rows[#rows + 1] = ui.SettingRows.createSliderRow("op_scale_fixed_value", scaleRange, function()
      return config.gameScaleFixedValue or 1
    end, function(scale)
      config.gameScaleFixedValue = JsonSafePrecision.toSafePrecision(scale)
      GAME:applyScaleSettings()
    end)
  end
  rows[#rows + 1] = ui.SettingRows.createSwitchRow("op_fullscreen", function()
    return love.window.getFullscreen()
  end, function(isFullscreen)
    if isFullscreen ~= love.window.getFullscreen() then
      GAME:toggleFullscreen()
    end
  end)
  rows[#rows + 1] = ui.SettingRows.createConfigPercentRow("op_portrait_darkness", "portrait_darkness")
  rows[#rows + 1] = ui.SettingRows.createConfigSwitchRow("op_popfx", "popfx")
  rows[#rows + 1] = ui.SettingRows.createConfigSwitchRow("op_renderTelegraph", "renderTelegraph")
  rows[#rows + 1] = ui.SettingRows.createConfigSwitchRow("op_renderAttacks", "renderAttacks")
  rows[#rows + 1] = ui.SettingRows.createSliderRow("op_shakeIntensity", {min = 50, max = 100, tickAmount = 5}, function()
    return (config.shakeIntensity or 1) * 100
  end, function(percent)
    config.shakeIntensity = JsonSafePrecision.toSafePrecision(percent / 100)
  end)
  -- LÖVE 11 has only OpenGL; the renderer is chosen in love.conf, so a change only applies on the next launch
  if love.getVersion() >= 12 then
    rows[#rows + 1] = ui.SettingRows.createPickerRow("op_renderer", {
      {value = RendererSetting.AUTO, text = "op_renderer_auto"}, {value = RendererSetting.OPENGL, text = "OpenGL", translate = false},
    }, function()
      return config.renderer
    end, function(renderer)
      ui.ConfirmOverlay({text = "op_renderer_warning", confirmTitle = "op_renderer_confirm", onConfirm = function()
        config.renderer = renderer
        showRowsAgain()
      end, onCancel = showRowsAgain}):show(getScene().uiRoot)
    end)
  end
  return rows
end

-- Returns Graphics: the theme, the scale and the effects. Picking a scale or a renderer shows its rows again. Leaving it stops
-- showing a changed scale and fully loads the theme left picked.
---@param owner Scene the scene that opens Settings
---@return MenuScene
function SettingsPages.createGraphicsScene(owner)
  local scene
  local function getScene()
    return scene
  end
  scene = MenuScene(owner, {title = "op_graphics", textSizes = PAGE_TEXT_SIZES, rows = function()
    return createGraphicsRows(getScene)
  end, onLeave = function()
    GAME.showGameScaleUntil = GAME.timer
    GAME:loadCurrentThemeFully()
  end})
  return scene
end

-- Returns Audio: the volumes, the music and the sound test
---@param owner Scene the scene that opens Settings, whose music follows the menu music setting
---@return MenuScene
function SettingsPages.createAudioScene(owner)
  local dangerMusicDelayRow = ui.SettingRows.createConfigSwitchRow("op_music_delay", "danger_music_changeback_delay")
  dangerMusicDelayRow.subtitle = "op_music_delay_sub"
  return MenuScene(owner, {title = "op_audio", textSizes = PAGE_TEXT_SIZES, rows = {
    ui.SettingRows.createConfigPercentRow("op_vol", "master_volume", function(volume)
      SoundController:setMasterVolume(volume)
    end),
    ui.SettingRows.createConfigPercentRow("op_vol_sfx", "SFX_volume", function()
      SoundController:applyConfigVolumes()
    end),
    ui.SettingRows.createConfigPercentRow("op_vol_music", "music_volume", function()
      SoundController:applyConfigVolumes()
    end),
    ui.SettingRows.createConfigSwitchRow("op_menu_music", "enableMenuMusic", function()
      GAME.navigationStack:applyMusic()
    end),
    ui.SettingRows.createPickerRow("op_use_music_from", {
      {value = "stage", text = "op_only_stage"}, {value = "often_stage", text = "op_often_stage"},
      {value = "either", text = "op_stage_characters"}, {value = "often_characters", text = "op_often_characters"},
      {value = "characters", text = "op_only_characters"},
    }, function()
      return config.use_music_from
    end, function(value)
      config.use_music_from = value
    end),
    dangerMusicDelayRow,
    {title = "mm_music_test", opens = function()
      return SoundTestScene()
    end},
  }})
end

---@return string # the name of the language in use, written in itself
function SettingsPages.getCurrentLanguageName()
  local currentCode = Localization:getCurrentLanguageCode()
  for _, language in ipairs(Localization:getLanguages()) do
    if language.code == currentCode then
      return language.name
    end
  end
  return currentCode
end

-- Returns Language: every language, each named in itself and the one in use checked. Picking one writes the open scenes in it
-- straight away.
---@param owner Scene the scene that opens Settings
---@return MenuScene
function SettingsPages.createLanguageScene(owner)
  local rows = {}
  for i, language in ipairs(Localization:getLanguages()) do
    rows[i] = {title = language.name, translate = false, isChecked = function()
      return Localization:getCurrentLanguageCode() == language.code
    end, open = function(page)
      config.language_code = language.code
      GAME:setLanguage(language.code)
      refreshOpenScenes()
      page:refresh()
    end}
  end
  return MenuScene(owner, {title = "op_language", textSizes = PAGE_TEXT_SIZES, rows = rows})
end

---@return string? # the player's name, nil before they set one
local function getPlayerName()
  if config.name and config.name ~= "" then
    return config.name
  end
end

-- Returns Profile's rows: the player's name, opening the scene that changes it, and their online ID on each server they can set
-- one for, opening that server's ID
---@return MenuRow[]
local function createProfileRows()
  local rows = {
    {title = "menu_name", subtitle = "menu_name_sub", badge = getPlayerName, opens = function()
      return SetNameMenuScene()
    end},
  }
  for _, serverIp in ipairs(SetUserIdMenuScene.getServers()) do
    rows[#rows + 1] = {title = "menu_edit_online_id", subtitle = serverIp, translateSubtitle = false, opens = function()
      return SetUserIdMenuScene({serverIp = serverIp})
    end}
  end
  return rows
end

-- Returns Profile, its rows made again each time it is shown, for the servers the player has an ID on now
---@param owner Scene the scene that opens Settings
---@return MenuScene
function SettingsPages.createProfileScene(owner)
  return MenuScene(owner, {title = "menu_profile", textSizes = PAGE_TEXT_SIZES, rows = createProfileRows})
end

-- Returns Mods: each kind of mod with how many of its mods are on, opening mod management on its tab, then a row showing the save
-- folder new mods go in, where the system can show it
---@param owner Scene the scene that opens Settings
---@return MenuScene
function SettingsPages.createModsScene(owner)
  local rows = {}
  for i, tab in ipairs(ModManagementScene.TABS) do
    rows[i] = {title = tab.title, subtitle = "menu_mods_order_sub", badge = function()
      return loc("menu_mods_on", tab.loader.tree:countModsOn())
    end, opens = function()
      return ModManagementScene({tab = tab})
    end}
  end
  if system.supportsSaveDirectoryOpen() then
    rows[#rows + 1] = {title = "menu_open_save_folder", subtitle = "menu_open_save_folder_sub", open = function()
      system.openSaveDirectory()
    end}
  end
  return MenuScene(owner, {title = "menu_mods", textSizes = PAGE_TEXT_SIZES, rows = rows})
end

-- Opens the guide's webpage
---@param page string the guide's file in the game's docs, such as themes.md
function SettingsPages.openGuide(page)
  love.system.openURL(GUIDES_URL .. page)
end

-- Returns About: the guides, each opening its webpage, then the system's information
---@param owner Scene the scene that opens Settings
---@return MenuScene
function SettingsPages.createAboutScene(owner)
  local rows = {}
  for i, guide in ipairs(GUIDES) do
    rows[i] = {title = guide.title, subtitle = "menu_guide_sub", open = function()
      SettingsPages.openGuide(guide.page)
    end}
  end
  rows[#rows + 1] = {title = "menu_system_info", subtitle = "menu_system_info_sub", opens = function()
    return SystemInfoScene()
  end}
  return MenuScene(owner, {title = "op_about", textSizes = PAGE_TEXT_SIZES, rows = rows})
end

-- Returns Developer: the debug settings, each named in English as the debug menu names it
---@param owner Scene the scene that opens Settings
---@return MenuScene
function SettingsPages.createDeveloperScene(owner)
  local rows = {}
  for i, definition in ipairs(DebugSettings.getDefinitions()) do
    rows[i] = {title = definition.label, translate = false, createItem = function(options)
      return DebugMenu.createSettingItem(definition, options)
    end}
  end
  return MenuScene(owner, {title = "menu_developer", textSizes = PAGE_TEXT_SIZES, rows = rows})
end

return SettingsPages
