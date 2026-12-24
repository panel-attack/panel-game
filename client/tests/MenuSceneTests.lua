local inputManager = require("client.src.inputManager")
local touchHandler = require("client.src.ui.touchHandler")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local UIKeyPress = require("client.src.input.UIKeyPress")
local InputSource = require("client.src.input.InputSource")
local Scene = require("client.src.scenes.Scene")
local MenuScene = require("client.src.scenes.MenuScene")
local ModManagementScene = require("client.src.scenes.ModManagementScene")
local InputConfigMenuScene = require("client.src.scenes.InputConfigMenuScene")
local TestInput = require("client.tests.TestInput")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestUtils = require("common.tests.TestUtils")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual
local settle = SceneRecorder.settle

---@class TestHomeOptions : MenuRowsOptions
---@field onBack fun()?

-- A scene showing a menu page of its own, untranslated, as the main menu and the other scenes with menus do: named in the path
-- by the title it is given, and offering back only when asked to
---@class TestHomeScene : Scene
---@field title string?
---@field isOfferingBackToo boolean
---@field page MenuPage
---@field menuRows MenuRows
---@overload fun(options: TestHomeOptions, title: string?, isOfferingBack: boolean?): TestHomeScene
local HomeScene = class(
---@param self TestHomeScene
---@param options TestHomeOptions
---@param title string?
---@param isOfferingBack boolean?
function(self, options, title, isOfferingBack)
  self.title = title
  self.isOfferingBackToo = isOfferingBack == true
  options.translate = false
  self.menuRows = ui.MenuRows(options)
  local page = ui.MenuPage({content = self.menuRows, onBack = options.onBack})
  self:showPage(page)
  self.uiRoot:focusChild(page, InputSource.anyPlayer)
end, Scene)

HomeScene.name = "TestHomeScene"

---@return string?
function HomeScene:getTitle()
  return self.title
end

---@return boolean
function HomeScene:isOfferingBack()
  return self.isOfferingBackToo
end

function HomeScene:refresh()
  self.menuRows:refresh()
end

---@param counts table<string, integer>
---@param name string
---@return fun()
local function counter(counts, name)
  return function()
    counts[name] = (counts[name] or 0) + 1
  end
end

-- Returns what a row opening the menu does: making a menu scene of the options, untranslated, owned by the scene shown
---@param options MenuSceneOptions
---@return fun(): MenuScene
local function opensMenu(options)
  return function()
    options.translate = false
    return MenuScene(GAME.navigationStack:getActiveScene(), options)
  end
end

-- Home, with Settings above it holding rows that open a menu or run an action
---@param counts table<string, integer>
---@return TestHomeOptions
local function createHomeOptions(counts)
  local audio = {title = "Audio", onLeave = counter(counts, "leftAudio"), rows = {
    {icon = "audio", title = "Music volume", open = counter(counts, "music")},
  }}
  local general = {title = "General", rows = {
    {title = "Show FPS", open = counter(counts, "fps")},
    {title = "Analytics", open = counter(counts, "analytics")},
  }}
  local graphics = {title = "Graphics", onLeave = counter(counts, "leftGraphics"), rows = {
    {title = "Pop effects", open = counter(counts, "popfx")},
  }}
  local settings = {title = "Settings", rows = {
    {icon = "settings", title = "General", subtitle = "Show FPS and more", opens = opensMenu(general)},
    {icon = "audio", title = "Audio", opens = opensMenu(audio)},
    {icon = "graphics", title = "Graphics", opens = opensMenu(graphics)},
    {icon = "graphics", title = "Fullscreen", open = counter(counts, "fullscreen")},
  }}
  return {rows = {
    {icon = "singlePlayer", title = "Single Player", subtitle = "Challenge, missions and score modes",
     open = counter(counts, "singlePlayer")},
    {icon = "settings", title = "Settings", opens = opensMenu(settings)},
    {icon = "quit", title = "Quit", open = counter(counts, "quit")},
  }}
end

---@param count integer
---@return MenuRow[] # rows titled Row 1 on, which do nothing
local function plainRows(count)
  local rows = {}
  for i = 1, count do
    rows[i] = {title = "Row " .. i}
  end
  return rows
end

-- Runs the test on a navigation stack of its own on a screen of the size, starting with the home scene
---@param width number
---@param height number
---@param home Scene
---@param test fun(stack: NavigationStack, recording: SceneRecording)
local function withHomeOf(width, height, home, test)
  SceneRecorder.runOnStack(home, function(recording, stack)
    test(stack, recording)
  end, width, height)
end

-- Runs the test on Home on a 1280x720 screen
---@param test fun(stack: NavigationStack, home: TestHomeScene, counts: table<string, integer>, recording: SceneRecording)
local function withHome(test)
  local counts = {}
  local home = HomeScene(createHomeOptions(counts))
  withHomeOf(1280, 720, home, function(stack, recording)
    test(stack, home, counts, recording)
  end)
end

-- Runs the test on Settings, opened from Home
---@param test fun(stack: NavigationStack, settings: Scene, counts: table<string, integer>)
local function withSettings(test)
  withHome(function(stack, home, counts)
    home.menuRows:openRow(home.menuRows.shownRows[2])
    settle()
    test(stack, stack:getActiveScene(), counts)
  end)
end

---@param stack NavigationStack
---@return MenuPage # the page of the scene shown
local function shownPage(stack)
  return SceneRecorder.getPage(stack:getActiveScene())
end

-- Dispatches a frame in which every device makes the press to the scene shown, then settles
---@param stack NavigationStack
---@param press UIKeyPress
local function press(stack, press)
  TestInput.dispatchToScene(stack:getActiveScene(), press)
  settle()
end

---@param element UiElement
local function tapMiddle(element)
  local x, y = element:getScreenPos()
  x, y = x + element.layoutRect.width / 2, y + element.layoutRect.height / 2
  touchHandler:touch(x, y)
  touchHandler:release(x, y)
  settle()
end

---@param recording SceneRecording
---@return integer # the cancel sounds played
local function cancelSounds(recording)
  local cancels = 0
  for _, sound in ipairs(recording.sounds) do
    if sound == "cancel" then
      cancels = cancels + 1
    end
  end
  return cancels
end

---@param stack NavigationStack
---@return string # the actions the stack's hint bar names over the scene shown, left to right
local function hintActions(stack)
  local actions = {}
  for i, hint in ipairs(stack.hintBar.hints) do
    actions[i] = hint.action
  end
  return table.concat(actions, ",")
end

