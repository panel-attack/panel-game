local ui = require("client.src.ui")
local UIKeyPress = require("client.src.input.UIKeyPress")
local touchHandler = require("client.src.ui.touchHandler")
local TestInput = require("client.tests.TestInput")
local TestScreen = require("client.tests.TestScreen")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual
local NO_ACTIONS = {}

---@param titles string[]
---@return MenuRow[] # a row per title, each doing nothing when opened
local function createRows(titles)
  local rows = {}
  for i, title in ipairs(titles) do
    rows[i] = {title = title, open = function() end}
  end
  return rows
end

-- Returns a menu with the presses of a player, on a screen of its own
---@param options MenuRowsOptions
---@return MenuRows
---@return fun(press: UIKeyPress) dispatchPress makes the player's press
local function createMenuWithPresses(options)
  options.translate = false
  local menuRows = ui.MenuRows(options)
  TestScreen.put(menuRows, 1280, 720):layOut()
  local root = menuRows:getRoot()
  local inputSource = TestInput.playerSource()
  root:focusChild(menuRows, inputSource)
  return menuRows, function(press)
    TestInput.dispatch(root, inputSource, press)
  end
end

---@param menuRows MenuRows
---@param pageActions HintAction[]
---@return string # what the hint bar names, joined by commas
local function hintsOf(menuRows, pageActions)
  return table.concat(menuRows:getHintActionsWith(pageActions), ",")
end

-- Down goes from the tabs through the filters to the rows and up goes back, the selection showing only where the presses are
local function testUpAndDownMoveBetweenTheTabsTheFixedRowsAndTheRows()
  local menuRows, dispatchPress = createMenuWithPresses({tabs = {
    {title = "Leaderboard", fixedRows = createRows({"League"}), rows = createRows({"Esme", "Rattles"})},
    {title = "Players", rows = createRows({"Ari"})},
  }})
  local tabs = assert(menuRows.tabs)
  assert(menuRows.focusedPart == tabs and tabs.row.isSelected, "a menu of tabs opens on its tabs")
  assert(not menuRows.menu.menuItems[1].isSelected, "no row shows the selection while it is on the tabs")

  dispatchPress(UIKeyPress.DOWN)
  assert(menuRows.focusedPart == menuRows.fixedMenu, "down from the tabs reaches the fixed rows")
  assert(menuRows.fixedMenu.menuItems[1].isSelected and not tabs.row.isSelected, "the selection moved to the fixed row")
  dispatchPress(UIKeyPress.DOWN)
  assert(menuRows.focusedPart == menuRows.menu and menuRows.menu.menuItems[1].isSelected, "down from the fixed rows reaches the rows")
  dispatchPress(UIKeyPress.UP)
  dispatchPress(UIKeyPress.UP)
  assert(menuRows.focusedPart == tabs, "up twice is back on the tabs")
  logger.trace("passed test testUpAndDownMoveBetweenTheTabsTheFixedRowsAndTheRows")
end

-- The rows of a tab can all go while the selection is on them, as when the last player leaves the lobby
local function testUpLeavesRowsThatAllWentAway()
  local rows = createRows({"Ari"})
  local menuRows, dispatchPress = createMenuWithPresses({tabs = {{title = "Players", rows = function()
    return rows
  end}, {title = "Leaderboard", rows = createRows({"Esme"})}}})
  dispatchPress(UIKeyPress.DOWN)
  rows = {}
  menuRows:refresh()
  dispatchPress(UIKeyPress.UP)
  assert(menuRows.focusedPart == menuRows.tabs, "up from no rows reaches the tabs")
  logger.trace("passed test testUpLeavesRowsThatAllWentAway")
end

