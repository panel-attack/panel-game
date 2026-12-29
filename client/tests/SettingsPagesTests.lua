local SettingsPages = require("client.src.scenes.SettingsPages")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local Scene = require("client.src.scenes.Scene")
local Theme = require("client.src.mods.Theme")
local RendererSetting = require("client.src.graphics.RendererSetting")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

local IDLE = 0

-- Returns a scene to open Settings' pages from
---@return Scene
local function createOwner()
  return Scene({})
end

-- Returns an updater launched on stable 1.2 that also knows a beta stream, with beta's installed version or none,
-- recording each version it is told to launch next
---@param betaVersion table? the latest beta installed, none if nil
---@return table
local function fakeUpdater(betaVersion)
  local stable = {name = "stable"}
  local beta = {name = "beta"}
  local activeVersion = {version = "1.2", releaseStream = stable}
  return {
    releaseStreams = {stable = stable, beta = beta},
    releaseStreamNames = {"stable", "beta"},
    activeReleaseStream = stable,
    activeVersion = activeVersion,
    version = {major = 2, minor = 0},
    state = IDLE,
    launched = {},
    update = function() end,
    getAvailableVersions = function() end,
    updateAvailable = function()
      return false
    end,
    getLatestInstalledVersion = function(stream)
      return stream == beta and betaVersion or stream == stable and activeVersion or nil
    end,
    writeLaunchConfig = function(self, version)
      self.launched[#self.launched + 1] = version
    end,
  }
end

-- Runs the test with GAME.updater standing in for the game's, the message box recorded instead of shown
---@param updater table?
---@param test fun(messages: string[])
local function withUpdater(updater, test)
  local oldUpdater, oldStates, oldShowMessageBox = GAME.updater, GAME_UPDATER_STATES, love.window.showMessageBox
  local messages = {}
  GAME.updater = updater
  GAME_UPDATER_STATES = {idle = IDLE, checkingForUpdates = 1, downloading = 2}
  love.window.showMessageBox = function(title)
    messages[#messages + 1] = title
  end
  local ok, err = pcall(test, messages)
  GAME.updater, GAME_UPDATER_STATES, love.window.showMessageBox = oldUpdater, oldStates, oldShowMessageBox
  assert(ok, err)
end

---@param scene Scene a scene showing a page
---@param title string
---@return MenuRow? # the page's row with the title, nil if it has none
local function findRow(scene, title)
  for _, row in ipairs(SceneRecorder.getMenuRows(scene).shownRows) do
    if row.title == title then
      return row
    end
  end
end

---@param scene Scene a scene showing a page
---@param title string
---@return MenuRow # the page's row with the title
local function rowTitled(scene, title)
  return assert(findRow(scene, title), "no row titled " .. title)
end

-- Returns the menu item the row makes, as a menu showing the row makes it
---@param row MenuRow
---@return MenuItem
local function createItemOf(row)
  return assert(row.createItem, "the row makes its own item")({title = row.title, translate = false})
end

local function testWithoutAnUpdaterGeneralHasNoReleaseStream()
  withUpdater(nil, function()
    assert(findRow(SettingsPages.createGeneralScene(createOwner(), {}), "Release stream") == nil,
           "General offers no release stream without an updater")
  end)
  logger.trace("passed test testWithoutAnUpdaterGeneralHasNoReleaseStream")
end

-- Opening General the first time launches the running version next, which its release stream row starts on
local function testGeneralOffersTheUpdatersReleaseStreamsOnTheLaunchedOne()
  local updater = fakeUpdater({version = "2.0"})
  withUpdater(updater, function()
    local general = SettingsPages.createGeneralScene(createOwner(), {})
    local row = rowTitled(general, "Release stream")
    assert(row.translate == false, "General has a release stream row, named as is")
    local item = createItemOf(row)
    assertEqual(table.concat(item.buttonGroup.values, ","), "stable,beta", "The streams, in the updater's order")
    assertEqual(item.buttonGroup.value, "stable", "The stream picked, the launched one")
    assert(#updater.launched == 1 and updater.launched[1] == updater.activeVersion, "opening General launches the running version next")
  end)
  logger.trace("passed test testGeneralOffersTheUpdatersReleaseStreamsOnTheLaunchedOne")
end

-- Adds alpha and embedded streams to the updater, in its releaseStreams.json order after stable and beta
---@param updater table
local function addReleaseStreams(updater)
  updater.releaseStreams.alpha = {name = "alpha"}
  updater.releaseStreams.embedded = {name = "embedded"}
  updater.releaseStreamNames = {"stable", "beta", "alpha", "embedded"}
end

local function testGeneralListsTheReleaseStreamsInTheUpdatersOrder()
  local updater = fakeUpdater({version = "2.0"})
  addReleaseStreams(updater)
  withUpdater(updater, function()
    local general = SettingsPages.createGeneralScene(createOwner(), {})
    local item = createItemOf(rowTitled(general, "Release stream"))
    assertEqual(table.concat(item.buttonGroup.values, ","), "stable,beta,alpha,embedded", "The streams, in releaseStreams.json's order")
  end)
  logger.trace("passed test testGeneralListsTheReleaseStreamsInTheUpdatersOrder")
end

-- An updater from before releaseStreamNames keeps no order, so the streams are listed by name
local function testUnderAnUpdaterWithoutAnOrderGeneralListsTheReleaseStreamsByName()
  local updater = fakeUpdater({version = "2.0"})
  addReleaseStreams(updater)
  updater.releaseStreamNames = nil
  withUpdater(updater, function()
    local general = SettingsPages.createGeneralScene(createOwner(), {})
    local item = createItemOf(rowTitled(general, "Release stream"))
    assertEqual(table.concat(item.buttonGroup.values, ","), "alpha,beta,embedded,stable", "The streams, by name")
  end)
  logger.trace("passed test testUnderAnUpdaterWithoutAnOrderGeneralListsTheReleaseStreamsByName")
end

-- A release stream picked in General is launched next after a restart, and survives leaving General and entering it again from
-- the main menu's Settings
local function testAPickedReleaseStreamSurvivesLeavingAndEnteringGeneral()
  local betaVersion = {version = "2.0"}
  local updater = fakeUpdater(betaVersion)
  withUpdater(updater, function(messages)
    SceneRecorder.runOnStack(MainMenuScene(), function(_, stack)
      SceneRecorder.openRowTitled(stack, "menu_settings")
      SceneRecorder.openRowTitled(stack, "op_general")
      local item = createItemOf(rowTitled(stack:getActiveScene(), "Release stream"))
      local group = item.buttonGroup
      group:choose(group.selectedIndex == 1 and 2 or 1)
      assertEqual(group.value, "beta", "The stream picked")
      assert(updater.launched[#updater.launched] == betaVersion, "the next launch is beta's latest version")
      stack:pop()
      assertEqual(messages[1], "Changing Release Stream", "The message leaving General shows")
      SceneRecorder.openRowTitled(stack, "op_general")
      assertEqual(createItemOf(rowTitled(stack:getActiveScene(), "Release stream")).buttonGroup.value, "beta",
                  "The stream General's row shows entered again")
      assert(updater.launched[#updater.launched] == betaVersion, "entering General again keeps beta, which its row shows")
    end)
  end)
  logger.trace("passed test testAPickedReleaseStreamSurvivesLeavingAndEnteringGeneral")
end

-- Selects the row with the title on the page the stack shows and dispatches the presses to it, as a player does
---@param stack NavigationStack
---@param title string
---@param presses UIKeyPress[]
local function pressOnRow(stack, title, presses)
  local menuRows = SceneRecorder.getShownMenuRows(stack)
  for i, row in ipairs(menuRows.shownRows) do
    if row.title == title then
      menuRows.menu:setSelectedIndex(i)
    end
  end
  assertEqual(menuRows.shownRows[menuRows.menu.selectedIndex].title, title, "The row selected")
  for _, press in ipairs(presses) do
    TestInput.dispatchToScene(stack:getActiveScene(), press)
    SceneRecorder.settle()
  end
end

-- Picking a theme makes the menus again, and General still launches the release stream picked before it
local function testAPickedReleaseStreamSurvivesPickingATheme()
  local originalThemeId, ids = config.theme, themeIds
  local otherTheme = Theme(GAME.theme.path, "SettingsPagesTestOtherTheme")
  themes[otherTheme.id] = otherTheme
  themeIds = {originalThemeId, otherTheme.id}
  local betaVersion = {version = "2.0"}
  local updater = fakeUpdater(betaVersion)

  withUpdater(updater, function()
    SceneRecorder.runOnStack(MainMenuScene(), function(_, stack)
      SceneRecorder.openRowTitled(stack, "menu_settings")
      SceneRecorder.openRowTitled(stack, "op_general")
      pressOnRow(stack, "Release stream", {UIKeyPress.RIGHT})
      assert(updater.launched[#updater.launched] == betaVersion, "the next launch is beta's latest version")
      stack:pop()
      SceneRecorder.openRowTitled(stack, "op_graphics")

      pressOnRow(stack, "op_theme", {UIKeyPress.SELECT, UIKeyPress.DOWN, UIKeyPress.SELECT})
      assertEqual(config.theme, otherTheme.id, "The theme in use")
      stack:pop()
      SceneRecorder.openRowTitled(stack, "op_general")

      assert(updater.launched[#updater.launched] == betaVersion, "General opened in the new theme keeps beta")
    end)
  end)

  GAME:switchTheme(originalThemeId)
  themeIds = ids
  themes[otherTheme.id] = nil
  logger.trace("passed test testAPickedReleaseStreamSurvivesPickingATheme")
end

local function testAReleaseStreamWithoutVersionsIsDropped()
  local updater = fakeUpdater(nil)
  withUpdater(updater, function(messages)
    local general = SettingsPages.createGeneralScene(createOwner(), {})
    local item = createItemOf(rowTitled(general, "Release stream"))
    local group = item.buttonGroup
    group:choose(group.selectedIndex == 1 and 2 or 1)
    assertEqual(group.value, "stable", "The stream picked after picking beta, which has no version")
    assertEqual(table.concat(group.values, ","), "stable", "The streams left")
    assertEqual(table.concat(createItemOf(rowTitled(general, "Release stream")).buttonGroup.values, ","), "stable",
                "The streams the row offers when it is made again")
    general:onLeave()
    assertEqual(#messages, 0, "The messages leaving General on the launched stream showed")
  end)
  logger.trace("passed test testAReleaseStreamWithoutVersionsIsDropped")
end

---@param rows MenuRow[]
---@return string[] # the title and step of each slider row
local function sliderStepsOf(rows)
  local steps = {}
  for _, row in ipairs(rows) do
    local item = row.createItem and createItemOf(row)
    if item and item.TYPE == "SliderMenuItem" then
      steps[#steps + 1] = row.title .. "=" .. item.slider.tickAmount
    end
  end
  return steps
end

-- The sliders step as the options' sliders did: volumes and portrait darkness by 1, the fixed scale by 0.01, shake by 5
local function testTheSlidersStepAsTheOptionsDid()
  local steps = sliderStepsOf(SettingsPages.createAudioScene(createOwner()).menuRows.shownRows)
  local scaleType = config.gameScaleType
  config.gameScaleType = "fixed"
  local ok, rows = pcall(function()
    return SettingsPages.createGraphicsScene(createOwner(), function() end).menuRows.shownRows
  end)
  config.gameScaleType = scaleType
  assert(ok, rows)
  for _, step in ipairs(sliderStepsOf(rows)) do
    steps[#steps + 1] = step
  end
  assertEqual(table.concat(steps, ","),
              "op_vol=1,op_vol_sfx=1,op_vol_music=1,op_scale_fixed_value=0.01,op_portrait_darkness=1,op_shakeIntensity=5",
              "Each slider's step")
  logger.trace("passed test testTheSlidersStepAsTheOptionsDid")
end

-- Graphics switches fullscreen, its switch showing whether the window is fullscreen
local function testGraphicsSwitchesFullscreen()
  local toggleFullscreen = GAME.toggleFullscreen
  local getFullscreen = love.window.getFullscreen
  local isFullscreen = false
  local toggles = 0
  rawset(GAME, "toggleFullscreen", function()
    toggles = toggles + 1
    isFullscreen = not isFullscreen
  end)
  love.window.getFullscreen = function()
    return isFullscreen
  end
  local ok, err = pcall(function()
    local row = rowTitled(SettingsPages.createGraphicsScene(createOwner(), function() end), "op_fullscreen")
    assert(row, "Graphics has a Fullscreen row")
    local item = createItemOf(row)
    assertEqual(item.switch.value, false, "The switch of a window that isn't fullscreen")
    item.switch:setValue(true)
    assertEqual(toggles, 1, "The times turning it on switched fullscreen")
    assertEqual(createItemOf(row).switch.value, true, "The switch made again of a fullscreen window")
  end)
  rawset(GAME, "toggleFullscreen", toggleFullscreen)
  love.window.getFullscreen = getFullscreen
  assert(ok, err)
  logger.trace("passed test testGraphicsSwitchesFullscreen")
end

-- Shake is set in percent and kept as a fraction, as the options did
local function testShakeIsSetInPercent()
  local shakeIntensity = config.shakeIntensity
  config.shakeIntensity = 0.5
  local ok, err = pcall(function()
    local item = createItemOf(rowTitled(SettingsPages.createGraphicsScene(createOwner(), function() end), "op_shakeIntensity"))
    assertEqual(item.slider.value, 50, "The shake the slider shows")
    item.slider:setValue(75, true)
    assertEqual(config.shakeIntensity, 0.75, "The shake kept")
  end)
  config.shakeIntensity = shakeIntensity
  assert(ok, err)
  logger.trace("passed test testShakeIsSetInPercent")
end

-- Picking another renderer asks first, over the dimmed Graphics page: Back on the left, selected, and Change Renderer on the
-- right. Back, or a back press, keeps the renderer, and Change Renderer keeps the one picked; either way Graphics shows its rows
-- again.
local function testPickingARendererAsksFirst()
  -- LÖVE 11 has only OpenGL, so Graphics has no renderer row there
  if love.getVersion() < 12 then
    return
  end
  local renderer = config.renderer
  config.renderer = RendererSetting.AUTO
  local ok, err = pcall(function()
    local rowsShown = 0
    local graphics = SettingsPages.createGraphicsScene(createOwner(), function() end)
    local refresh = graphics.menuRows.refresh
    graphics.menuRows.refresh = function(menuRows)
      rowsShown = rowsShown + 1
      refresh(menuRows)
    end
    -- Returns the warning a pick of OpenGL in Graphics' rows as they are shows over the page
    local function pickOpenGL()
      local item = createItemOf(rowTitled(graphics, "op_renderer"))
      item.picker:pick(2)
      local children = graphics.uiRoot.children
      assertEqual(#children, 2, "The page and the warnings over it")
      local warning = children[#children]
      assertEqual(warning.TYPE, "ConfirmOverlay", "What a pick shows over the page")
      return warning
    end

    local warning = pickOpenGL()
    assertEqual(config.renderer, RendererSetting.AUTO, "The renderer while the warning asks")
    assertEqual(warning.answers.selectedButtonIndex, 1, "The answer selected first, Back")
    assertEqual(warning.answers.buttons[2].title.text, "op_renderer_confirm", "The answer on the right")
    warning:handlePress({isPressed = function(_, key)
      return key == UIKeyPress.BACK
    end}, 0)
    assertEqual(config.renderer, RendererSetting.AUTO, "The renderer after a back")
    assert(warning.parent == nil, "a back closes the warning")
    assertEqual(rowsShown, 1, "The times Graphics showed its rows again")

    pickOpenGL():confirm()
    assertEqual(config.renderer, RendererSetting.OPENGL, "The renderer kept after Change Renderer")
    assertEqual(rowsShown, 2, "The times Graphics showed its rows again")
  end)
  config.renderer = renderer
  assert(ok, err)
  logger.trace("passed test testPickingARendererAsksFirst")
end

testWithoutAnUpdaterGeneralHasNoReleaseStream()
testGeneralOffersTheUpdatersReleaseStreamsOnTheLaunchedOne()
testGeneralListsTheReleaseStreamsInTheUpdatersOrder()
testUnderAnUpdaterWithoutAnOrderGeneralListsTheReleaseStreamsByName()
testAPickedReleaseStreamSurvivesLeavingAndEnteringGeneral()
testAPickedReleaseStreamSurvivesPickingATheme()
testAReleaseStreamWithoutVersionsIsDropped()
testTheSlidersStepAsTheOptionsDid()
testShakeIsSetInPercent()
testGraphicsSwitchesFullscreen()
testPickingARendererAsksFirst()