local function testOpenGoesDeeperAndBackReturnsToTheSameRow()
  withHome(function(stack, home)
    home.menuRows.menu:setSelectedIndex(2)
    press(stack, UIKeyPress.SELECT)
    local settings = stack:getActiveScene()
    assertEqual(settings:getTitle(), "Settings", "The menu open goes into")
    assertEqual(SceneRecorder.getMenuRows(settings).menu.selectedIndex, 1, "The selected row of the new menu")
    assertEqual(SceneRecorder.getPage(settings).topBar.heading.text, "Settings", "The heading")
    press(stack, UIKeyPress.BACK)
    assert(stack:getActiveScene() == home, "back returns to Home")
    assertEqual(#stack.scenes, 1, "The scenes on the stack after back, Home alone")
    assertEqual(home.menuRows.menu.selectedIndex, 2, "The selected row back returns to, the one it came from")
  end)
  logger.trace("passed test testOpenGoesDeeperAndBackReturnsToTheSameRow")
end

local function testBackOnHomeStaysOnHome()
  withHome(function(stack, home)
    press(stack, UIKeyPress.BACK)
    assert(stack:getActiveScene() == home, "back on Home stays on Home")
    assertEqual(home.menuRows.menu.selectedIndex, 1, "The selected row after back on Home")
  end)
  logger.trace("passed test testBackOnHomeStaysOnHome")
end

local function testBackOnHomeDoesWhatItsPageWasGivenForIt()
  withHome(function(stack, home)
    local backs = 0
    home.page.onBack = function()
      backs = backs + 1
    end
    press(stack, UIKeyPress.BACK)
    assertEqual(backs, 1, "The times back on Home did what its page was given for it")
    home.menuRows:openRow(home.menuRows.shownRows[2])
    press(stack, UIKeyPress.BACK)
    assertEqual(backs, 1, "The times back above Home did it")
    assert(stack:getActiveScene() == home, "back above Home returns to it")
  end)
  logger.trace("passed test testBackOnHomeDoesWhatItsPageWasGivenForIt")
end

-- Back on Home with nothing to go back to does nothing, so it plays no cancel sound either
local function testBackOnHomeWithNothingGivenForItIsSilent()
  withHome(function(stack, home, _, recording)
    press(stack, UIKeyPress.BACK)
    assertEqual(cancelSounds(recording), 0, "The cancel sounds back on Home played")
    home.menuRows:openRow(home.menuRows.shownRows[2])
    press(stack, UIKeyPress.BACK)
    assertEqual(cancelSounds(recording), 1, "The cancel sounds back above Home played")
  end)
  logger.trace("passed test testBackOnHomeWithNothingGivenForItIsSilent")
end

-- A scene opened over menus, such as the name screen opened from Settings > Profile, names them above its heading, with a back
-- arrow that does what its page was given for back
local function testASceneOpenedOverMenusNamesThemAboveItsHeading()
  withHome(function(stack, home)
    local backs = 0
    home.menuRows:openRow(home.menuRows.shownRows[2])
    stack:push(MenuScene(home, {title = "Profile", translate = false, rows = plainRows(1)}))
    local name = HomeScene({rows = {{title = "Set name", open = function() end}}, onBack = function()
      backs = backs + 1
    end}, "Name", true)
    stack:push(name)
    settle()
    local topBar = name.page.topBar
    assertEqual(topBar.crumb.text, "Settings  ›  Profile  ›", "The crumb")
    assertEqual(topBar.heading.text, "Name", "The heading")
    assert(topBar.backButton.isVisible, "the scene has a back arrow")
    assertEqual(hintActions(stack), "back,open", "The hints over the scene")
    tapMiddle(topBar.backButton)
    assertEqual(backs, 1, "The times the back arrow did what the page was given for back")
  end)
  logger.trace("passed test testASceneOpenedOverMenusNamesThemAboveItsHeading")
end

-- A scene with no way back, as a first-run screen, names itself alone with no back arrow, whatever is below it
local function testASceneWithNoWayBackNamesItselfAlone()
  withSettings(function(stack)
    local language = HomeScene({rows = {{title = "English"}}}, "Select your language", false)
    stack:push(language)
    settle()
    assertEqual(language.page.topBar.heading.text, "Select your language", "The heading")
    assert(not language.page.topBar.backButton.isVisible, "the scene has no back arrow")
    assert(not language.page.topBar.crumb.isVisible, "nothing is named below the scene")
  end)
  logger.trace("passed test testASceneWithNoWayBackNamesItselfAlone")
end

-- A menu whose title names the menu below too, as a day's date names its month, leaves that menu out of the path, and back
-- still returns to it; a link deep into the menus puts them all on at once
local function testAMenuNamingTheMenuBelowLeavesItOutOfThePath()
  local replays = HomeScene({rows = {{title = "December 2026"}}}, "Replays", true)
  withHomeOf(1280, 720, replays, function(stack)
    local month = MenuScene(replays, {title = "December 2026", translate = false, rows = {{title = "Sat Dec 5"}}})
    local day = MenuScene(replays, {title = "Dec 5th 2026", translate = false, namesSceneBelow = true, rows = {{title = "Replay"}}})
    stack:pushAll({month, day})
    settle()
    assertEqual(day.page.topBar.crumb.text, "Replays  ›", "The crumb over the day")
    assertEqual(day.page.topBar.heading.text, "Dec 5th 2026", "The heading on the day")
    press(stack, UIKeyPress.BACK)
    assert(stack:getActiveScene() == month, "back from the day returns to the month")
    assertEqual(month.page.topBar.crumb.text, "Replays  ›", "The crumb over the month")
    assertEqual(month.page.topBar.heading.text, "December 2026", "The heading back on the month")
  end)
  logger.trace("passed test testAMenuNamingTheMenuBelowLeavesItOutOfThePath")
end

-- A menu its card or rows name, as a day's replays of one mode, is headed by the menu below it, named in the crumb no more
local function testAMenuNamedBelowTheTopBarIsHeadedByTheMenuBelow()
  local replays = HomeScene({rows = {{title = "Dec 5th 2026"}}}, "Replays", true)
  withHomeOf(1280, 720, replays, function(stack)
    local day = MenuScene(replays, {title = "Dec 5th 2026", translate = false, rows = {{title = "Endless"}}})
    local endless = MenuScene(replays, {title = "Endless", translate = false, isNamedBelowTheTopBar = true, rows = plainRows(1)})
    stack:pushAll({day, endless})
    settle()
    assertEqual(endless.page.topBar.heading.text, "Dec 5th 2026", "The heading, the day's")
    assertEqual(endless.page.topBar.crumb.text, "Replays  ›", "The crumb")
  end)
  logger.trace("passed test testAMenuNamedBelowTheTopBarIsHeadedByTheMenuBelow")
end

-- A menu can name what its crumb shows in place of the menus below it, as a folder browsed on disk names its date
local function testAMenuCanChooseItsCrumb()
  withSettings(function(stack, settings)
    local folder = MenuScene(settings, {title = "Challenge Mode", translate = false, crumb = {"Replays", "Browse by Folder"},
                                        rows = plainRows(1)})
    stack:push(folder)
    settle()
    assertEqual(folder.page.topBar.crumb.text, "Replays  ›  Browse by Folder  ›", "The chosen crumb")
  end)
  logger.trace("passed test testAMenuCanChooseItsCrumb")
end

local function testOpenRunsARowsAction()
  withHome(function(stack, home, counts)
    home.menuRows.menu:setSelectedIndex(3)
    press(stack, UIKeyPress.SELECT)
    assertEqual(counts.quit, 1, "The times the row's action ran")
  end)
  logger.trace("passed test testOpenRunsARowsAction")
end

local function testHintsOfferBackOnlyAboveHome()
  withHome(function(stack, home)
    assertEqual(hintActions(stack), "open", "The hints on Home")
    home.menuRows:openRow(home.menuRows.shownRows[2])
    settle()
    assertEqual(hintActions(stack), "back,open", "The hints on a menu above Home")
    press(stack, UIKeyPress.BACK)
    assertEqual(hintActions(stack), "open", "The hints back on Home")
  end)
  logger.trace("passed test testHintsOfferBackOnlyAboveHome")
end

-- A row's badge, its caption and check are worked out each time the row is shown, and only a row with them has them
local function testRowsShowTheirBadgeAndCheckAsTheyAreWhenShown()
  local language = "English"
  local home = HomeScene({rows = {
    {title = "Language", badge = function()
      return language
    end},
    {title = "English", isChecked = function()
      return language == "English"
    end},
    {title = "Developer", badge = "Debug only", isBadgeDashed = true},
    {title = "Endless", badge = function()
      return "24,310"
    end, badgeCaption = function()
      return "Best"
    end},
  }})
  withHomeOf(1280, 720, home, function()
    local rows = home.menuRows.menu.menuItems
    assertEqual(rows[1].badges[1].label.text, "English", "The badge's text")
    assert(rows[2].check and not rows[1].check and #rows[2].badges == 0, "only the checked row has a check")
    assert(rows[3].badges[1].isDashed and not rows[1].badges[1].isDashed, "only the row asking for it has a dashed badge")
    assertEqual(rows[4].badges[1].captionLabel.text, "Best", "The caption over the badge's value")
    assert(rows[1].badges[1].captionLabel == nil, "only the row with a caption has one")
    language = "Français"
    home.menuRows:refresh()
    rows = home.menuRows.menu.menuItems
    assertEqual(rows[1].badges[1].label.text, "Français", "The badge's text once shown again")
    assert(not rows[2].check, "a row no longer picked loses its check once shown again")
  end)
  logger.trace("passed test testRowsShowTheirBadgeAndCheckAsTheyAreWhenShown")
end

local function testAListOfMoreRowsThanFitScrollsThem()
  local home = HomeScene({rows = plainRows(12)})
  withHomeOf(1280, 720, home, function()
    local menu = home.menuRows.menu
    assert(menu:hasContentPast("bottom") and not menu:hasContentPast("top"), "the list shows a cue below its rows only")
    menu:setSelectedIndex(12)
    settle()
    assert(menu:hasContentPast("top") and not menu:hasContentPast("bottom"), "the list scrolled to its last row shows a cue above")
  end)
  logger.trace("passed test testAListOfMoreRowsThanFitScrollsThem")
end

-- Down from the last row the list shows whole selects the next one and scrolls it wholly into view
local function testDownFromTheLastWholeRowShowsTheNextOneWhole()
  local home = HomeScene({rows = plainRows(12)})
  withHomeOf(1280, 720, home, function(stack)
    local menu = home.menuRows.menu
    local _, listTop = menu:getScreenPos()
    local listBottom = listTop + menu.layoutRect.height
    local function isWhole(index)
      local item = menu.menuItems[index]
      local _, y = item:getScreenPos()
      return y >= listTop and y + item.layoutRect.height <= listBottom
    end
    local lastWhole = 1
    while isWhole(lastWhole + 1) do
      lastWhole = lastWhole + 1
    end
    assert(lastWhole < 12, "the list cuts off a row")
    menu:setSelectedIndex(lastWhole)
    settle()
    press(stack, UIKeyPress.DOWN)
    assertEqual(menu.selectedIndex, lastWhole + 1, "The row down selects")
    assert(isWhole(lastWhole + 1), "the row down selects is shown whole")
  end)
  logger.trace("passed test testDownFromTheLastWholeRowShowsTheNextOneWhole")
end

local function testRefreshKeepsTheMenuAndRow()
  withHome(function(stack, home)
    local rows = plainRows(4)
    local menu = MenuScene(home, {title = "Settings", translate = false, rows = rows})
    stack:push(menu)
    settle()
    menu.menuRows.menu:setSelectedIndex(2)
    rows[#rows + 1] = {icon = "about", title = "About"}
    menu.menuRows:refresh()
    assert(stack:getActiveScene() == menu, "refreshing stays in the open menu")
    assertEqual(menu.menuRows.menu.selectedIndex, 2, "The selected row after refreshing")
    assertEqual(#menu.menuRows.menu.menuItems, 5, "The rows after refreshing")
  end)
  logger.trace("passed test testRefreshKeepsTheMenuAndRow")
end

local function testRefreshKeepsTheSelectionInsideFewerRows()
  withHome(function(_, home)
    home.menuRows.menu:setSelectedIndex(3)
    assert(home.menuRows.shown.rows)[3] = nil
    home.menuRows:refresh()
    assertEqual(home.menuRows.menu.selectedIndex, 2, "The selected row once the selected one is gone, the last")
  end)
  logger.trace("passed test testRefreshKeepsTheSelectionInsideFewerRows")
end

local function testRowsCanOptOutOfTranslation()
  local menuRows = ui.MenuRows({rows = {{icon = "online", title = "Beta Server", translate = false}}})
  local title = menuRows.menu.menuItems[1].title
  assert(title.text == "Beta Server" and not title.translate, "a row that opts out keeps its text")
  logger.trace("passed test testRowsCanOptOutOfTranslation")
end

local function testARowThatMakesItsItemShowsItAsTheOtherRows()
  local switch
  local row = {title = "Show FPS", createItem = function(options)
    switch = ui.MenuSwitch({startValue = false})
    return ui.SwitchMenuItem(options, switch)
  end}
  local home = HomeScene({rows = {row, {title = "Other"}}})
  withHomeOf(1280, 720, home, function()
    local item = home.menuRows.menu.menuItems[1]
    assert(item.TYPE == "SwitchMenuItem" and item.switch == switch, "the row shows the item it made")
    assert(item.layoutRect.width == 436 and item.layoutRect.height == 56, "the item is sized as the other rows")
    assertEqual(item.title.fontSize, ui.MenuItem.MAIN_MENU_TEXT_SIZES.title, "The item's title size, the list's")
  end)
  logger.trace("passed test testARowThatMakesItsItemShowsItAsTheOtherRows")
end

local function testLeavingAMenuTellsIt()
  withSettings(function(stack, settings, counts)
    SceneRecorder.getMenuRows(settings).menu:setSelectedIndex(2)
    press(stack, UIKeyPress.SELECT)
    press(stack, UIKeyPress.BACK)
    assertEqual(counts.leftAudio, 1, "The times the menu was told it was left")
    assert(stack:getActiveScene() == settings, "back from Audio returns to Settings")
  end)
  logger.trace("passed test testLeavingAMenuTellsIt")
end

local function testAMenuOpensScrolledToItsTop()
  local home = HomeScene({rows = {{title = "Long", opens = opensMenu({title = "Long", rows = plainRows(12)})}}})
  withHomeOf(1280, 720, home, function(stack)
    press(stack, UIKeyPress.SELECT)
    SceneRecorder.getShownMenuRows(stack).menu:setSelectedIndex(12)
    settle()
    press(stack, UIKeyPress.BACK)
    press(stack, UIKeyPress.SELECT)
    assertEqual(SceneRecorder.getShownMenuRows(stack).menu.scrollY, 0, "The scroll of the menu opened again")
  end)
  logger.trace("passed test testAMenuOpensScrolledToItsTop")
end

-- The page is one column at most 436 wide in the middle, 12 from the edges of a narrower screen: the top bar, then the rows
-- down to the hint bar, which runs the screen's whole width along its bottom
local function testThePageIsOneColumnBetweenTheTopBarAndTheHintBar()
  withHome(function(stack, home)
    local page = home.page
    local topBar, menu, hints = page.topBar.layoutRect, home.menuRows.menu.layoutRect, stack.hintBar.layoutRect
    local topBarX, topBarY = page.topBar:getScreenPos()
    local menuX, menuY = home.menuRows.menu:getScreenPos()
    assert(topBarX == 422 and topBarY == 14, "the top bar is 14 down in the middle, at " .. topBarX .. ", " .. topBarY)
    assert(topBar.width == 436 and topBar.height == 46, "the top bar is 436x46, got " .. topBar.width .. "x" .. topBar.height)
    assert(menuX == 422 and menuY == 72, "the rows start 12 under the top bar, at " .. menuX .. ", " .. menuY)
    assert(menu.width == 436 and menu.height == 584, "the rows run down to 16 above the hint bar, got " .. menu.width .. "x"
           .. menu.height)
    assert(hints.y == 672 and hints.width == 1280 and hints.height == 48, "the hint bar runs along the bottom edge")
  end)
  local narrowHome = HomeScene(createHomeOptions({}))
  withHomeOf(360, 780, narrowHome, function()
    local x = narrowHome.menuRows.menu:getScreenPos()
    assert(x == 12 and narrowHome.menuRows.menu.layoutRect.width == 336, "a narrow screen's column is 12 from its edges, at " .. x)
  end)
  logger.trace("passed test testThePageIsOneColumnBetweenTheTopBarAndTheHintBar")
end

-- Rows fill the column 8 apart from its top, 72 high with a subtitle and at least 56 without
local function testRowsFillTheColumn8Apart()
  withHome(function(_, home)
    local rows = home.menuRows.menu.menuItems
    local _, menuY = home.menuRows.menu:getScreenPos()
    local _, firstY = rows[1]:getScreenPos()
    local _, secondY = rows[2]:getScreenPos()
    assertEqual(firstY, menuY, "The first row's top, the column's")
    assert(rows[1].layoutRect.width == 436 and rows[1].layoutRect.height == 72, "a row with a subtitle is 436x72, got "
           .. rows[1].layoutRect.width .. "x" .. rows[1].layoutRect.height)
    assertEqual(rows[2].layoutRect.height, 56, "The height of a row without a subtitle")
    assertEqual(secondY, firstY + 72 + 8, "The second row's top, 8 under the first")
  end)
  logger.trace("passed test testRowsFillTheColumn8Apart")
end

-- A menu of one-line rows, such as a long list of players, lays its rows out a touch target high and 4 apart
local function testAOneLineMenusRowsAre44High4Apart()
  local home = HomeScene({hasOneLineRows = true, textSizes = ui.MenuItem.TEXT_SIZES,
                          rows = {{title = "Rattles (1612)"}, {title = "Esme", badge = "8–4"}}})
  withHomeOf(1280, 720, home, function()
    local rows = home.menuRows.menu.menuItems
    local _, firstY = rows[1]:getScreenPos()
    local _, secondY = rows[2]:getScreenPos()
    assertEqual(rows[1].layoutRect.height, Layout.TOUCH_TARGET_SIZE, "The height of a one-line row")
    assertEqual(rows[2].layoutRect.height, Layout.TOUCH_TARGET_SIZE, "The height of a one-line row with a badge")
    assertEqual(secondY, firstY + Layout.TOUCH_TARGET_SIZE + 4, "The second row's top, 4 under the first")
  end)
  logger.trace("passed test testAOneLineMenusRowsAre44High4Apart")
end

-- A menu may write its rows' texts smaller, such as a page of settings
local function testAMenuSetsItsRowsTextSizes()
  local home = HomeScene({textSizes = ui.MenuItem.TEXT_SIZES, rows = {{icon = "language", title = "Language"}}})
  withHomeOf(1280, 720, home, function()
    assertEqual(home.menuRows.menu.menuItems[1].title.fontSize, ui.MenuItem.TEXT_SIZES.title, "The title size of a row of the menu")
  end)
  logger.trace("passed test testAMenuSetsItsRowsTextSizes")
end

local function testTappingARowOpensIt()
  withHome(function(stack, home)
    tapMiddle(home.menuRows.menu.menuItems[2])
    assertEqual(stack:getActiveScene():getTitle(), "Settings", "The menu tapping a row goes into")
    assertEqual(shownPage(stack).topBar.heading.text, "Settings", "The heading")
    assertEqual(home.menuRows.menu.selectedIndex, 2, "The selected row on Home, the one tapped, which back returns to")
  end)
  logger.trace("passed test testTappingARowOpensIt")
end

local function testEnteringAMenuTellsIt()
  local counts = {}
  local settings = {title = "Settings", rows = plainRows(1), onEnter = counter(counts, "enteredSettings")}
  local home = HomeScene({rows = {{title = "Settings", opens = opensMenu(settings)}}})
  withHomeOf(1280, 720, home, function(stack)
    press(stack, UIKeyPress.SELECT)
    assertEqual(counts.enteredSettings, 1, "The times the menu was told it was entered")
  end)
  logger.trace("passed test testEnteringAMenuTellsIt")
end

local function testTheWheelMovesTheSelection()
  withSettings(function(_, settings)
    SceneRecorder.getMenuRows(settings).menu:onScroll(0, -1)
    assertEqual(SceneRecorder.getMenuRows(settings).menu.selectedIndex, 2, "The selected row after the wheel")
  end)
  logger.trace("passed test testTheWheelMovesTheSelection")
end

-- A menu's card sits between the top bar and the rows, as wide as the column, 12 under the top bar with the rows 24 under it;
-- a menu without one shows none, and back shows the card again
local function testAMenusCardIsPinnedAboveItsRows()
  local card = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(96)}}})
  local plain = {title = "Plain", rows = plainRows(2)}
  local home = HomeScene({card = card, rows = {{title = "Plain", opens = opensMenu(plain)}, {title = "Other"}}})
  withHomeOf(1280, 720, home, function(stack)
    local cardX, cardY = card:getScreenPos()
    local _, firstRowY = home.menuRows.menu.menuItems[1]:getScreenPos()
    assertEqual(cardX, 422, "The card's left, the column's")
    assertEqual(cardY, 72, "The card's top, 12 under the top bar")
    assertEqual(card.layoutRect.width, 436, "The card's width, the column's")
    assertEqual(card.layoutRect.height, 96, "The card's height")
    assertEqual(firstRowY, cardY + card.layoutRect.height + 24, "The first row's top, 24 under the card")

    press(stack, UIKeyPress.SELECT)
    _, firstRowY = SceneRecorder.getShownMenuRows(stack).menu.menuItems[1]:getScreenPos()
    assert(SceneRecorder.getShownMenuRows(stack).card == nil and not card:isOnScreen(), "a menu without a card shows none")
    assertEqual(firstRowY, 72, "The first row's top without a card, 12 under the top bar")

    press(stack, UIKeyPress.BACK)
    _, cardY = card:getScreenPos()
    _, firstRowY = home.menuRows.menu.menuItems[1]:getScreenPos()
    assert(card:isOnScreen(), "back shows the card again")
    assertEqual(firstRowY, cardY + card.layoutRect.height + 24, "The first row's top back under the card")
  end)
  logger.trace("passed test testAMenusCardIsPinnedAboveItsRows")