local function testATabKeepsItsSelectedRow()
  local enteredTabs = 0
  local menuRows, dispatchPress = createMenuWithPresses({tabs = {
    {title = "Players", rows = createRows({"Ari", "Esme", "Rattles"})},
    {title = "Leaderboard", rows = createRows({"Kit"}), onEnter = function()
      enteredTabs = enteredTabs + 1
    end},
  }})
  menuRows:selectRowAt(3)

  dispatchPress(UIKeyPress.NEXT_PAGE)
  assertEqual(assert(menuRows.tabs):getPickedIndex(), 2, "The tab picked by the next page press")
  assertEqual(menuRows.shownRows[1].title, "Kit", "The row of the second tab")
  assertEqual(enteredTabs, 1, "The times the second tab was told it is shown")
  dispatchPress(UIKeyPress.NEXT_PAGE)
  assertEqual(menuRows.shownRows[1].title, "Ari", "The first row after the last tab went on to the first")
  assertEqual(menuRows.menu.selectedIndex, 3, "The row selected when the first tab was left")
  logger.trace("passed test testATabKeepsItsSelectedRow")
end

local function testTheHintsNameWhatTheMenuAddsToThePage()
  local menuRows = createMenuWithPresses({rows = {{title = "Play", open = function() end}, {title = "Version 1"}}})
  assertEqual(hintsOf(menuRows, {"back"}), "back,open", "The hints on a row that opens")
  menuRows:selectRowAt(2)
  assertEqual(hintsOf(menuRows, {"back"}), "back", "The hints on a row that opens nothing")

  local tabbedRows, dispatchPress = createMenuWithPresses({tabs = {{title = "Players", rows = createRows({"Ari"})}}})
  assertEqual(hintsOf(tabbedRows, {"back"}), "tab,back", "The hints on the tabs")
  dispatchPress(UIKeyPress.DOWN)
  assertEqual(hintsOf(tabbedRows, NO_ACTIONS), "tab,open", "The hints on a tab's row without a way back")
  logger.trace("passed test testTheHintsNameWhatTheMenuAddsToThePage")
end

local function testAPageIsToldWhenTheRowsHintsChange()
  local menuRows = ui.MenuRows({translate = false, rows = createRows({"Play", "Quit"})})
  local page = ui.MenuPage({content = menuRows})
  local changes = 0
  page.onHintsChanged = function()
    changes = changes + 1
  end
  menuRows.menu:setSelectedIndex(2)
  assert(changes > 0, "selecting a row tells the page")
  logger.trace("passed test testAPageIsToldWhenTheRowsHintsChange")
end

-- Rows can share a title, as replays of the same two players do, so a refresh stays on the row itself
local function testRefreshingStaysOnTheSelectedRowOfASharedTitle()
  local menuRows = createMenuWithPresses({rows = createRows({"Esme vs Rattles", "Esme vs Rattles", "Esme vs Rattles"})})
  menuRows.menu:setSelectedIndex(2)
  menuRows:refresh()
  assertEqual(menuRows.menu.selectedIndex, 2, "The row selected after the refresh")
  logger.trace("passed test testRefreshingStaysOnTheSelectedRowOfASharedTitle")
end

-- A refresh during a touch on a row waits for it to end, so the touch keeps its row
local function testARefreshWaitsForTheTouchOnTheRows()
  local count = 1
  local menuRows = createMenuWithPresses({rows = function()
    return createRows({tostring(count)})
  end})
  local touchedItem = menuRows.menu.menuItems[1]
  touchHandler.touchedElement = touchedItem
  count = 2
  menuRows:refresh()
  menuRows:update(0)
  local itemDuringTouch = menuRows.menu.menuItems[1]
  touchHandler.touchedElement = nil
  menuRows:update(0)

  assert(itemDuringTouch == touchedItem, "the touched row's item stays during the touch")
  assertEqual(menuRows.shownRows[1].title, "2", "The row once the touch ended")
  logger.trace("passed test testARefreshWaitsForTheTouchOnTheRows")
end

logger.info("running MenuRowsTests")
testUpAndDownMoveBetweenTheTabsTheFixedRowsAndTheRows()
testUpLeavesRowsThatAllWentAway()
testATabKeepsItsSelectedRow()
testTheHintsNameWhatTheMenuAddsToThePage()
testAPageIsToldWhenTheRowsHintsChange()
testRefreshingStaysOnTheSelectedRowOfASharedTitle()
testARefreshWaitsForTheTouchOnTheRows()
