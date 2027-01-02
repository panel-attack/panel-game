local MainMenuScene = require("client.src.scenes.MainMenuScene")
local BugReport = require("client.src.BugReport")
local SceneRecorder = require("client.tests.SceneRecorder")
local Theme = require("client.src.mods.Theme")
local DebugSettings = require("client.src.debug.DebugSettings")
local ReleaseBuild = require("client.tests.ReleaseBuild")
local MenuBackground = require("client.src.graphics.MenuBackground")
local GameModes = require("common.data.GameModes")
local SetUserIdMenuScene = require("client.src.scenes.SetUserIdMenuScene")
local SystemInfoScene = require("client.src.scenes.SystemInfoScene")
local NetClient = require("client.src.network.NetClient")
local system = require("client.src.system")
local consts = require("common.engine.consts")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local tableUtils = require("common.lib.tableUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual
local settle = SceneRecorder.settle

local IDLE = 0

-- Runs the test with a theme at the given path selected, putting the real theme back afterwards
local function withTheme(path, test)
  local originalTheme = config.theme
  themes.MainMenuTestTheme = setmetatable({path = path, images = themes[originalTheme].images}, {__index = Theme})
  config.theme = "MainMenuTestTheme"
  local ok, err = pcall(test)
  config.theme = originalTheme
  themes.MainMenuTestTheme = nil
  if not ok then
    error(err, 0)
  end
end

-- A theme without a main menu scene only draws its main menu image
local function testHasNoSceneWithoutAMainMenuScene()
  local mainMenu = MainMenuScene()

  assert(mainMenu.showsMenuBackground, "The main menu shows the menu background")
  assert(#MenuBackground.get().drawables == 0, "There is no main menu scene to draw")
end

-- Switching in Settings to a theme with a main menu scene shows it on the main menu's next update
local function testShowsTheSceneAfterSwitchingToAThemeWithOne()
  local mainMenu = MainMenuScene()

  themes.MainMenuTestTheme.path = Theme.defaultThemeDirectoryPath
  mainMenu:updateAnimations(0)

  assert(#MenuBackground.get().drawables > 0, "The new theme's main menu scene should be drawn")
end

-- A theme with a main menu scene loads it to draw in place of its main menu image
local function testLoadsTheMainMenuScene()
  local mainMenu = MainMenuScene()

  assert(mainMenu.showsMenuBackground, "The main menu shows the menu background")
  assert(#MenuBackground.get().drawables > 0, "The main menu scene should have something to draw")
end

-- Returns whether drawing the main menu, after it became the active scene again, draws the theme's main menu image
local function drawsTheMainMenuImage(mainMenu)
  local theme = themes.MainMenuTestTheme
  local realImages = theme.images
  local drawn = false
  theme.images = setmetatable({bg_main = {draw = function() drawn = true end, play = function() end, stop = function() end}},
                              {__index = realImages})
  local ok, err = pcall(function()
    mainMenu:refresh()
    mainMenu:drawBackground()
  end)
  theme.images = realImages
  if not ok then
    error(err, 0)
  end
  return drawn
end

-- The main menu scene replaces the main menu image, so the image isn't drawn under it
local function testDoesNotDrawTheImageUnderTheScene()
  assert(not drawsTheMainMenuImage(MainMenuScene()), "The main menu image should not be drawn under the scene")
end

local function testDrawsTheImageWithoutAScene()
  assert(drawsTheMainMenuImage(MainMenuScene()), "A theme without a main menu scene should draw its main menu image")
end

-- Switching in Settings to a theme without a main menu scene shows its image on the first draw after
local function testDrawsTheNewImageRightAfterSwitchingToAThemeWithoutAScene()
  local mainMenu = MainMenuScene()

  themes.MainMenuTestTheme.path = "client/tests/SceneAnimationTestData/FirstTheme"

  assert(drawsTheMainMenuImage(mainMenu), "The new theme's image should be drawn, not the old theme's scene")
end

-- Runs the test on a navigation stack showing a new main menu, as the game shows it, on a 1280x720 screen
---@param test fun(stack: NavigationStack, mainMenu: MainMenuScene, recording: SceneRecording)
local function withMainMenu(test)
  local mainMenu = MainMenuScene()
  SceneRecorder.runOnStack(mainMenu, function(recording, stack)
    test(stack, mainMenu, recording)
  end, 1280, 720)
end

---@param stack NavigationStack
---@return MenuPage # the page of the scene shown
local function shownPage(stack)
  return stack:getActiveScene().page
end

---@param stack NavigationStack
---@return MenuRows # the rows of the scene shown
local function shownMenuRows(stack)
  return SceneRecorder.getShownMenuRows(stack)
end

-- Dispatches a frame in which every device makes the press to the scene shown, then settles
---@param stack NavigationStack
---@param press UIKeyPress
local function press(stack, press)
  TestInput.dispatchToScene(stack:getActiveScene(), press)
  settle()
end

-- Returns the version lines the scene shows
---@param scene Scene
---@return UiElement?
local function versionLabelsOf(scene)
  for _, child in ipairs(scene.uiRoot.children) do
    if child.TYPE == "VersionLabels" then
      return child
    end
  end
end

-- Returns an updater on the stable stream at version 1.2 that answers whether an update is available with updateFound
---@param updateFound boolean
---@return table
local function fakeUpdater(updateFound)
  local stream = {name = "stable"}
  return {
    activeReleaseStream = stream,
    activeVersion = {version = "1.2", releaseStream = stream},
    version = {major = 2, minor = 0},
    state = IDLE,
    update = function() end,
    getAvailableVersions = function() end,
    updateAvailable = function()
      return updateFound
    end
  }
end

-- Runs the test with GAME.updater and GAME_UPDATER_STATES standing in for the game's, and puts back what the game knows of
-- updates afterwards
---@param updater table
---@param test function
local function withUpdater(updater, test)
  local oldUpdater, oldStates = GAME.updater, GAME_UPDATER_STATES
  local isUpdateAvailable, isUpdateCheckAnswered = GAME.isUpdateAvailable, GAME.isUpdateCheckAnswered
  GAME.updater = updater
  GAME_UPDATER_STATES = {idle = IDLE, checkingForUpdates = 1, downloading = 2}
  local ok, err = pcall(test)
  GAME.updater, GAME_UPDATER_STATES = oldUpdater, oldStates
  GAME.isUpdateAvailable, GAME.isUpdateCheckAnswered = isUpdateAvailable, isUpdateCheckAnswered
  assert(ok, err)
end

-- The version is right aligned 5 from the screen's right edge, its line's middle 15 above the bottom, where it always was, and
-- the hints end left of it
local function testTheVersionSitsInTheBottomRightCornerRightOfTheHints()
  withUpdater(fakeUpdater(false), function()
    withMainMenu(function(stack, mainMenu)
      local lines = assert(versionLabelsOf(mainMenu)).children
      local label = lines[#lines]
      local x, y = label:getScreenPos()
      local rect = label.layoutRect
      assert(label.text:find("^PA Version: "), label.text)
      assert(math.abs(x + rect.width - 1275) <= 1, "the version's right edge is not at 1275, but at " .. x + rect.width)
      assert(math.abs(y + rect.height / 2 - 705) <= 1, "the version's line is not centered on 705, its top is at " .. y)
      local hints = stack.hintBar.hints
      local hintX = hints[#hints]:getScreenPos()
      assert(hintX + hints[#hints].layoutRect.width <= x - 24, "the hints end at " .. hintX + hints[#hints].layoutRect.width ..
             ", not 24 left of the version at " .. x)
    end)
  end)
  logger.trace("passed test testTheVersionSitsInTheBottomRightCornerRightOfTheHints")
end

-- runs testFunction with the debug server rows shown or not, restoring them afterwards
local function withDebugRows(showDebugServers, testFunction)
  local originalServers = DebugSettings.showDebugServers()
  DebugSettings.set("showDebugServers", showDebugServers)
  local success, err = pcall(testFunction)
  DebugSettings.set("showDebugServers", originalServers)
  if not success then
    error(err, 0)
  end
end

-- runs testFunction and puts the config fields back as they were afterwards
local function withConfigKept(fields, testFunction)
  local original = {}
  for _, field in ipairs(fields) do
    original[field] = config[field]
  end
  local success, err = pcall(testFunction)
  for _, field in ipairs(fields) do
    config[field] = original[field]
  end
  if not success then
    error(err, 0)
  end
end

---@param stack NavigationStack
---@return string # the title of the row selected in the menu the player is in
local function selectedTitle(stack)
  local menuRows = shownMenuRows(stack)
  return menuRows.shownRows[menuRows.menu.selectedIndex].title
end

---@param rows MenuRow[]
---@return string
local function titlesOf(rows)
  local titles = {}
  for i, row in ipairs(rows) do
    titles[i] = row.title
  end
  return table.concat(titles, ",")
end

---@param rows MenuRow[]
---@param title string
---@return MenuRow
local function rowIn(rows, title)
  for _, row in ipairs(rows) do
    if row.title == title then
      return row
    end
  end
  error("no row titled " .. title)
end

---@param stack NavigationStack
---@param title string
---@return MenuRow # the row of the menu the player is in with the title
local function rowTitled(stack, title)
  return rowIn(shownMenuRows(stack).shownRows, title)
end

-- Opens the row of the menu the player is in with the title, as a select on it does
---@param stack NavigationStack
---@param title string
local function openRow(stack, title)
  shownMenuRows(stack):openRow(rowTitled(stack, title))
  settle()
end

---@param rows MenuRow[]
---@param title string
---@return MenuRow[] # the rows of the menu that the row with the title opens, made without opening it
local function menuRowsOf(rows, title)
  local opens = assert(rowIn(rows, title).opens, title .. " opens a scene")
  return SceneRecorder.getMenuRows(assert(opens(), title .. " opens a menu")).shownRows
end

---@param stack NavigationStack
---@param title string
---@return MenuRow[] # the rows of the page that the row of the menu the player is in opens
local function pageRowsOf(stack, title)
  return menuRowsOf(shownMenuRows(stack).shownRows, title)
end

-- Opens Settings, then the page of its row with the title, and selects the page's row with the title, as down presses do
---@param stack NavigationStack
---@param pageTitle string
---@param rowTitle string
---@return MenuItem # the page's item the player is on
local function selectPageRow(stack, pageTitle, rowTitle)
  openRow(stack, "menu_settings")
  openRow(stack, pageTitle)
  assertEqual(stack:getActiveScene():getTitle(), loc(pageTitle), "The page open goes into")
  local menu = shownMenuRows(stack).menu
  while selectedTitle(stack) ~= rowTitle do
    press(stack, UIKeyPress.DOWN)
  end
  return menu.menuItems[menu.selectedIndex]
end

-- Back at Home selects Quit, as the main menu always did, and back on Quit quits
local function testBackAtHomeSelectsQuitThenQuits()
  withDebugRows(false, function()
    withMainMenu(function(stack)
      local quit = love.event.quit
      local quits = 0
      love.event.quit = function()
        quits = quits + 1
      end
      local ok, err = pcall(function()
        press(stack, UIKeyPress.BACK)
        assertEqual(selectedTitle(stack), "mm_quit", "The row back at Home selects")
        assertEqual(quits, 0, "The times the first back quit")
        press(stack, UIKeyPress.BACK)
        assertEqual(quits, 1, "The times back on Quit quit")
      end)
      love.event.quit = quit
      assert(ok, err)
    end)
  end)
  logger.trace("passed test testBackAtHomeSelectsQuitThenQuits")
end

local function testHomeHasTheSixTopLevelRows()
  withDebugRows(false, function()
    local mainMenu = MainMenuScene()
    assertEqual(titlesOf(mainMenu.menuRows.shownRows),
                "menu_single_player,menu_multiplayer,menu_online,menu_replays,menu_settings,mm_quit", "Home's rows")
  end)
  logger.trace("passed test testHomeHasTheSixTopLevelRows")
end

local function testSinglePlayerHoldsTheOnePlayerModes()
  withDebugRows(false, function()
    withMainMenu(function(stack)
      openRow(stack, "menu_single_player")
      assertEqual(titlesOf(shownMenuRows(stack).shownRows),
                  "menu_challenge,menu_missions,menu_endless,menu_time_attack,menu_vs_yourself,menu_training", "Single Player's rows")
    end)
  end)
  logger.trace("passed test testSinglePlayerHoldsTheOnePlayerModes")
end

local function testMultiplayerHoldsTheLocalModes()
  withDebugRows(false, function()
    withMainMenu(function(stack)
      openRow(stack, "menu_multiplayer")
      assertEqual(titlesOf(shownMenuRows(stack).shownRows), "menu_versus,menu_time_attack", "Multiplayer's rows")
    end)
  end)
  logger.trace("passed test testMultiplayerHoldsTheLocalModes")
end

-- Settings lists the pages and the other screens it opens
local function testSettingsHoldsThePagesAndTheOtherScreens()
  withDebugRows(false, function()
    withMainMenu(function(stack)
      openRow(stack, "menu_settings")
      assertEqual(titlesOf(shownMenuRows(stack).shownRows), "op_general,op_graphics,op_audio,op_language,menu_controls,menu_profile," ..
                  "menu_mods,op_help,menu_developer", "Settings' rows")
    end)
  end)
  logger.trace("passed test testSettingsHoldsThePagesAndTheOtherScreens")
end

-- Every row of Home and the menus above it has an icon and a line under its title from the localization file, or a badge beside
-- it
local function testEveryRowShowsItsIconAndItsLine()
  withDebugRows(false, function()
    local home = MainMenuScene().menuRows.shownRows
    for _, rows in ipairs({home, menuRowsOf(home, "menu_single_player"), menuRowsOf(home, "menu_multiplayer"),
                           menuRowsOf(home, "menu_settings")}) do
      for _, row in ipairs(rows) do
        assert(row.icon ~= nil, "The row " .. row.title .. " should have an icon")
        assert(loc(row.title):sub(1, 1) ~= "#", "The title " .. row.title .. " should be in the localization file")
        assert(row.badge or row.subtitle and loc(row.subtitle):sub(1, 1) ~= "#",
               "The line under " .. row.title .. " should be in the localization file")
      end
    end
  end)
  logger.trace("passed test testEveryRowShowsItsIconAndItsLine")
end

local function testDebugServersFollowOnline()
  withDebugRows(true, function()
    assertEqual(titlesOf(MainMenuScene().menuRows.shownRows),
                "menu_single_player,menu_multiplayer,menu_online,Beta Server,Localhost Server,menu_replays,menu_settings,mm_quit",
                "Home's rows with the debug servers")
  end)
  logger.trace("passed test testDebugServersFollowOnline")
end

-- Home shows the debug rows as the debug settings are once the player comes back to it
local function testHomeFollowsTheDebugSettingsOnComingBack()
  withDebugRows(false, function()
    withMainMenu(function(stack, mainMenu)
      openRow(stack, "menu_settings")
      DebugSettings.set("showDebugServers", true)
      settle()
      assertEqual(stack:getActiveScene():getTitle(), loc("menu_settings"), "The menu the player stays in")
      press(stack, UIKeyPress.BACK)
      assert(stack:getActiveScene() == mainMenu, "back from Settings returns Home")
      assertEqual(#mainMenu.menuRows.shownRows, 8, "Home's rows with the debug servers turned on meanwhile")
    end)
  end)
  logger.trace("passed test testHomeFollowsTheDebugSettingsOnComingBack")
end

-- Home's rows change with the debug settings while the player is deeper in, so backing out finds the row they opened by what
-- it is, not by where it was
local function testBackingOutSelectsTheOpenedRowAfterHomesRowsChanged()
  for _, showDebugServers in ipairs({false, true}) do
    withDebugRows(showDebugServers, function()
      withMainMenu(function(stack)
        openRow(stack, "menu_settings")
        DebugSettings.set("showDebugServers", not showDebugServers)
        press(stack, UIKeyPress.BACK)
        assertEqual(selectedTitle(stack), "menu_settings", "The row backing out selects")
      end)
    end)
  end
  logger.trace("passed test testBackingOutSelectsTheOpenedRowAfterHomesRowsChanged")
end

local function testRefreshingHomeKeepsTheSelectedRowAfterItsRowsChanged()
  withDebugRows(false, function()
    withMainMenu(function(stack, mainMenu)
      mainMenu.menuRows.menu:setSelectedIndex(4)
      assertEqual(mainMenu.menuRows.shownRows[4].title, "menu_replays", "The fourth row")
      DebugSettings.set("showDebugServers", true)
      mainMenu:refresh()
      assertEqual(selectedTitle(stack), "menu_replays", "The row selected after refreshing")
    end)
  end)
  logger.trace("passed test testRefreshingHomeKeepsTheSelectedRowAfterItsRowsChanged")
end

---@param rows MenuRow[]
---@return string # each row's kind of item, or open for a row without one of its own
local function itemTypesOf(rows)
  local types = {}
  for i, row in ipairs(rows) do
    types[i] = "open"
    local createItem = row.createItem
    if createItem then
      types[i] = createItem({title = row.title, translate = false}).TYPE
    end
  end
  return table.concat(types, ",")
end

local function testGeneralGraphicsAndAudioHoldTheirSettings()
  withDebugRows(false, function()
    withConfigKept({"gameScaleType"}, function()
      config.gameScaleType = "auto"
      withMainMenu(function(stack)
        openRow(stack, "menu_settings")
        local rows = pageRowsOf(stack, "op_general")
        assertEqual(titlesOf(rows), "op_fps,menu_ingame_info,menu_analytics,op_replay_public", "General's rows")
        assertEqual(itemTypesOf(rows), "SwitchMenuItem,SwitchMenuItem,SwitchMenuItem,PopupPickerMenuItem", "General's kinds of rows")
        rows = pageRowsOf(stack, "op_graphics")
        -- LÖVE 11 has only OpenGL, so only LÖVE 12 offers a renderer
        local hasRenderer = love.getVersion() >= 12
        assertEqual(titlesOf(rows), "op_theme,op_scale,op_fullscreen,op_portrait_darkness,op_popfx,op_renderTelegraph," ..
                    "op_renderAttacks,op_shakeIntensity" .. (hasRenderer and ",op_renderer" or ""), "Graphics' rows")
        assertEqual(itemTypesOf(rows), "PopupPickerMenuItem,PopupPickerMenuItem,SwitchMenuItem,SliderMenuItem,SwitchMenuItem," ..
                    "SwitchMenuItem,SwitchMenuItem,SliderMenuItem" .. (hasRenderer and ",PopupPickerMenuItem" or ""),
                    "Graphics' kinds of rows")
        rows = pageRowsOf(stack, "op_audio")
        assertEqual(titlesOf(rows), "op_vol,op_vol_sfx,op_vol_music,op_menu_music,op_use_music_from,op_music_delay,mm_music_test",
                    "Audio's rows")
        assertEqual(rows[6].subtitle, "op_music_delay_sub", "The danger music delay row's subtitle, saying what it does")
        assertEqual(itemTypesOf(rows), "SliderMenuItem,SliderMenuItem,SliderMenuItem,SwitchMenuItem,PopupPickerMenuItem," ..
                    "SwitchMenuItem,open", "Audio's kinds of rows")
      end)
    end)
  end)
  logger.trace("passed test testGeneralGraphicsAndAudioHoldTheirSettings")
end

-- Select on a switch row on the General page turns its setting over
local function testASettingRowChangesTheConfig()
  withDebugRows(false, function()
    withConfigKept({"show_fps"}, function()
      config.show_fps = false
      withMainMenu(function(stack)
        local fps = selectPageRow(stack, "op_general", "op_fps")
        assert(fps.switch.value == false, "the switch shows the config")
        press(stack, UIKeyPress.SELECT)
        assert(config.show_fps == true, "select on the row turned the config on")
      end)
    end)
  end)
  logger.trace("passed test testASettingRowChangesTheConfig")
end

---@param stack NavigationStack
---@param title string
---@return MenuItem # the item of the list's row with the title, in the menu the player is in
local function listItemTitled(stack, title)
  local menuRows = shownMenuRows(stack)
  return menuRows.menu.menuItems[tableUtils.indexOf(menuRows.shownRows, rowTitled(stack, title))]
end

---@param stack NavigationStack
---@return string # the title of each item of the menu the player is in, marked with a * when it has a check
local function itemTitlesOf(stack)
  local titles = {}
  for i, item in ipairs(shownMenuRows(stack).menu.menuItems) do
    local title = item.title.text
    if item.check then
      title = title .. "*"
    end
    titles[i] = title
  end
  return table.concat(titles, ",")
end

-- Language lists each language named in itself on its page, the one in use checked and named in Settings' badge, and picking one
-- writes the menu in it straight away
local function testLanguageIsPickedOnItsPage()
  withDebugRows(false, function()
    withConfigKept({"language_code"}, function()
      local originalCode = Localization:getCurrentLanguageCode()
      local ok, err = pcall(function()
        GAME:setLanguage("EN")
        config.language_code = "EN"
        withMainMenu(function(stack)
          local french = selectPageRow(stack, "op_language", "Français")
          assert(not assert(french.title).translate, "each language is named in itself")
          assertEqual(itemTitlesOf(stack), "English*,Français,Português,日本語,Español,Deutsch,Italiano,ภาษาไทย", "The languages")
          press(stack, UIKeyPress.SELECT)
          assert(config.language_code == "FR" and Localization:getCurrentLanguageCode() == "FR", "select picked French")
          local language = stack:getActiveScene()
          local menu = SceneRecorder.getMenuRows(language).menu
          assertEqual(language:getTitle(), loc("op_language"), "The page after picking a language, still Language")
          assertEqual(menu.menuItems[menu.selectedIndex].title.text, "Français", "The language still selected")
          assertEqual(itemTitlesOf(stack), "English,Français*,Português,日本語,Español,Deutsch,Italiano,ภาษาไทย",
                      "The languages after picking French")
          assertEqual(SceneRecorder.getPage(language).topBar.crumb.text, loc("menu_settings") .. "  ›", "The crumb, in French")
          press(stack, UIKeyPress.BACK)
          assertEqual(listItemTitled(stack, "op_language").badges[1].label.text, "Français", "The language the badge names now")
          assertEqual(shownMenuRows(stack).menu.menuItems[1].title.shownText, "Général", "General's title in French")
        end)
      end)
      GAME:setLanguage(originalCode)
      if not ok then
        error(err, 0)
      end
    end)
  end)
  logger.trace("passed test testLanguageIsPickedOnItsPage")
end

-- Profile shows the player's name, opening the name's scene, then a row for the online ID on each server, opening that server's
local function testProfileEditsTheNameAndEachOnlineId()
  withDebugRows(false, function()
    withConfigKept({"name"}, function()
      config.name = "Rattles"
      withMainMenu(function(stack)
        local name = selectPageRow(stack, "menu_profile", "menu_name")
        local profile = stack:getActiveScene()
        assertEqual(name.badges[1].label.text, "Rattles", "The name the Name row shows")
        assertEqual(assert(name.subtitle).text, "menu_name_sub", "The line under Name")
        press(stack, UIKeyPress.SELECT)
        local nameMenu = stack:getActiveScene()
        assertEqual(nameMenu.name, "SetNameMenuScene", "The scene Name opens")
        assertEqual(SceneRecorder.getPage(nameMenu).topBar.crumb.text, loc("menu_settings") .. "  ›  " .. loc("menu_profile") .. "  ›",
                    "The name screen's crumb, the menus it was opened from")
        SceneRecorder.getPage(nameMenu).topBar.backButton:onClick()
        settle()
        press(stack, UIKeyPress.DOWN)
        local onlineId = SceneRecorder.getMenuRows(profile).menu.menuItems[2]
        assertEqual(onlineId.title.text, "menu_edit_online_id", "The second row of Profile")
        assert(onlineId.subtitle.text == consts.SERVER_LOCATION and not onlineId.subtitle.translate,
               "the first online ID is the main server's, named under the row as is")
        assert(#onlineId.badges == 0, "Edit Online ID has no badge")
        press(stack, UIKeyPress.SELECT)
        local idMenu = stack:getActiveScene()
        assertEqual(idMenu.name, "SetUserIdMenuScene", "The scene Edit Online ID opens")
        assertEqual(SceneRecorder.getMenuRows(idMenu).menu.menuItems[1].title.text, consts.SERVER_LOCATION, "The server whose ID it edits")
        SceneRecorder.getPage(idMenu).topBar.backButton:onClick()
        settle()
        config.name = ""
        local getBadge = assert(rowIn(SceneRecorder.getMenuRows(profile).shownRows, "menu_name").badge)
        assert(getBadge() == nil, "Name has no badge before a name is set")
      end)
    end)
  end)
  logger.trace("passed test testProfileEditsTheNameAndEachOnlineId")
end

-- Coming back to Profile lists the servers the player has an online ID on now, as one first logged into meanwhile
local function testProfileListsTheServersWithAnOnlineIdOnComingBack()
  withDebugRows(false, function()
    local getServers = SetUserIdMenuScene.getServers
    local ok, err = pcall(withMainMenu, function(stack)
      openRow(stack, "menu_settings")
      openRow(stack, "menu_profile")
      local profile = stack:getActiveScene()
      SetUserIdMenuScene.getServers = function()
        return {consts.SERVER_LOCATION, "other.example"}
      end
      stack:push(SystemInfoScene({entries = {}}))
      stack:pop()
      local rows = SceneRecorder.getMenuRows(profile).shownRows
      assertEqual(#rows, 3, "Profile's rows: Name and an online ID for each server")
      assertEqual(rows[3].subtitle, "other.example", "The server the last online ID is on")
    end)
    SetUserIdMenuScene.getServers = getServers
    assert(ok, err)
  end)
  logger.trace("passed test testProfileListsTheServersWithAnOnlineIdOnComingBack")
end

-- Mods opens mod management, under Settings
local function testModsOpensModManagement()
  withDebugRows(false, function()
    withMainMenu(function(stack)
      openRow(stack, "menu_settings")
      openRow(stack, "menu_mods")
      local modManagement = stack:getActiveScene()
      assertEqual(modManagement.name, "ModManagementScene", "The scene Mods opens")
      assertEqual(SceneRecorder.getPage(modManagement).topBar.crumb.text, loc("menu_settings") .. "  ›", "Mod management's crumb")
      assertEqual(SceneRecorder.getPage(modManagement).topBar.heading.text, loc("menu_mods"), "Mod management's heading, Mods")
    end)
  end)
  logger.trace("passed test testModsOpensModManagement")
end

-- Help lists the guides, each opening its webpage, then System info and Report a bug, opening their screens
local function testHelpListsTheGuidesSystemInfoAndReportingABug()
  withDebugRows(false, function()
    local openURL = love.system.openURL
    local opened
    love.system.openURL = function(url)
      opened = url
    end
    local ok, err = pcall(withMainMenu, function(stack)
      openRow(stack, "menu_settings")
      local rows = pageRowsOf(stack, "op_help")
      assertEqual(titlesOf(rows), "menu_guide_themes,mod_manage_characters,mod_manage_stages,menu_guide_panels,menu_guide_puzzles," ..
                  "menu_guide_attack_files,op_about_installing_mods,menu_system_info,op_report_bug", "Help's rows")
      press(stack, UIKeyPress.BACK)
      local characters = selectPageRow(stack, "op_help", "mod_manage_characters")
      local help = stack:getActiveScene()
      assertEqual(assert(characters.subtitle).text, "menu_guide_sub", "The line under a guide")
      press(stack, UIKeyPress.SELECT)
      assertEqual(opened, "https://github.com/panel-attack/panel-game/blob/beta/docs/characters.md", "The guide's webpage")
      assert(stack:getActiveScene() == help, "a guide opens no scene")
      local menu = SceneRecorder.getMenuRows(help).menu
      while menu.selectedIndex < #rows - 1 do
        press(stack, UIKeyPress.DOWN)
      end
      press(stack, UIKeyPress.SELECT)
      local systemInfo = stack:getActiveScene()
      assertEqual(systemInfo.name, "SystemInfoScene", "The scene System info opens")
      assertEqual(SceneRecorder.getPage(systemInfo).topBar.crumb.text, loc("menu_settings") .. "  ›  " .. loc("op_help") .. "  ›",
                  "System info's crumb, the menus it was opened from")
      press(stack, UIKeyPress.BACK)
      press(stack, UIKeyPress.DOWN)
      press(stack, UIKeyPress.SELECT)
      assertEqual(stack:getActiveScene().name, "BugReportScene", "The scene Report a bug opens")
      local collect = BugReport.collect
      local reportedScene
      BugReport.collect = function(_, scene)
        reportedScene = scene
        return {}
      end
      SceneRecorder.openRowTitled(stack, "bug_report_review")
      BugReport.collect = collect
      assert(reportedScene == help, "the report is of the menu it was opened from")
    end)
    love.system.openURL = openURL
    assert(ok, err)
  end)
  logger.trace("passed test testHelpListsTheGuidesSystemInfoAndReportingABug")
end

-- The scale row shows the slider for a fixed scale under it on the Graphics page, where it is
local function testFixedScaleShowsItsSliderOnlyWhenPicked()
  withDebugRows(false, function()
    withConfigKept({"gameScaleType", "gameScaleFixedValue"}, function()
      config.gameScaleType = "auto"
      local applyScaleSettings = GAME.applyScaleSettings
      rawset(GAME, "applyScaleSettings", function() end)
      local ok, err = pcall(withMainMenu, function(stack)
        selectPageRow(stack, "op_graphics", "op_scale")
        press(stack, UIKeyPress.RIGHT)
        press(stack, UIKeyPress.RIGHT)
        assertEqual(config.gameScaleType, "fixed", "The scale after stepping right twice from auto")
        local menuRows = shownMenuRows(stack)
        local fixedValue = menuRows.menu.menuItems[3]
        assert(menuRows.shownRows[3].title == "op_scale_fixed_value" and fixedValue.TYPE == "SliderMenuItem",
               "a fixed scale shows the slider for it under the scale")
        assertEqual(menuRows.menu.selectedIndex, 2, "The row selected, still the scale's")
        press(stack, UIKeyPress.LEFT)
        assert(not string.find(titlesOf(menuRows.shownRows), "op_scale_fixed_value", 1, true), "another scale hides it again")
      end)
      rawset(GAME, "applyScaleSettings", applyScaleSettings)
      assert(ok, err)
    end)
  end)
  logger.trace("passed test testFixedScaleShowsItsSliderOnlyWhenPicked")
end

local function testLeavingGraphicsStopsShowingTheScale()
  withDebugRows(false, function()
    withMainMenu(function(stack)
      openRow(stack, "menu_settings")
      openRow(stack, "op_graphics")
      local originalUntil = GAME.showGameScaleUntil
      GAME.showGameScaleUntil = GAME.timer + 10
      press(stack, UIKeyPress.BACK)
      local shownUntil = GAME.showGameScaleUntil
      GAME.showGameScaleUntil = originalUntil
      assertEqual(shownUntil, GAME.timer, "The time a changed scale is shown until after leaving Graphics")
    end)
  end)
  logger.trace("passed test testLeavingGraphicsStopsShowingTheScale")
end

-- Picking a theme opens Graphics and the menus below it again in it, on the rows that were selected
local function testPickingAThemeOpensTheMenusAgainInIt()
  withDebugRows(false, function()
    local originalThemeId, ids = config.theme, themeIds
    local otherTheme = Theme(GAME.theme.path, "MainMenuTestOtherTheme")
    themes[otherTheme.id] = otherTheme
    themeIds = {originalThemeId, otherTheme.id}

    withMainMenu(function(stack)
      local themeRow = selectPageRow(stack, "op_graphics", "op_theme")
      local oldScenes = shallowcpy(stack.scenes)
      themeRow.picker:pick(2)
      settle()
      stack:getActiveScene():updateAnimations(0)

      assertEqual(config.theme, otherTheme.id, "The theme in use")
      assert(MenuBackground.get().fallbackImage == otherTheme.images.bg_main, "the menus show the new theme's background")
      assertEqual(#stack.scenes, 3, "The menus open, Home, Settings and Graphics")
      for i, scene in ipairs(stack.scenes) do
        assert(scene ~= oldScenes[i], "each open menu is made again")
        local backButton = SceneRecorder.getPage(scene).topBar.backButton
        assert(backButton.imageContainer.image == otherTheme:loadMenuImage("icons/back"), "each open menu has the new back arrow")
      end
      assertEqual(selectedTitle(stack), "op_theme", "The row selected after picking")
      press(stack, UIKeyPress.DOWN)
      assertEqual(selectedTitle(stack), "op_scale", "The row a press moves to after picking")
      press(stack, UIKeyPress.BACK)
      assertEqual(selectedTitle(stack), "op_graphics", "The row selected in Settings after going back")
      press(stack, UIKeyPress.BACK)
      assertEqual(selectedTitle(stack), "menu_settings", "The row selected in Home after going back")
    end)

    GAME:switchTheme(originalThemeId)
    themeIds = ids
    themes[otherTheme.id] = nil
  end)
  logger.trace("passed test testPickingAThemeOpensTheMenusAgainInIt")
end

-- Returns the scene the row of the main menu's menu opens, made as opening it makes it, with the game mode it started a local
-- battle room for and that room's game scene if it started one, each room shut down again
---@param menuTitle string? the Home row whose menu holds the row, Home itself if nil
---@param title string
---@param submenuTitle string? the row of that menu whose own menu holds the row instead
---@return MatchSetupScene|PuzzleMenuScene|Scene? scene
---@return string? gameModeId
---@return string? gameSceneName
local function openRowIn(menuTitle, title, submenuTitle)
  local getPreset = GameModes.getPreset
  local battleRoom = GAME.battleRoom
  local gameModeId
  GameModes.getPreset = function(id)
    gameModeId = id
    return getPreset(id)
  end
  local scene, gameSceneName
  local ok, err = pcall(SceneRecorder.run, function(recording)
    local rows = MainMenuScene().menuRows.shownRows
    if menuTitle then
      rows = menuRowsOf(rows, menuTitle)
    end
    if submenuTitle then
      rows = menuRowsOf(rows, submenuTitle)
    end
    local opens = assert(rowIn(rows, title).opens, title .. " opens a scene")
    scene = opens()
    assertEqual(#recording.pushed, 0, "The scenes opening " .. title .. " pushed besides the one it opens")
  end)
  local openedRoom = GAME.battleRoom
  if openedRoom ~= battleRoom then
    if openedRoom then
      gameSceneName = openedRoom.gameScene.name
      openedRoom:shutdown()
    end
    GAME.battleRoom = battleRoom
  end
  GameModes.getPreset = getPreset
  assert(ok, err)
  return scene, gameModeId, gameSceneName
end

-- Asserts the row opens the scene, setting up a local battle room of the game mode and game scene if they are given
---@param menuTitle string?
---@param title string
---@param sceneName string
---@param gameModeId string?
---@param gameSceneName string?
---@param submenuTitle string?
---@return BattleRoom? # of the scene, if it has one
local function assertRowOpens(menuTitle, title, sceneName, gameModeId, gameSceneName, submenuTitle)
  local scene, openedModeId, openedGameSceneName = openRowIn(menuTitle, title, submenuTitle)
  assertEqual(scene and scene.name, sceneName, "The scene " .. title .. " opened")
  assertEqual(openedModeId, gameModeId, "The game mode " .. title .. " started")
  assertEqual(openedGameSceneName, gameSceneName, "The scene " .. title .. "'s games are played in")
  if gameModeId then
    assert(scene and scene.battleRoom and scene.battleRoom.mode, title .. " hands its menu the battle room")
  end
  return scene and scene.battleRoom
end

local function testEachSinglePlayerRowOpensItsMode()
  withDebugRows(false, function()
    local ids = GameModes.IDs
    assertRowOpens("menu_single_player", "menu_challenge", "ChallengeModeMenuScene")
    assertRowOpens("menu_single_player", "menu_missions", "PuzzleMenuScene", ids.ONE_PLAYER_PUZZLE, "PuzzleGameScene")
    assertRowOpens("menu_single_player", "menu_endless", "MatchSetupScene", ids.ONE_PLAYER_ENDLESS, "EndlessGameScene")
    assertRowOpens("menu_single_player", "menu_time_attack", "MatchSetupScene", ids.ONE_PLAYER_TIME_ATTACK, "TimeAttackGameScene")
    assertRowOpens("menu_single_player", "menu_vs_yourself", "MatchSetupScene", ids.ONE_PLAYER_VS_SELF, "VsSelfGameScene")
    assertRowOpens("menu_single_player", "menu_training", "TrainingMenuScene")
  end)
  logger.trace("passed test testEachSinglePlayerRowOpensItsMode")
end

local function testEachMultiplayerRowOpensCharacterSelectForItsMode()
  local getAssignableDevices = GAME.input.getAssignableDevices
  local devices = {TestInput.device(), TestInput.device(), TestInput.device(), TestInput.device()}
  GAME.input.getAssignableDevices = function() return devices end
  withDebugRows(false, function()
    local ids = GameModes.IDs
    for playerCount, gameModeId in pairs({[2] = ids.TWO_PLAYER_VS, [3] = ids.FREE_FOR_ALL, [4] = ids.FREE_FOR_ALL}) do
      local title = loc("menu_player_count", playerCount)
      local battleRoom = assertRowOpens("menu_multiplayer", title, "MatchSetupScene", gameModeId, "GameBaseScene", "menu_versus")
      assertEqual(battleRoom and #battleRoom.players, playerCount, "The players of " .. title)
    end
    assertRowOpens("menu_multiplayer", "menu_time_attack", "MatchSetupScene", ids.TWO_PLAYER_TIME_ATTACK, "TimeAttackGameScene")
  end)
  GAME.input.getAssignableDevices = getAssignableDevices
  logger.trace("passed test testEachMultiplayerRowOpensCharacterSelectForItsMode")
end

-- Challenge and Training opened from Single Player name it in their crumb
local function testAModeOpenedFromSinglePlayerNamesItInItsCrumb()
  withDebugRows(false, function()
    withMainMenu(function(stack)
      openRow(stack, "menu_single_player")
      openRow(stack, "menu_challenge")
      local challenge = stack:getActiveScene()
      assertEqual(challenge.name, "ChallengeModeMenuScene", "The scene Challenge opens")
      assertEqual(SceneRecorder.getPage(challenge).topBar.crumb.text, loc("menu_single_player") .. "  ›", "Challenge's crumb")
      assertEqual(SceneRecorder.getPage(challenge).topBar.heading.text, loc("menu_challenge"), "Challenge's heading")
      press(stack, UIKeyPress.BACK)
      openRow(stack, "menu_training")
      local training = stack:getActiveScene()
      assertEqual(training.name, "TrainingMenuScene", "The scene Training opens")
      assertEqual(SceneRecorder.getPage(training).topBar.crumb.text, loc("menu_single_player") .. "  ›", "Training's crumb")
      assertEqual(SceneRecorder.getPage(training).topBar.heading.text, loc("menu_training"), "Training's heading")
    end)
  end)
  logger.trace("passed test testAModeOpenedFromSinglePlayerNamesItInItsCrumb")
end

-- Controls opens its screen, and Developer, badged dashed as only for debugging, opens a page of the debug settings, each named
-- in English as the debug menu names it, a switch for one turned on or off and a slider for an amount
local function testControlsOpensItsSceneAndDeveloperShowsTheDebugSettings()
  withDebugRows(false, function()
    assertRowOpens("menu_settings", "menu_controls", "InputConfigMenuScene")
    withMainMenu(function(stack)
      openRow(stack, "menu_settings")
      local developer = listItemTitled(stack, "menu_developer")
      assert(developer.badges[1] and developer.badges[1].isDashed, "Developer has a dashed badge")
      assertEqual(developer.badges[1].label.text, loc("menu_debug_only"), "Developer's badge")
      local rows = pageRowsOf(stack, "menu_developer")
      local labels, kinds = {}, {}
      for i, definition in ipairs(DebugSettings.getDefinitions()) do
        labels[i] = definition.label
        kinds[i] = "SliderMenuItem"
        if definition.type == "boolean" then
          kinds[i] = "SwitchMenuItem"
        end
        assert(rows[i].translate == false, definition.label .. " is named in English")
      end
      assertEqual(titlesOf(rows), table.concat(labels, ","), "Developer's rows")
      assertEqual(itemTypesOf(rows), table.concat(kinds, ","), "Developer's kinds of rows")
    end)
  end)
  logger.trace("passed test testControlsOpensItsSceneAndDeveloperShowsTheDebugSettings")
end

-- A debug setting changed on the Developer page changes Home's rows once the player leaves the page
local function testLeavingDeveloperShowsHomeForTheDebugSettings()
  withDebugRows(false, function()
    withMainMenu(function(stack, mainMenu)
      selectPageRow(stack, "menu_developer", "Show Debug Servers")
      press(stack, UIKeyPress.SELECT)
      assert(DebugSettings.showDebugServers(), "select on the row turned the debug servers on")
      press(stack, UIKeyPress.BACK)
      press(stack, UIKeyPress.BACK)
      assertEqual(titlesOf(mainMenu.menuRows.shownRows),
                  "menu_single_player,menu_multiplayer,menu_online,Beta Server,Localhost Server,menu_replays,menu_settings,mm_quit",
                  "Home's rows after turning the debug servers on")
    end)
  end)
  logger.trace("passed test testLeavingDeveloperShowsHomeForTheDebugSettings")
end

local function testReplaysOpensTheReplayBrowser()
  withDebugRows(false, function()
    assertRowOpens(nil, "menu_replays", "ReplayBrowserScene")
  end)
  logger.trace("passed test testReplaysOpensTheReplayBrowser")
end

-- Runs the test with GAME.netClient standing in for one already connected, so a lobby made in it logs in nowhere
---@param test fun()
local function withConnectedNetClient(test)
  local netClient = GAME.netClient
  local connected = NetClient()
  connected.isConnected = function()
    return true
  end
  rawset(GAME, "netClient", connected)
  local ok, err = pcall(test)
  rawset(GAME, "netClient", netClient)
  assert(ok, err)
end

-- Online connects only once opened, and the server refuses names that break its rules, so it asks for a valid one first
local function testOnlineOpensTheLobbyOrFirstAsksForAValidName()
  withDebugRows(false, function()
    withConfigKept({"name"}, function()
      withConnectedNetClient(function()
        config.name = "Alice"
        assertRowOpens(nil, "menu_online", "LobbyScene")
        config.name = ""
        withMainMenu(function(stack)
          openRow(stack, "menu_online")
          local nameMenu = stack:getActiveScene()
          assertEqual(nameMenu.name, "SetNameMenuScene", "The scene menu_online opened")
          assert(not SceneRecorder.getPage(nameMenu).topBar.crumb.isVisible, "the name screen opened from Home names no menus below it")
          SceneRecorder.getPage(nameMenu).topBar.backButton:onClick()
        end)
      end)
    end)
  end)
  logger.trace("passed test testOnlineOpensTheLobbyOrFirstAsksForAValidName")
end

-- Returns how many validation sounds selecting the row of the menu the player is in played
---@param stack NavigationStack
---@param recording SceneRecording
---@param title string
---@return integer
local function validationSoundsOpening(stack, recording, title)
  local menuRows = shownMenuRows(stack)
  menuRows.menu:setSelectedIndex(tableUtils.indexOf(menuRows.shownRows, rowTitled(stack, title)))
  local soundsBefore = #recording.sounds
  press(stack, UIKeyPress.SELECT)
  local count = 0
  for i = soundsBefore + 1, #recording.sounds do
    if recording.sounds[i] == "validation" then
      count = count + 1
    end
  end
  return count
end

local function testOpeningARowPlaysTheValidationSoundOnce()
  withDebugRows(false, function()
    withMainMenu(function(stack, _, recording)
      assertEqual(validationSoundsOpening(stack, recording, "menu_replays"), 1, "The validation sounds opening Replays played")
      stack:pop()
      openRow(stack, "menu_settings")
      assertEqual(validationSoundsOpening(stack, recording, "menu_controls"), 1, "The validation sounds opening Controls played")
    end)
  end)
  logger.trace("passed test testOpeningARowPlaysTheValidationSoundOnce")
end

-- The update check runs in the game's update whatever is shown, so on Single Player its version line tells of the update found
local function testTheUpdateCheckRunsOnSinglePlayerAndItsVersionLineTellsOfIt()
  withUpdater(fakeUpdater(true), function()
    withMainMenu(function(stack)
      openRow(stack, "menu_single_player")
      local singlePlayer = stack:getActiveScene()
      local lines = assert(versionLabelsOf(singlePlayer)).children
      assert(lines[#lines].text:find("^PA Version: "), "Single Player shows the version")
      GAME:checkForUpdates()
      settle()
      lines = assert(versionLabelsOf(singlePlayer)).children
      assertEqual(lines[#lines].text, "New stable version available! Restart the game to download!", "The version line")
    end)
  end)
  logger.trace("passed test testTheUpdateCheckRunsOnSinglePlayerAndItsVersionLineTellsOfIt")
end

withTheme("client/tests/SceneAnimationTestData/FirstTheme", testHasNoSceneWithoutAMainMenuScene)
withTheme(Theme.defaultThemeDirectoryPath, testDoesNotDrawTheImageUnderTheScene)
withTheme("client/tests/SceneAnimationTestData/FirstTheme", testDrawsTheImageWithoutAScene)
withTheme(Theme.defaultThemeDirectoryPath, testLoadsTheMainMenuScene)
withTheme("client/tests/SceneAnimationTestData/FirstTheme", testShowsTheSceneAfterSwitchingToAThemeWithOne)
withTheme(Theme.defaultThemeDirectoryPath, testDrawsTheNewImageRightAfterSwitchingToAThemeWithoutAScene)
testTheVersionSitsInTheBottomRightCornerRightOfTheHints()
testBackAtHomeSelectsQuitThenQuits()
testHomeHasTheSixTopLevelRows()
testSinglePlayerHoldsTheOnePlayerModes()
testMultiplayerHoldsTheLocalModes()
testSettingsHoldsThePagesAndTheOtherScreens()
testEveryRowShowsItsIconAndItsLine()
testDebugServersFollowOnline()
testHomeFollowsTheDebugSettingsOnComingBack()
testBackingOutSelectsTheOpenedRowAfterHomesRowsChanged()
testRefreshingHomeKeepsTheSelectedRowAfterItsRowsChanged()
testGeneralGraphicsAndAudioHoldTheirSettings()
testASettingRowChangesTheConfig()
testLanguageIsPickedOnItsPage()
testProfileEditsTheNameAndEachOnlineId()
testProfileListsTheServersWithAnOnlineIdOnComingBack()
testModsOpensModManagement()
testHelpListsTheGuidesSystemInfoAndReportingABug()
testFixedScaleShowsItsSliderOnlyWhenPicked()
testLeavingGraphicsStopsShowingTheScale()
testPickingAThemeOpensTheMenusAgainInIt()
testEachSinglePlayerRowOpensItsMode()
testEachMultiplayerRowOpensCharacterSelectForItsMode()
testAModeOpenedFromSinglePlayerNamesItInItsCrumb()
testControlsOpensItsSceneAndDeveloperShowsTheDebugSettings()
testLeavingDeveloperShowsHomeForTheDebugSettings()
testReplaysOpensTheReplayBrowser()
testOnlineOpensTheLobbyOrFirstAsksForAValidName()
testOpeningARowPlaysTheValidationSoundOnce()
testTheUpdateCheckRunsOnSinglePlayerAndItsVersionLineTellsOfIt()