end

-- A menu can sit its rows at the bottom of the column, its card staying under the top bar
local function testAMenuCanSitItsRowsAtTheBottom()
  local card = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(96)}}})
  local home = HomeScene({card = card, rowsAlignment = "bottom", rows = plainRows(2)})
  withHomeOf(1280, 720, home, function(stack)
    local _, cardY = card:getScreenPos()
    local lastRow = home.menuRows.menu.menuItems[2]
    local _, lastRowY = lastRow:getScreenPos()
    local _, hintBarY = stack.hintBar:getScreenPos()
    assertEqual(cardY, 72, "The card's top, 12 under the top bar")
    assertEqual(lastRowY + lastRow.layoutRect.height, hintBarY - 16, "The last row's bottom, 16 above the hint bar")
  end)
  logger.trace("passed test testAMenuCanSitItsRowsAtTheBottom")
end

-- A question's card and its answers are centered together under the top bar, 32 apart
local function testAQuestionCentersItsCardAndRowsTogether()
  local card = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(96)}}})
  local home = HomeScene({card = card, rowsAlignment = "center", rows = plainRows(1)})
  withHomeOf(1280, 720, home, function(stack)
    local _, cardY = card:getScreenPos()
    local row = home.menuRows.menu.menuItems[1]
    local _, rowY = row:getScreenPos()
    local _, hintBarY = stack.hintBar:getScreenPos()
    assertEqual(rowY, cardY + card.layoutRect.height + 32, "The row's top, 32 under the card")
    local roomAbove = cardY - (14 + 46 + 12)
    local roomBelow = hintBarY - 16 - (rowY + row.layoutRect.height)
    assert(math.abs(roomAbove - roomBelow) <= 1, "the card and row are centered, " .. roomAbove .. " above and " .. roomBelow
           .. " below")
  end)
  logger.trace("passed test testAQuestionCentersItsCardAndRowsTogether")
end

-- A first menu opened from another scene names itself with the back arrow and back hint, and the menus above it name it in
-- their crumb
local function testAFirstMenuOfferingBackIsNamedInThePathAboveIt()
  local backs = 0
  local options = createHomeOptions({})
  options.onBack = function()
    backs = backs + 1
  end
  local home = HomeScene(options, "Panel Attack", true)
  withHomeOf(1280, 720, home, function(stack)
    assertEqual(home.page.topBar.heading.text, "Panel Attack", "The heading on the first menu")
    assert(home.page.topBar.backButton.isVisible, "the first menu has the back arrow")
    assertEqual(hintActions(stack), "back,open", "The hints on the first menu")
    home.menuRows:openRow(home.menuRows.shownRows[2])
    settle()
    assertEqual(shownPage(stack).topBar.crumb.text, "Panel Attack  ›", "The crumb above the first menu, which names it")
    assertEqual(shownPage(stack).topBar.heading.text, "Settings", "The heading above the first menu")
    press(stack, UIKeyPress.BACK)
    press(stack, UIKeyPress.BACK)
    assertEqual(backs, 1, "The times back on the first menu did what its page was given for it")
  end)
  logger.trace("passed test testAFirstMenuOfferingBackIsNamedInThePathAboveIt")
end

-- Updating a row shows its changed title and whether it is set back on the item it has, and leaves another menu alone
local function testUpdatingARowShowsItsChangesOnItsItem()
  withHome(function(stack, home)
    local rows = home.menuRows.shownRows
    local item = home.menuRows.menu.menuItems[2]
    rows[2].title = "Renamed"
    rows[2].isSetBack = true
    home.menuRows:updateRow(rows[2])
    assert(home.menuRows.menu.menuItems[2] == item, "the row keeps its item")
    assertEqual(assert(item.title).text, "Renamed", "The title of the updated row")
    assert(item.isSetBack, "the updated row is set back")

    rows[2].isSetBack = nil
    home.menuRows:updateRow(rows[2])
    assert(not item.isSetBack, "the row updated again is no longer set back")
    home.menuRows:openRow(rows[2])
    local otherMenuRows = SceneRecorder.getShownMenuRows(stack)
    local otherTitle = assert(otherMenuRows.menu.menuItems[1].title).text
    otherMenuRows:updateRow(rows[2])
    assertEqual(assert(otherMenuRows.menu.menuItems[1].title).text, otherTitle, "The first title of a menu not showing the row")
  end)
  logger.trace("passed test testUpdatingARowShowsItsChangesOnItsItem")
end

-- A row's marks sit at its right after its title, 18 apart, the last 20 from the row's right, drawn in their own colors
local function testARowsMarksShowAtItsRightInTheirOwnColors()
  local solved, hint = GAME.theme.images.complete, GAME.theme.images.hint
  local home = HomeScene({rows = {{title = "Puzzle 1", marks = {solved, hint}}, {title = "Puzzle 2", marks = function()
    return {}
  end}}})
  withHomeOf(1280, 720, home, function()
    local marked, unmarked = home.menuRows.menu.menuItems[1], home.menuRows.menu.menuItems[2]
    assertEqual(#marked.marks, 2, "The marks of the marked row")
    assertEqual(#unmarked.marks, 0, "The marks of a row whose marks work out to none")
    assert(marked.marks[1].image == solved and marked.marks[2].image == hint, "the marks are in the row's order")
    local rowX, rowWidth = marked:getScreenPos(), marked.layoutRect.width
    local firstX = marked.marks[1]:getScreenPos()
    local secondX = marked.marks[2]:getScreenPos()
    assertEqual(marked.marks[1].layoutRect.width, 16, "A mark's width")
    assertEqual(secondX, firstX + 16 + 18, "The second mark's left, 18 after the first")
    assertEqual(secondX + 16, rowX + rowWidth - 20, "The last mark's right, 20 inside the row's right")
    assert(marked.marks[1].color == nil, "a mark is drawn in its own colors")
  end)
  logger.trace("passed test testARowsMarksShowAtItsRightInTheirOwnColors")
end

-- A row is told when the selection moves onto it, the first row when its menu is shown
local function testARowIsToldWhenItIsSelected()
  local selected = {}
  local rows = {}
  for i = 1, 3 do
    rows[i] = {title = "Row " .. i, onSelect = function()
      selected[#selected + 1] = i
    end}
  end
  local home = HomeScene({rows = rows})
  withHomeOf(1280, 720, home, function(stack)
    assertEqual(selected[#selected], 1, "The row told last once the menu is shown")
    selected = {}
    press(stack, UIKeyPress.DOWN)
    assertEqual(table.concat(selected, ","), "2", "The rows told when the selection moves down one")
  end)
  logger.trace("passed test testARowIsToldWhenItIsSelected")
end

-- Back onto a menu tells only the row it returns to, not the first row before it
local function testBackTellsOnlyTheRowItReturnsTo()
  local selected = {}
  local rows = {}
  for i = 1, 3 do
    rows[i] = {title = "Row " .. i, opens = opensMenu({title = "Above " .. i, rows = plainRows(1)}), onSelect = function()
      selected[#selected + 1] = i
    end}
  end
  local home = HomeScene({rows = rows})
  withHomeOf(1280, 720, home, function(stack)
    press(stack, UIKeyPress.DOWN)
    press(stack, UIKeyPress.DOWN)
    home.menuRows:openRow(home.menuRows.shownRows[3])
    selected = {}
    press(stack, UIKeyPress.BACK)
    assertEqual(table.concat(selected, ","), "3", "The rows told when back returns to the third")
  end)
  logger.trace("passed test testBackTellsOnlyTheRowItReturnsTo")
end

-- A menu scene takes presses and touches only while its owner does, as nothing presses a lobby's menu while it logs in
local function testAMenuTakesPressesOnlyWhileItsOwnerDoes()
  withSettings(function(stack, settings)
    local home = stack.scenes[1]
    local ownersSources = {}
    home.getInputSources = function()
      return ownersSources
    end
    settle()
    assertEqual(#settings:getInputSources(), 0, "The input sources of the menu while its owner has none")
    assert(not SceneRecorder.getPage(settings).isEnabled, "the menu takes no touches while its owner takes no presses")
    ownersSources[1] = InputSource.anyPlayer
    settle()
    assert(SceneRecorder.getPage(settings).isEnabled, "the menu takes touches again once its owner takes presses")
  end)
  logger.trace("passed test testAMenuTakesPressesOnlyWhileItsOwnerDoes")
end

-- Online, a menu of three tabs: Players of three rows, Single Player of two, and Leaderboard of two that open nothing
---@param counts table<string, integer>
---@return TestHomeOptions
local function createTabbedOptions(counts)
  return {onBack = function() end, tabs = {
    {title = "Players", icon = "multiplayer", rows = {
      {title = "Esme", opens = opensMenu({title = "Esme", rows = plainRows(2)})},
      {title = "Bones", open = counter(counts, "bones")},
      {title = "Rattles", open = counter(counts, "rattles")},
    }},
    {title = "Single Player", icon = "singlePlayer", onEnter = counter(counts, "enteredSinglePlayer"), rows = {
      {title = "Endless", open = counter(counts, "endless")},
      {title = "Time Attack", open = counter(counts, "timeAttack")},
    }},
    {title = "Leaderboard", icon = "online", rows = plainRows(2)},
  }}
end

-- Runs the test on Online, a menu of tabs offering back
---@param options TestHomeOptions
---@param test fun(stack: NavigationStack, online: TestHomeScene)
local function withTabs(options, test)
  local online = HomeScene(options, "Online", true)
  withHomeOf(1280, 720, online, function(stack)
    test(stack, online)
  end)
end

-- Moves the presses from the tabs, which a menu of tabs opens on, to its rows, as a down on the tabs does
---@param stack NavigationStack
local function goToRows(stack)
  press(stack, UIKeyPress.DOWN)
end

---@param menuRows MenuRows
---@return string # the titles of the rows shown, in their order
local function rowTitles(menuRows)
  local titles = {}
  for i, item in ipairs(menuRows.menu.menuItems) do
    titles[i] = item.title.text
  end
  return table.concat(titles, ",")
end


-- A menu of tabs shows them 12 under the top bar, as wide as the column, with the picked tab's rows 12 under them
local function testAMenuOfTabsShowsThemUnderTheTopBarOverThePickedTabsRows()
  withTabs(createTabbedOptions({}), function(_, online)
    local tabs = assert(online.menuRows.tabs).row
    local tabsX, tabsY = tabs:getScreenPos()
    local _, firstRowY = online.menuRows.menu.menuItems[1]:getScreenPos()
    assertEqual(tabsX, 422, "The tabs' left, the column's")
    assertEqual(tabsY, 72, "The tabs' top, 12 under the top bar")
    assertEqual(tabs.layoutRect.width, 436, "The tabs' width, the column's")
    assertEqual(firstRowY, tabsY + tabs.layoutRect.height + 12, "The first row's top, 12 under the tabs")
    assertEqual(#tabs.buttonGroup.buttons, 3, "The tabs, one per tab")
    assertEqual(assert(tabs.buttonGroup.buttons[2].label).text, "Single Player", "The second tab's name")
    assert(tabs.buttonGroup.buttons[1].icon ~= nil, "a tab has its icon over its name")
    assertEqual(tabs.buttonGroup.selectedIndex, 1, "The picked tab")
    assertEqual(rowTitles(online.menuRows), "Esme,Bones,Rattles", "The rows, the first tab's")
    assertEqual(online.page.topBar.heading.text, "Online", "The heading, the menu's")
  end)
  logger.trace("passed test testAMenuOfTabsShowsThemUnderTheTopBarOverThePickedTabsRows")
end

-- The page presses pick the next and the previous tab, from the last to the first and back, and a tab is told when it is picked
local function testThePagePressesPickTheTabsAroundThePickedOne()
  local counts = {}
  withTabs(createTabbedOptions(counts), function(stack, online)
    press(stack, UIKeyPress.NEXT_PAGE)
    assertEqual(rowTitles(online.menuRows), "Endless,Time Attack", "The rows after a next page, the second tab's")
    assertEqual(assert(online.menuRows.tabs).buttonGroup.selectedIndex, 2, "The picked tab after a next page")
    assertEqual(counts.enteredSinglePlayer, 1, "The times the second tab was told it was picked")
    press(stack, UIKeyPress.NEXT_PAGE)
    press(stack, UIKeyPress.NEXT_PAGE)
    assertEqual(rowTitles(online.menuRows), "Esme,Bones,Rattles", "The rows after a next page on the last tab, the first tab's")
    press(stack, UIKeyPress.PREVIOUS_PAGE)
    assertEqual(assert(online.menuRows.tabs).buttonGroup.selectedIndex, 3, "The picked tab after a previous page on the first, the last")
    assertEqual(rowTitles(online.menuRows), "Row 1,Row 2", "The rows on the last tab")
  end)
  logger.trace("passed test testThePagePressesPickTheTabsAroundThePickedOne")
end

-- A tab opens on the row that was selected when it was left
local function testATabKeepsItsSelectedRow()
  withTabs(createTabbedOptions({}), function(stack, online)
    goToRows(stack)
    press(stack, UIKeyPress.DOWN)
    press(stack, UIKeyPress.DOWN)
    press(stack, UIKeyPress.NEXT_PAGE)
    assertEqual(online.menuRows.menu.selectedIndex, 1, "The selected row of a tab not shown before")
    press(stack, UIKeyPress.PREVIOUS_PAGE)
    assertEqual(online.menuRows.menu.selectedIndex, 3, "The selected row back on the first tab, the one selected when it was left")
  end)
  logger.trace("passed test testATabKeepsItsSelectedRow")
end

local function testTappingATabPicksIt()
  withTabs(createTabbedOptions({}), function(_, online)
    tapMiddle(assert(online.menuRows.tabs).buttonGroup.buttons[2])
    assertEqual(rowTitles(online.menuRows), "Endless,Time Attack", "The rows after tapping the second tab")
    assertEqual(assert(online.menuRows.tabs).buttonGroup.selectedIndex, 2, "The picked tab after tapping the second")
  end)
  logger.trace("passed test testTappingATabPicksIt")
end

-- The wheel over a tab's rows gives them the presses from the tabs, and the selection with them
local function testTheWheelOverTheRowsGivesThemThePressesFromTheTabs()
  withTabs(createTabbedOptions({}), function(stack, online)
    local firstRow = online.menuRows.menu.menuItems[1]
    local x, y = firstRow:getScreenPos()
    touchHandler:scroll(x + firstRow.layoutRect.width / 2, y + firstRow.layoutRect.height / 2, 0, -1)
    settle()
    assertEqual(online.menuRows.focusedPart, online.menuRows.menu, "The part with the presses after the wheel over the rows")
    assertEqual(online.menuRows.menu.selectedIndex, 2, "The row the wheel selected")
    assert(online.menuRows.menu.menuItems[2].isSelected and not assert(online.menuRows.tabs).row.isSelected,
           "the selection shows on the row the wheel selected, not on the tabs")
    press(stack, UIKeyPress.DOWN)
    assertEqual(online.menuRows.menu.selectedIndex, 3, "The row a down selected after the wheel")
  end)
  logger.trace("passed test testTheWheelOverTheRowsGivesThemThePressesFromTheTabs")
end

-- A menu a tab's row opens shows no tabs, and back returns to the tab and row it came from with the tabs over them
local function testAMenuATabsRowOpensShowsNoTabsUntilBack()
  withTabs(createTabbedOptions({}), function(stack, online)
    goToRows(stack)
    press(stack, UIKeyPress.SELECT)
    local esmeRows = SceneRecorder.getShownMenuRows(stack)
    local _, firstRowY = esmeRows.menu.menuItems[1]:getScreenPos()
    assertEqual(shownPage(stack).topBar.heading.text, "Esme", "The heading of the menu the row opened")
    assert(esmeRows.tabs == nil, "a menu without tabs shows none")
    assertEqual(firstRowY, 72, "The first row's top without tabs, 12 under the top bar")
    press(stack, UIKeyPress.BACK)
    assert(assert(online.menuRows.tabs).row:isOnScreen(), "back shows the tabs again")
    assertEqual(rowTitles(online.menuRows), "Esme,Bones,Rattles", "The rows back on the tabs, the first tab's")
    assertEqual(online.menuRows.menu.selectedIndex, 1, "The selected row back on the tabs, the one opened")
  end)
  logger.trace("passed test testAMenuATabsRowOpensShowsNoTabsUntilBack")
end

-- A menu of tabs offers changing tabs, and open only while the selected row opens something
local function testHintsOfferTabsOnAMenuOfTabsAndOpenOnlyOnARowThatOpens()
  local options = createTabbedOptions({})
  local tabs = assert(options.tabs)
  tabs[2].rows = {}
  local lastTabRows = assert(tabs[3].rows)
  lastTabRows[2] = {title = "Line", createItem = function(itemOptions)
    return ui.MenuItem(itemOptions)
  end}
  withTabs(options, function(stack, online)
    assertEqual(hintActions(stack), "tab,back", "The hints on the tabs, which open nothing")
    goToRows(stack)
    assertEqual(hintActions(stack), "tab,back,open", "The hints on a row that opens something")
    assertEqual(#stack.hintBar.hints[1].glyphs, 2, "The buttons the tab hint names, one for each way")
    press(stack, UIKeyPress.NEXT_PAGE)
    assertEqual(hintActions(stack), "tab,back", "The hints on a tab without rows")
    press(stack, UIKeyPress.NEXT_PAGE)
    assertEqual(hintActions(stack), "tab,back", "The hints on a row that opens nothing")
    press(stack, UIKeyPress.DOWN)
    assertEqual(hintActions(stack), "tab,back", "The hints on a row whose item takes no presses")
  end)
  logger.trace("passed test testHintsOfferTabsOnAMenuOfTabsAndOpenOnlyOnARowThatOpens")
end

-- The hints follow the selection: moving onto a row that opens something adds open, and moving off it takes open away
local function testHintsFollowTheSelectionOntoAndOffARowThatOpens()
  local home = HomeScene({rows = {{title = "Settings", open = function() end}, {title = "Note"}}}, "Online", true)
  withHomeOf(1280, 720, home, function(stack)
    assertEqual(hintActions(stack), "back,open", "The hints on a row that opens something")
    press(stack, UIKeyPress.DOWN)
    assertEqual(hintActions(stack), "back", "The hints on a row that opens nothing")
    press(stack, UIKeyPress.UP)
    assertEqual(hintActions(stack), "back,open", "The hints back on the row that opens something")
  end)
  logger.trace("passed test testHintsFollowTheSelectionOntoAndOffARowThatOpens")
end

-- A scene offering nothing, as a match, hides the hint bar, and the menu under it shows its hints again once it is left
local function testASceneOfferingNothingHidesTheHintBar()
  local lastDeviceType = inputManager.lastDeviceType
  inputManager.lastDeviceType = "keyboard"
  local ok, err = pcall(withHome, function(stack)
    ---@class TestMatchScene : Scene
    local match = Scene({})
    match.name = "TestMatchScene"
    stack:push(match)
    settle()
    assertEqual(hintActions(stack), "", "The hints over a scene offering nothing")
    assert(not stack.hintBar.isVisible, "the hint bar hides over it")
    stack:pop()
    settle()
    assertEqual(hintActions(stack), "open", "The hints back on Home")
    assert(stack.hintBar.isVisible and stack.hintBar:getCurrentDrawState() == "default", "the hint bar shows back on Home")
  end)
  inputManager.lastDeviceType = lastDeviceType
  assert(ok, err)
  logger.trace("passed test testASceneOfferingNothingHidesTheHintBar")
end

-- The screens of their own content, mod management and the controls, offer back on the stack's hint bar like every menu
local function testScenesOfTheirOwnContentOfferBack()
  withHome(function(stack)
    for _, scene in ipairs({ModManagementScene(), InputConfigMenuScene()}) do
      stack:push(scene)
      settle()
      assertEqual(hintActions(stack), "back", "The hints over " .. scene.name)
      stack:pop()
      settle()
    end
  end)
  logger.trace("passed test testScenesOfTheirOwnContentOfferBack")
end

-- A menu's heading is the first in its rows' flow, worked out each time the menu is shown, and shows while it has no rows
local function testAMenusHeadingShowsOverItsRowsAndWithoutThem()
  local message = "Select a player name to ask for a match."
  local home = HomeScene({rows = plainRows(2), heading = function()
    return message
  end})
  withHomeOf(1280, 720, home, function()
    local heading = home.menuRows.menu.children[1]
    local _, headingY = heading:getScreenPos()
    local _, firstRowY = home.menuRows.menu.menuItems[1]:getScreenPos()
    assertEqual(heading.label.text, message, "The heading's text")
    assertEqual(headingY, 72, "The heading's top, 12 under the top bar")
    assertEqual(firstRowY, headingY + heading.layoutRect.height + 8, "The first row's top, 8 under the heading")
    message = "You are all alone in the lobby :("
    home.menuRows.shown.rows = {}
    home.menuRows:refresh()
    settle()
    assertEqual(#home.menuRows.menu.children, 1, "The rows' flow without rows, the heading alone")
    assertEqual(home.menuRows.menu.children[1].label.text, message, "The heading's text worked out again")
  end)
  logger.trace("passed test testAMenusHeadingShowsOverItsRowsAndWithoutThem")
end

-- A row's heading is right above it in the rows' flow, once however often the rows are shown
local function testARowsHeadingShowsRightAboveIt()
  local home = HomeScene({rows = {{title = "Esme"}, {title = "Madam Q vs Compass", heading = "Spectate"}}})
  withHomeOf(1280, 720, home, function()
    home.menuRows:refresh()
    settle()
    local children = home.menuRows.menu.children
    assertEqual(#children, 3, "The rows' flow, the two rows and the heading")
    assertEqual(children[2].label.text, "Spectate", "The text of the heading, the second in the flow")
    assert(children[3] == home.menuRows.menu.menuItems[2], "the row with the heading is right under it")
  end)
  logger.trace("passed test testARowsHeadingShowsRightAboveIt")
end

-- A row's badge can be highlighted, as for something the player is asked to answer
local function testARowsBadgeCanBeHighlighted()
  local home = HomeScene({rows = {{title = "Magellan", badge = "Wants to play", isBadgeHighlighted = true},
                                  {title = "Esme", badge = "Request sent", isBadgeDashed = true}}})
  withHomeOf(1280, 720, home, function()
    local highlighted, dashed = home.menuRows.menu.menuItems[1].badges[1], home.menuRows.menu.menuItems[2].badges[1]
    assertEqual(highlighted:getCurrentDrawState(), "highlighted", "The draw state of a highlighted badge")
    assert(highlighted.label.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.PICKED), "a highlighted badge's value is in the picked color")
    assertEqual(dashed:getCurrentDrawState(), "dashed", "The draw state of a dashed badge")
  end)
  logger.trace("passed test testARowsBadgeCanBeHighlighted")
end

-- A row that makes an item of a fixed height keeps that height, as for a long list of short lines
local function testARowsItemOfAFixedHeightKeepsIt()
  local home = HomeScene({rows = {{title = "Line", createItem = function(options)
    local item = ui.MenuItem(options)
    item:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(44)})
    return item
  end}}})
  withHomeOf(1280, 720, home, function()
    assertEqual(home.menuRows.menu.menuItems[1].layoutRect.height, 44, "The height of the item")
  end)
  logger.trace("passed test testARowsItemOfAFixedHeightKeepsIt")
end

logger.info("running MenuSceneTests")
testOpenGoesDeeperAndBackReturnsToTheSameRow()
testBackOnHomeStaysOnHome()
testBackOnHomeDoesWhatItsPageWasGivenForIt()
testBackOnHomeWithNothingGivenForItIsSilent()
testASceneOpenedOverMenusNamesThemAboveItsHeading()
testASceneWithNoWayBackNamesItselfAlone()
testAMenuNamingTheMenuBelowLeavesItOutOfThePath()
testAMenuNamedBelowTheTopBarIsHeadedByTheMenuBelow()
testAMenuCanChooseItsCrumb()
testOpenRunsARowsAction()
testHintsOfferBackOnlyAboveHome()
testHintsFollowTheSelectionOntoAndOffARowThatOpens()
testASceneOfferingNothingHidesTheHintBar()
testScenesOfTheirOwnContentOfferBack()
testRowsShowTheirBadgeAndCheckAsTheyAreWhenShown()
testAListOfMoreRowsThanFitScrollsThem()
testDownFromTheLastWholeRowShowsTheNextOneWhole()
testRefreshKeepsTheMenuAndRow()
testRefreshKeepsTheSelectionInsideFewerRows()
testRowsCanOptOutOfTranslation()
testARowThatMakesItsItemShowsItAsTheOtherRows()
testLeavingAMenuTellsIt()
testAMenuOpensScrolledToItsTop()
testThePageIsOneColumnBetweenTheTopBarAndTheHintBar()
testRowsFillTheColumn8Apart()
testAOneLineMenusRowsAre44High4Apart()
testAMenuSetsItsRowsTextSizes()
testTappingARowOpensIt()
testEnteringAMenuTellsIt()
testTheWheelMovesTheSelection()
testAMenusCardIsPinnedAboveItsRows()
testAFirstMenuOfferingBackIsNamedInThePathAboveIt()
testAMenuCanSitItsRowsAtTheBottom()
testAQuestionCentersItsCardAndRowsTogether()
testUpdatingARowShowsItsChangesOnItsItem()
testARowsMarksShowAtItsRightInTheirOwnColors()
testARowIsToldWhenItIsSelected()
testBackTellsOnlyTheRowItReturnsTo()
testAMenuTakesPressesOnlyWhileItsOwnerDoes()
testAMenuOfTabsShowsThemUnderTheTopBarOverThePickedTabsRows()
testThePagePressesPickTheTabsAroundThePickedOne()
testATabKeepsItsSelectedRow()
testTappingATabPicksIt()
testTheWheelOverTheRowsGivesThemThePressesFromTheTabs()
testAMenuATabsRowOpensShowsNoTabsUntilBack()
testHintsOfferTabsOnAMenuOfTabsAndOpenOnlyOnARowThatOpens()
testAMenusHeadingShowsOverItsRowsAndWithoutThem()
testARowsHeadingShowsRightAboveIt()
testARowsBadgeCanBeHighlighted()
testARowsItemOfAFixedHeightKeepsIt()
