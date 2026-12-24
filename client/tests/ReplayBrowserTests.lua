local ReplayBrowserScene = require("client.src.scenes.ReplayBrowserScene")
local ReplayGameScene = require("client.src.scenes.ReplayGameScene")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")
local ReplayFilterKind = require("client.src.scenes.replayBrowser.ReplayFilterKind")
local ReplayListMenu = require("client.src.scenes.replayBrowser.ReplayListMenu")
local ReplaySearchMenu = require("client.src.scenes.replayBrowser.ReplaySearchMenu")
local ReplayEntry = require("client.src.ReplayEntry")
local ReplayLibrary = require("client.src.ReplayLibrary")
local DateFormat = require("client.src.DateFormat")
local ReplayV3 = require("common.data.ReplayV3")
local Match = require("common.engine.Match")
local GeneratorSource = require("common.engine.GeneratorSource")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local inputManager = require("client.src.inputManager")
local TestInput = require("client.tests.TestInput")
local SceneRecorder = require("client.tests.SceneRecorder")
local TrackRecorder = require("client.tests.TrackRecorder")
local TestUtils = require("common.tests.TestUtils")
local Layout = require("client.src.ui.Layout")
local touchHandler = require("client.src.ui.touchHandler")
local consts = require("common.engine.consts")
local json = require("common.lib.dkjson")
local logger = require("common.lib.logger")
local Time = require("common.lib.Time")

local assertEqual = TestUtils.assertEqual
local settle = SceneRecorder.settle

local BASE = "__ReplayBrowserTests"
local DAY_FOLDER = BASE .. "/v049/2026/11/15"
local NOVEMBER = DateFormat.formatMonth(2026, 11)
local NOVEMBER_15 = DateFormat.formatDayWithYear(2026, 11, 15)
local READ_TIMEOUT_SECONDS = 5

-- Removes the folder and everything in it
---@param path string
local function removeAll(path)
  local info = love.filesystem.getInfo(path)
  if info and info.type == "directory" then
    for _, item in ipairs(love.filesystem.getDirectoryItems(path)) do
      removeAll(path .. "/" .. item)
    end
  end
  love.filesystem.remove(path)
end

-- Removes the test's replays folder
local function removeReplays()
  removeAll(BASE)
end

-- Returns the data of an Endless replay of Rattles at level 5 lasting 10 seconds, recorded at the minute of the hour on November
-- 15th 2026, or on the day given, on a stage of an id no stage has
---@param minute integer
---@param day integer?
---@return table
local function endlessReplayData(minute, day)
  local mode = GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS)
  local match = Match(GeneratorSource(1, false), mode.matchRules)
  match:createStackWithSettings(LevelPresets.getModern(5), false, "controller")
  local replay = json.decode(json.encode(match:createNewReplay()))
  replay.metadata.gameModeName = "endless"
  replay.metadata.timestamp = os.time({year = 2026, month = 11, day = day or 15, hour = 18, min = minute, sec = 0})
  replay.metadata.duration = 600
  replay.metadata.stageId = "noSuchStage"
  replay.metadata.stacks = {{stackIndex = 1, name = "Rattles", level = 5, wins = 0}}
  replay.stacks[1].inputs = "A600"
  return replay
end

-- Returns the data of a casual versus replay of Rattles winning against the opponent, Esme when not given, 2 wins to 1 going into
-- it, recorded at the minute of the hour on November 15th 2026, or on the day given
---@param minute integer
---@param opponent string?
---@param day integer?
---@return table
local function versusReplayData(minute, opponent, day)
  local replay = endlessReplayData(minute, day)
  replay.metadata.gameModeName = "VS"
  replay.metadata.winnerIndex = 1
  replay.metadata.stacks = {{stackIndex = 1, name = "Rattles", level = 10, wins = 2},
                            {stackIndex = 2, name = opponent or "Esme", level = 10, wins = 1}}
  replay.stacks[2] = replay.stacks[1]
  return replay
end

-- Returns the entry the browser makes of the data
---@param data table
---@return ReplayEntry
local function entryOf(data)
  local replay = ReplayV3.createFromTable(json.decode(json.encode(data)), true)
  return ReplayEntry.createFromReplay("test.json", replay)
end

-- Writes the replay files, each name to the contents, into the folder under the test's replays folder
---@param folder string
---@param files table<string, string>
local function writeReplays(folder, files)
  love.filesystem.createDirectory(folder)
  for name, contents in pairs(files) do
    assert(love.filesystem.write(folder .. "/" .. name, contents))
  end
end

-- Writes the replay into the folder and the file the game saves it in, under the test's replays folder
---@param data table
local function saveAsTheGameDoes(data)
  local replay = ReplayV3.createFromTable(json.decode(json.encode(data)), true)
  local folder = BASE .. replay:generatePath("/"):sub(#ReplayLibrary.BASE_PATH + 1)
  writeReplays(folder, {[replay:generateFileName() .. ".json"] = json.encode(data)})
end

---@type ReplayBrowserScene?
local lastOpenedBrowser

-- Runs the test on a replays folder of its own, which the browser lists, showing length and wins, as a player named Magellan
-- unless named, on a navigation stack of its own showing Home, removing the folder and putting back what the test changed
-- afterwards
---@param test fun()
---@param playerName string?
local function withReplaysFolder(test, playerName)
  removeReplays()
  lastOpenedBrowser = nil
  local lastReplayPath, showResults, name = GAME.lastReplayPath, config.show_replay_results, config.name
  GAME.lastReplayPath = nil
  config.show_replay_results = true
  config.name = playerName or "Magellan"
  SceneRecorder.runOnStack(MainMenuScene(), test)
  GAME.lastReplayPath, config.show_replay_results, config.name = lastReplayPath, showResults, name
  removeReplays()
end

---@return MenuPage # the page of the scene the stack shows
local function shownPage()
  return SceneRecorder.getPage(GAME.navigationStack:getActiveScene())
end

---@return MenuRows # the rows of the scene the stack shows
local function shownMenuRows()
  return SceneRecorder.getShownMenuRows(GAME.navigationStack)
end

-- Runs a frame of the scene the stack shows, as the game does, and lays it out
local function runFrame()
  GAME.navigationStack:getActiveScene():update(0)
  settle()
end

-- Updates the screen's elements and then lays them out, as a frame of the game does for rows just made
local function updateThenLayOut()
  GAME.uiRoot:update(0)
  GAME.uiRoot:layOut()
end

-- Has the browser's library say the folder holds the number of replay files, more than it has, so it is read for good
---@param browser ReplayBrowserScene
---@param path string
---@param fileCount integer
local function pretendFolderHolds(browser, path, fileCount)
  local library = browser.library
  library.getFolderListing = function(self, listedPath)
    local listing = ReplayLibrary.getFolderListing(self, listedPath)
    if listing and listedPath == path then
      return {folders = listing.folders, fileCount = fileCount, oldestFileName = listing.oldestFileName,
              newestFileName = listing.newestFileName}
    end
    return listing
  end
end

-- Waits for the browser to read every replay asked for, then shows the rows of the menu the stack shows again
---@param browser ReplayBrowserScene
local function finishReading(browser)
  local startTime = love.timer.getTime()
  browser.library:update()
  while browser.library:isReading() do
    assert(love.timer.getTime() - startTime < READ_TIMEOUT_SECONDS, "the browser reads its replays within " .. READ_TIMEOUT_SECONDS .. "s")
    love.timer.sleep(0.005)
    browser.library:update()
  end
  browser.lastRefreshTime = -math.huge
  runFrame()
end

-- Returns the browser of the test's replays folder opened from Home on a screen of the size, 1280x720 when not given, in place
-- of any browser opened before, once it has read every replay
---@param width number?
---@param height number?
---@return ReplayBrowserScene
local function openBrowser(width, height)
  local stack = GAME.navigationStack
  stack:popTo(stack.scenes[1])
  if not width or not height then
    width, height = consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT
  end
  GAME:setCanvasSize(width, height)
  stack.parent:setLayoutRule("sizing", Layout.fixedSize(width, height))
  local browser = ReplayBrowserScene({basePath = BASE})
  lastOpenedBrowser = browser
  stack:push(browser)
  settle()
  finishReading(browser)
  return browser
end

-- Presses back on the menu the stack shows, as a player does
local function back()
  TestInput.dispatchToScene(GAME.navigationStack:getActiveScene(), UIKeyPress.BACK)
  settle()
end

-- Opens a search of the test's replays folder with the parts of a filter, as a row of the browser does, once it has read every replay
---@param browser ReplayBrowserScene
---@param parts ReplayFilterParts
local function openSearch(browser, parts)
  parts.folder = BASE
  browser:openMenu(ReplaySearchMenu(browser, {filter = parts}))
  settle()
  finishReading(browser)
  runFrame()
end

-- Returns the titles of the rows the browser shows
---@return string[]
local function rowTitles()
  local titles = {}
  for i, row in ipairs(shownMenuRows().shownRows) do
    titles[i] = row.title
  end
  return titles
end

---@param actual string[]
---@param expected string[]
local function assertList(actual, expected)
  local message = "expected " .. table.concat(expected, ", ") .. ", got " .. table.concat(actual, ", ")
  assert(#actual == #expected, message)
  for i = 1, #expected do
    assert(actual[i] == expected[i], message)
  end
end

---@return ReplayBrowserRow
local function selectedRow()
  local browser = assert(lastOpenedBrowser, "a browser is open")
  return assert(browser:getShownMenu():getSelectedRow(), "a row is selected")
end

---@return UiElement # the card of the menu the stack shows
local function shownCard()
  return assert(shownMenuRows().card, "the menu shows a card")
end

-- Opens the row of the title on the menu the stack shows, then waits for the browser to read what the menu it opens asks for
---@param title string
local function openRowTitled(title)
  for _, row in ipairs(shownMenuRows().shownRows) do
    if row.title == title then
      shownMenuRows():openRow(row)
      settle()
      if lastOpenedBrowser then
        finishReading(assert(lastOpenedBrowser))
      end
      return
    end
  end
  error("no row is titled " .. title .. " among " .. table.concat(rowTitles(), ", "))
end

-- Opens the rows of the titles, one after the other
---@param titles string[]
local function openRows(titles)
  for _, title in ipairs(titles) do
    openRowTitled(title)
  end
end

-- Opens the folder the game saves November 15th 2026's replays in
local function openNovember15()
  openRows({"v049", "2026", NOVEMBER, NOVEMBER_15})
end

-- Returns the field typing into the search the stack shows
---@return InputField
local function searchField()
  return (shownMenuRows().menu.menuItems[1]).field
end

-- Returns the texts the search the stack shows suggests for its field's text, its list's highlighted one first
---@return string[]
local function suggestionTexts()
  local list = (shownMenuRows().menu.menuItems[1]).suggestionList
  local texts = {}
  for i, suggestion in ipairs(list.suggestions) do
    texts[i] = suggestion.text
  end
  return texts
end

-- Returns the row of pills of the filters the search the stack shows uses, nil when it uses none
---@return ButtonRowMenuItem?
local function filtersRow()
  for i, row in ipairs(shownMenuRows().shownRows) do
    if row.title == "rp_filters" then
      return shownMenuRows().menu.menuItems[i]
    end
  end
end

-- Returns the titles of the pills of the filters the search the stack shows uses
---@return string[]
local function filterPillTitles()
  local titles = {}
  local row = filtersRow()
  for i, pill in ipairs(row and row.buttons or {}) do
    titles[i] = pill.title.text
  end
  return titles
end

-- Opens the editor of the filter whose pill is at the index
---@param index integer
local function openFilterPill(index)
  local row = assert(filtersRow(), "the search shows its filters")
  row.buttons[index]:onClick()
  settle()
  finishReading(assert(lastOpenedBrowser))
end

local function testTheMenuBackgroundIsUnderTheBrowser()
  assert(ReplayBrowserScene({}).showsMenuBackground, "the replay browser shows the menu background")
  logger.trace("passed test testTheMenuBackgroundIsUnderTheBrowser")
end

-- The first menu searches, has the switch showing the results, then lists the replays folder, under the heading Replays
local function testTheRootSearchesThenListsTheReplaysFolder()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0))})
    openBrowser()
    assertList(rowTitles(), {loc("rp_search"), loc("rp_go_to_latest"), "rp_show_results", "v049"})
    assertEqual(selectedRow().title, loc("rp_go_to_latest"), "The row selected on opening")
    assertEqual(shownPage().topBar.heading.text, loc("menu_replays"), "The heading on the browser's first menu")
    assert(shownPage().topBar.backButton.isVisible, "the back arrow leaves the browser")
    assert(shownMenuRows().card == nil, "a menu without replays has no card")
  end)
  logger.trace("passed test testTheRootSearchesThenListsTheReplaysFolder")
end

-- A folder lists its replays oldest first under its search, each row what it was, when and its length, with the score at its
-- right and its mode's icon when the folder has replays of several modes, the newest selected and on the card
local function testAFolderListsItsReplaysOldestFirst()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                              ["v049-2026-11-15-18-05-00-vs.json"] = json.encode(versusReplayData(5))})
    openBrowser()
    openNovember15()
    local older, newest = entryOf(versusReplayData(0)), entryOf(versusReplayData(5))
    assertList(rowTitles(), {loc("rp_search"), ReplayTextFormatter.getTitle(older, true), ReplayTextFormatter.getTitle(newest, true)})
    local newestRow = shownMenuRows().shownRows[3]
    assertEqual(newestRow.badge, "3–1", "The newest replay's score, the wins once it ended")
    assertEqual(newestRow.icon, nil, "A folder of one mode's replays shows no mode icon")
    assertEqual(shownPage().topBar.heading.text, NOVEMBER_15, "The heading on a day's folder, its day")
    assertEqual(shownMenuRows().menu.selectedIndex, 3, "The selected row, the newest replay's")
    assertEqual(shownCard().lineLabel.text, ReplayTextFormatter.getCardLine(newest), "The card shows the newest replay")
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-30-00-endless.json"] = json.encode(endlessReplayData(30))})
    openBrowser()
    openNovember15()
    assertEqual(shownMenuRows().shownRows[4].icon, "endless", "A folder of several modes' replays shows their icons")
  end)
  logger.trace("passed test testAFolderListsItsReplaysOldestFirst")
end

-- The similar press on a replay searches every replay of its mode against its opponent, the replay selected
local function testTheSimilarPressSearchesTheModeAndOpponent()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                              ["v049-2026-11-15-19-00-00-vs.json"] = json.encode(versusReplayData(60, "Cobalt"))})
    writeReplays(BASE .. "/v049/2026/11/16", {["v049-2026-11-16-18-00-00-vs.json"] = json.encode(versusReplayData(0, nil, 16)),
                                              ["v049-2026-11-16-18-30-00-endless.json"] = json.encode(endlessReplayData(30, 16))})
    openBrowser()
    openNovember15()
    local esmeGames = {ReplayTextFormatter.getTitle(entryOf(versusReplayData(0)), true),
                       ReplayTextFormatter.getTitle(entryOf(versusReplayData(0, nil, 16)), true)}
    local browser = GAME.navigationStack:getActiveScene()
    shownMenuRows().menu:setSelectedIndex(2)
    settle()
    TestInput.dispatchToScene(browser, UIKeyPress.SHOW_SIMILAR_REPLAYS)
    settle()
    finishReading(assert(lastOpenedBrowser))
    runFrame()
    assertList(rowTitles(), {"rp_filter", "rp_filters", loc("rp_add_filter"), esmeGames[1], esmeGames[2]})
    assertEqual(shownPage().topBar.heading.text, loc("rp_similar"), "The search's title")
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_player"), "Esme"),
                                    loc("rp_filter_value", loc("rp_filter_mode"), loc("menu_versus"))})
    assertEqual(shownMenuRows().shownRows[4].heading, loc("rp_matches", 2), "The heading over the results")
    assertEqual(selectedRow().title, esmeGames[1], "The replay the similar ones are of, selected")
  end, "Rattles")
  logger.trace("passed test testTheSimilarPressSearchesTheModeAndOpponent")
end

-- A search opened in a folder finds the replays in it and in its folders only, and one opened on a month or a day of a version's
-- folder those of its version played then
local function testASearchFindsInItsFolder()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0))})
    writeReplays(BASE .. "/v049/2026/11/16", {["v049-2026-11-16-18-00-00-vs.json"] = json.encode(versusReplayData(0, nil, 16))})
    writeReplays(BASE .. "/mine", {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(1))})
    openBrowser()
    openRowTitled("v049")
    openRowTitled(loc("rp_search"))
    assertEqual(shownMenuRows().shownRows[3].heading, loc("rp_matches", 2), "The replays in the version's folder")
    searchField():stopEditing()
    back()
    openRows({"2026", NOVEMBER})
    openRowTitled(loc("rp_search"))
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_dates"), NOVEMBER)})
    assertEqual(shownMenuRows().shownRows[4].heading, loc("rp_matches", 2), "The replays of the month")
    searchField():stopEditing()
    back()
    openRowTitled(NOVEMBER_15)
    openRowTitled(loc("rp_search"))
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_dates"), NOVEMBER_15)})
    assertEqual(shownMenuRows().shownRows[4].heading, loc("rp_match_one"), "The replays of one day")
  end)
  logger.trace("passed test testASearchFindsInItsFolder")
end

-- Typing into the search lists the filters, modes and players with a word starting so under its field; the arrow keys move the
-- highlight and return picks it, which narrows the results and shows the filter as a pill opening its editor, which removes it
local function testTypingListsSuggestionsAndReturnPicksTheHighlighted()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                              ["v049-2026-11-15-18-05-00-vs.json"] = json.encode(versusReplayData(5)),
                              ["v049-2026-11-15-19-00-00-vs.json"] = json.encode(versusReplayData(60, "Cobalt")),
                              ["v049-2026-11-15-18-30-00-endless.json"] = json.encode(endlessReplayData(30))})
    openBrowser()
    inputManager.lastDeviceType = "keyboard"
    openRowTitled(loc("rp_search"))
    local field = searchField()
    assert(field.isEditing, "the search starts typing, the keyboard used last")
    assertEqual(shownMenuRows().shownRows[2].title, loc("rp_add_filter"), "The row under the field without filters")
    assertEqual(shownMenuRows().shownRows[3].heading, loc("rp_matches", 4), "The heading over every replay")
    field:setValue("es")
    local esme = loc("rp_filter_value", loc("rp_filter_player"), "Esme") .. " · 2"
    assertList(suggestionTexts(), {esme})
    updateThenLayOut()
    runFrame()
    local list = (shownMenuRows().menu.menuItems[1]).suggestionList
    assert(list.parent == GAME.navigationStack:getActiveScene().uiRoot, "the suggestions are listed over the search")
    assertEqual(list.layoutRect.width, shownMenuRows().menu.menuItems[1].layoutRect.width, "The list's width, the field row's")
    field:stopEditing()
    runFrame()
    assertEqual(field.value, "", "The field once typing stops, as its text only finds suggestions")
    field:startEditing()
    field:setValue("e")
    assertList({suggestionTexts()[1], suggestionTexts()[2]}, {loc("rp_filter_value", loc("rp_filter_mode"), loc("menu_endless")) ..
                                                            " · 1", esme})
    inputManager.allKeys.isDown.down = 1
    TestInput.dispatchToScene(GAME.navigationStack:getActiveScene(), UIKeyPress.DOWN)
    inputManager.allKeys.isDown.down = nil
    assert(field.isEditing, "the arrow key down moves the highlight, typing on")
    assertEqual(list.highlightedIndex, 2, "The suggestion highlighted")
    field:confirm()
    runFrame()
    assert(not field.isEditing, "return stops typing")
    assert(list.parent == nil, "the suggestions are no longer listed")
    assertEqual(field.value, "", "The field once a suggestion is picked")
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_player"), "Esme")})
    assertEqual(#rowTitles(), 5, "The rows: the field, the filters, adding a filter and the two games against Esme")
    openFilterPill(1)
    assertEqual(rowTitles()[2], loc("rp_remove_filter"), "Removing the filter, under the field narrowing the names")
    openRowTitled(loc("rp_remove_filter"))
    assertEqual(#rowTitles(), 6, "The rows once the filter is removed: the field, adding a filter and every replay")
  end, "Rattles")
  logger.trace("passed test testTypingListsSuggestionsAndReturnPicksTheHighlighted")
end

-- A mode the other filters rule out is still suggested and listed, counting no replays
local function testAModeTheOtherFiltersRuleOutIsStillOffered()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                              ["v049-2026-11-15-18-30-00-endless.json"] = json.encode(endlessReplayData(30))})
    local browser = openBrowser()
    openSearch(browser, {players = {{name = "Esme"}}})
    local field = searchField()
    field:startEditing()
    field:setValue("end")
    assertList(suggestionTexts(), {loc("rp_filter_value", loc("rp_filter_mode"), loc("menu_endless")) .. " · 0"})
    field:stopEditing()
    runFrame()
    openRowTitled(loc("rp_add_filter"))
    openRowTitled(loc("rp_filter_mode"))
    assertList(rowTitles(), {loc("menu_versus"), loc("menu_endless"), loc("rp_add")})
    assertEqual(shownMenuRows().shownRows[1].badge, "1", "The versus replays")
    assertEqual(shownMenuRows().shownRows[2].badge, "0", "The Endless replays")
  end, "Rattles")
  logger.trace("passed test testAModeTheOtherFiltersRuleOutIsStillOffered")
end

-- Typing the start of a year suggests the years starting so, the newest first, and picking one finds the replays of that year
local function testTypingAYearSuggestsItsDates()
  withReplaysFolder(function()
    local lastYearsGame = versusReplayData(0)
    lastYearsGame.metadata.timestamp = os.time({year = 2025, month = 3, day = 2, hour = 18, min = 0, sec = 0})
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                              ["v049-2026-11-15-18-30-00-endless.json"] = json.encode(endlessReplayData(30))})
    writeReplays(BASE .. "/v049/2025/03/02", {["v049-2025-03-02-18-00-00-vs.json"] = json.encode(lastYearsGame)})
    local browser = openBrowser()
    openSearch(browser, {})
    local field = searchField()
    field:startEditing()
    field:setValue("20")
    local dates = loc("rp_filter_dates")
    assertList(suggestionTexts(), {loc("rp_filter_value", dates, "2026") .. " · 2", loc("rp_filter_value", dates, "2025") .. " · 1"})
    field:setValue("2025")
    field:confirm()
    runFrame()
    assertList(filterPillTitles(), {loc("rp_filter_value", dates, "2025")})
    assertEqual(#rowTitles(), 4, "The rows: the field, the filters, adding a filter and last year's game")
  end, "Rattles")
  logger.trace("passed test testTypingAYearSuggestsItsDates")
end

-- Go to Latest is set back, opening nothing, while there is no replay to go to
local function testGoToLatestIsSetBackWithoutReplays()
  withReplaysFolder(function()
    love.filesystem.createDirectory(BASE)
    local browser = openBrowser()
    local latest = selectedRow()
    assertEqual(latest.title, loc("rp_go_to_latest"), "The row selected")
    assert(latest.isSetBack, "Go to Latest is set back")
    shownMenuRows():openRow(latest)
    settle()
    assertEqual(#browser.menus, 1, "The menus open, as it opens nothing")
  end)
  logger.trace("passed test testGoToLatestIsSetBackWithoutReplays")
end

-- A folder's replays are held back while it is read, for a moment at most, so they don't come in a few at a time
local function testAFolderHoldsItsReplaysBackAMomentWhileRead()
  withReplaysFolder(function()
    writeReplays(BASE .. "/mine", {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0)),
                                   ["v049-2026-11-15-18-01-00-endless.json"] = json.encode(endlessReplayData(1))})
    local browser = openBrowser()
    local secondsHolding = ReplayListMenu.SECONDS_HOLDING_REPLAYS
    ReplayListMenu.SECONDS_HOLDING_REPLAYS = math.huge
    openRowTitled("mine")
    assertEqual(#rowTitles(), 3, "The rows once every replay is read: the search and the two replays")
    back()
    pretendFolderHolds(browser, BASE .. "/mine", 3)
    openRowTitled("mine")
    assertList(rowTitles(), {loc("rp_search")})
    ReplayListMenu.SECONDS_HOLDING_REPLAYS = 0
    finishReading(browser)
    assertEqual(#rowTitles(), 3, "The rows of the replays read, once the moment is over")
    ReplayListMenu.SECONDS_HOLDING_REPLAYS = secondsHolding
  end)
  logger.trace("passed test testAFolderHoldsItsReplaysBackAMomentWhileRead")
end

-- A long folder still being read splits by the dates its files' names span, so its rows don't turn from days into months as it is
-- read; once read, by the dates its replays were played on
local function testAFolderPartlyReadSplitsByItsFileNamesSpan()
  withReplaysFolder(function()
    writeReplays(BASE .. "/mine", {["v049-2026-10-01-18-00-00-endless.json"] = json.encode(endlessReplayData(0, 14)),
                                   ["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0, 15)),
                                   ["v049-2026-11-15-18-01-00-endless.json"] = json.encode(endlessReplayData(1, 15))})
    local mostRows = ReplayListMenu.MOST_REPLAY_ROWS
    ReplayListMenu.MOST_REPLAY_ROWS = 2
    local browser = openBrowser()
    openRowTitled("mine")
    assertList(rowTitles(), {loc("rp_search"), "Nov 14th 2026", "Nov 15th 2026"})
    back()
    pretendFolderHolds(browser, BASE .. "/mine", 4)
    local secondsHolding = ReplayListMenu.SECONDS_HOLDING_REPLAYS
    ReplayListMenu.SECONDS_HOLDING_REPLAYS = 0
    openRowTitled("mine")
    assertList(rowTitles(), {loc("rp_search"), NOVEMBER})
    ReplayListMenu.SECONDS_HOLDING_REPLAYS = secondsHolding
    ReplayListMenu.MOST_REPLAY_ROWS = mostRows
  end)
  logger.trace("passed test testAFolderPartlyReadSplitsByItsFileNamesSpan")
end

-- Picking a player while the search has one adds them beside it, each with a pill, and a player suggested shows their public id;
-- the players in use aren't suggested, and picking a checked player in the editor takes them out
local function testPickingAPlayerAddsThemBesideTheOthers()
  withReplaysFolder(function()
    local publicIds = {Rattles = 1, Esme = 2, Cobalt = 3}
    local function withIds(data)
      for _, stack in ipairs(data.metadata.stacks) do
        stack.publicId = publicIds[stack.name]
      end
      return json.encode(data)
    end
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = withIds(versusReplayData(0)),
                              ["v049-2026-11-15-18-05-00-vs.json"] = withIds(versusReplayData(5)),
                              ["v049-2026-11-15-19-00-00-vs.json"] = withIds(versusReplayData(60, "Cobalt"))})
    local browser = openBrowser()
    openSearch(browser, {players = {{name = "Esme", publicId = 2}}})
    local field = searchField()
    field:startEditing()
    field:setValue("esm")
    local player = loc("rp_filter_player")
    assertList(suggestionTexts(), {})
    field:setValue("rat")
    assertList(suggestionTexts(), {loc("rp_filter_value", player, "Rattles") .. " · 2"})
    local list = (shownMenuRows().menu.menuItems[1]).suggestionList
    assertEqual(list.suggestions[1].detail, "#1", "The player's public id beside them")
    field:confirm()
    runFrame()
    assertList(filterPillTitles(), {loc("rp_filter_value", player, "Esme"), loc("rp_filter_value", player, "Rattles")})
    assertEqual(#rowTitles(), 5, "The rows: the field, the filters, adding a filter and the two games of Esme and Rattles")
    openFilterPill(1)
    assertEqual(rowTitles()[2], loc("rp_remove_filter"), "The player editor, under its field")
    local esmeRow
    for _, row in ipairs(shownMenuRows().shownRows) do
      if row.title == "Esme" then
        esmeRow = row
      end
    end
    assert(esmeRow.isChecked, "Esme is checked")
    shownMenuRows():openRow(esmeRow)
    settle()
    runFrame()
    assertList(filterPillTitles(), {loc("rp_filter_value", player, "Rattles")})
  end, "Rattles")
  logger.trace("passed test testPickingAPlayerAddsThemBesideTheOthers")
end

-- A filter added from Add Filter is set on its editor and added by the Add row at its bottom, which is set back until the filter
-- has a value and counts the replays it would find; back leaves without adding it
local function testAddFilterAddsWithItsAddRow()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                              ["v049-2026-11-15-18-30-00-endless.json"] = json.encode(endlessReplayData(30))})
    openBrowser()
    openRowTitled(loc("rp_search"))
    searchField():stopEditing()
    openRowTitled(loc("rp_add_filter"))
    assertList(rowTitles(), {loc("rp_filter_player"), loc("rp_filter_mode"), loc("rp_filter_level"), loc("rp_filter_length"),
                             loc("rp_filter_apm"), loc("rp_filter_gpm"), loc("rp_filter_dates")})
    openRowTitled(loc("rp_filter_mode"))
    assertList(rowTitles(), {loc("menu_versus"), loc("menu_endless"), loc("rp_add")})
    assert(shownMenuRows().shownRows[3].isSetBack, "Add is set back until a mode is picked")
    openRowTitled(loc("menu_endless"))
    assertEqual(shownPage().topBar.heading.text, loc("rp_filter_mode"), "Picking a mode stays on its editor")
    assert(shownMenuRows().shownRows[2].isChecked, "the mode picked is checked")
    assertEqual(selectedRow().title, loc("rp_add"), "The row selected once a mode is picked")
    assertEqual(selectedRow().badge, loc("rp_match_one"), "The replays the filter would find")
    openRowTitled(loc("rp_add"))
    assertEqual(shownPage().topBar.heading.text, loc("rp_search"), "Add returns to the search")
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_mode"), loc("menu_endless"))})
    assertList(rowTitles(), {"rp_filter", "rp_filters", loc("rp_add_filter"), ReplayTextFormatter.getTitle(entryOf(endlessReplayData(30)), true)})
    openRowTitled(loc("rp_add_filter"))
    openRowTitled(loc("rp_filter_length"))
    assertList(rowTitles(), {"rp_least", "rp_most", loc("rp_add")})
    local getHeading = assert(shownMenuRows().shown.heading)
    assertEqual(getHeading(), loc("rp_match_one"), "The heading counting the replays the filters find")
    shownMenuRows().menu.menuItems[1].slider:setValue(60, true)
    finishReading(assert(lastOpenedBrowser))
    back()
    assertEqual(shownPage().topBar.heading.text, loc("rp_search"), "Back from an editor returns to the search")
    assertEqual(#filterPillTitles(), 1, "Back adds nothing")
  end)
  logger.trace("passed test testAddFilterAddsWithItsAddRow")
end

-- The replays folder lists its folders as they are on disk, then the replays in it, each opening its folders and replays, and a
-- replay there is shown on the card and watched
local function testTheFoldersAreListedAsOnDisk()
  withReplaysFolder(function()
    local data = endlessReplayData(0)
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(data)})
    writeReplays(BASE .. "/selfPlayCPU", {["v049-2025-12-16-05-04-34-CPU1-CPU2.json"] = json.encode(data)})
    writeReplays(BASE, {["v049-2026-11-15-18-01-00-endless.json"] = json.encode(endlessReplayData(1))})
    local browser = openBrowser()
    local loose = ReplayTextFormatter.getTitle(entryOf(endlessReplayData(1)), true)
    assertList(rowTitles(), {loc("rp_search"), loc("rp_go_to_latest"), "rp_show_results", "selfPlayCPU", "v049", loose})
    openNovember15()
    local entry = entryOf(data)
    assertList(rowTitles(), {loc("rp_search"), ReplayTextFormatter.getTitle(entry, true)})
    assertEqual(shownMenuRows().menu.selectedIndex, 2, "The selected row, the replay's")
    assertEqual(shownCard().lineLabel.text, ReplayTextFormatter.getCardLine(entry), "The card's line")
    local watched
    browser.playReplay = function(_, watchedReplay)
      watched = watchedReplay
      return true
    end
    openRowTitled(ReplayTextFormatter.getTitle(entry, true))
    assertEqual(watched.metadata.timestamp, data.metadata.timestamp, "The replay opening its row watches")
  end)
  logger.trace("passed test testTheFoldersAreListedAsOnDisk")
end

-- Each list of replays shows its selected replay on a card of its own, so back to a list shows its replay again
local function testBackToAListOfReplaysShowsItsReplayOnItsCard()
  withReplaysFolder(function()
    local endless, versus = endlessReplayData(0), versusReplayData(0)
    writeReplays(BASE .. "/mine", {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endless)})
    writeReplays(BASE .. "/mine/older", {["v049-2026-11-14-18-00-00-versus.json"] = json.encode(versus)})
    openBrowser()
    openRowTitled("mine")
    local card = shownCard()
    assertEqual(card.lineLabel.text, ReplayTextFormatter.getCardLine(entryOf(endless)), "The card's line in the folder")
    openRowTitled("older")
    local olderCard = shownCard()
    assert(olderCard ~= card, "the folder in it shows a card of its own")
    assertEqual(olderCard.lineLabel.text, ReplayTextFormatter.getCardLine(entryOf(versus)), "The card's line in the folder in it")
    back()
    assert(shownCard() == card, "back shows the folder's card")
    assertEqual(card.lineLabel.text, ReplayTextFormatter.getCardLine(entryOf(endless)), "The card's line back in the folder")
  end)
  logger.trace("passed test testBackToAListOfReplaysShowsItsReplayOnItsCard")
end

-- The card shows the replay the selection is on: one line of its mode, date and time, and stage, and a line for its player
local function testTheCardShowsTheSelectedReplay()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0)),
                              ["v049-2026-11-15-18-01-00-endless.json"] = json.encode(endlessReplayData(1))})
    openBrowser()
    openNovember15()
    shownMenuRows().menu:setSelectedIndex(2)
    local data = endlessReplayData(0)
    local date = DateFormat.toLocalDate(data.metadata.timestamp)
    local card = shownCard()
    assertEqual(card.lineLabel.text, loc("menu_endless") .. " · " .. DateFormat.formatDayWithYear(date.year, date.month, date.day)
                .. " · " .. DateFormat.formatTime(date), "The card's line, without the stage that isn't installed")
    assertEqual(#card.players.children, 1, "The players' lines on the card")
    local player = card.players.children[1]
    assertEqual(player.nameLabel.text, "Rattles", "The player's name")
    assertEqual(player.detailLabel.text, loc("rp_level", 5), "The player's details")
    assert(not (player.wonChip and player.wonChip.isVisible), "a game of one player has no winner")
    assert(not card.note.isVisible, "a replay that can be watched has no note")
  end)
  logger.trace("passed test testTheCardShowsTheSelectedReplay")
end

-- Returns the detail lines of the card's players shown, top to bottom
---@param card UiElement a replay's card
---@return string[]
local function playerDetails(card)
  local details = {}
  for _, player in ipairs(card.players.children) do
    if player.isVisible then
      details[#details + 1] = (player).detailLabel.text
    end
  end
  return details
end

-- A versus replay's card says whether it was ranked on its line, and each player is a line of their name and details beside
-- their icon, the winner's with the Won chip
local function testTheCardShowsEachPlayerOnALine()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs-Esme.json"] = json.encode(versusReplayData(0))})
    openBrowser()
    openNovember15()
    local card = shownCard()
    assertEqual(card.lineLabel.text, ReplayTextFormatter.getCardLine(entryOf(versusReplayData(0))), "The card's line")
    assert(card.lineLabel.text:find(loc("ss_casual"), 1, true), "the card's line says the game was casual")
    assertList(playerDetails(card), {loc("rp_level", 10), loc("rp_level", 10)})
    local winner = card.players.children[1]
    assert(winner.wonChip and winner.wonChip.isVisible, "the winner's line has the Won chip")
    local nameX, nameY = winner.nameLabel:getScreenPos()
    local detailX, detailY = winner.detailLabel:getScreenPos()
    assert(detailX >= nameX + winner.nameLabel.layoutRect.width, "the details follow the name on its line")
    assert(math.abs((detailY + winner.detailLabel.layoutRect.height / 2) - (nameY + winner.nameLabel.layoutRect.height / 2)) < 1,
           "the details are centered on the name's line")
  end)
  logger.trace("passed test testTheCardShowsEachPlayerOnALine")
end

-- On a phone the winner's details are written as large as the other player's, the Won chip taking no room from them alone
local function testTheWinnersDetailsAreAsLargeAsTheOthersOnAPhone()
  withReplaysFolder(function()
    local data = versusReplayData(0)
    data.metadata.stacks[1].name = "Cobalt"
    data.metadata.stacks[2].name = "Rattle"
    data.metadata.stacks[1].characterId = "aCharacterOfAVeryLongName"
    data.metadata.stacks[2].characterId = "aCharacterOfAVeryLongName"
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs-Esme.json"] = json.encode(data)})
    openBrowser(390, 844)
    openNovember15()
    settle()
    local players = shownCard().players.children
    assertEqual(players[1].detailLabel.text, players[2].detailLabel.text, "The players' details, alike for the test")
    assertEqual(players[1].detailLabel.shownFontSize, players[2].detailLabel.shownFontSize, "The winner's details' size")
  end)
  logger.trace("passed test testTheWinnersDetailsAreAsLargeAsTheOthersOnAPhone")
end

-- Each player's tile shows the icon of the character the replay recorded, and the theme's player icon for a character that
-- isn't installed
local function testEachPlayersTileShowsTheirCharactersIcon()
  withReplaysFolder(function()
    local characterId = visibleCharacters[1]
    local data = versusReplayData(0)
    data.metadata.stacks[1].characterId = characterId
    data.metadata.stacks[2].characterId = "noSuchCharacter"
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs-Esme.json"] = json.encode(data)})
    openBrowser()
    openNovember15()
    local players = shownCard().players.children
    assert(players[1].icon.image == characters[characterId].images.icon, "the first player's tile shows " .. characterId)
    assert(players[1].icon.color == nil, "a character's icon is drawn in its own colors")
    assert(players[2].icon.image ~= nil and players[2].icon.color ~= nil,
           "the tile of a player whose character isn't installed shows the player icon in the text's color")
  end)
  logger.trace("passed test testEachPlayersTileShowsTheirCharactersIcon")
end

-- The switch on the first menu hides the length and the score from the rows and the winner from the card
local function testTheSwitchOnTheFirstMenuHidesLengthAndWins()
  withReplaysFolder(function()
    local data = versusReplayData(0)
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs-Esme.json"] = json.encode(data)})
    openBrowser()
    local items = shownMenuRows().menu.menuItems
    assertEqual(rowTitles()[3], "rp_show_results", "The first menu's third row")
    local switch = items[3].switch
    switch:activate(InputSource.anyPlayer)
    assert(config.show_replay_results == false, "the switch turns length and wins off")
    openNovember15()
    local entry = entryOf(data)
    assertList(rowTitles(), {loc("rp_search"), ReplayTextFormatter.getTitle(entry, false)})
    local card = shownCard()
    assert(shownMenuRows().shownRows[2].badge == nil, "the score isn't shown")
    assertEqual(card.lineLabel.text, ReplayTextFormatter.getCardLine(entry), "The card's line, the same without them")
    assertList(playerDetails(card), {loc("rp_level", 10), loc("rp_level", 10)})
    local winner = card.players.children[1]
    assert(not (winner.wonChip and winner.wonChip.isVisible), "the winner isn't shown")
  end)
  logger.trace("passed test testTheSwitchOnTheFirstMenuHidesLengthAndWins")
end

-- Go to Latest opens the last saved replay's folder, the replay selected, so back selects the folder's row, then each folder's
-- above it up to the first menu
local function testGoToLatestOpensOnTheLastSavedReplay()
  withReplaysFolder(function()
    local timeAttack = endlessReplayData(30)
    timeAttack.metadata.gameModeName = "timeattack"
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0)),
                              ["v049-2026-11-15-18-30-00-timeattack.json"] = json.encode(timeAttack)})
    writeReplays(BASE .. "/v049/2026/11/14", {["v049-2026-11-14-18-00-00-endless.json"] = json.encode(endlessReplayData(0, 14))})
    GAME.lastReplayPath = DAY_FOLDER .. "/v049-2026-11-15-18-00-00-endless.json"
    local browser = openBrowser()
    assertEqual(#browser.menus, 1, "The menus the browser opens with")
    openRowTitled(loc("rp_go_to_latest"))
    assertEqual(shownPage().topBar.heading.text, NOVEMBER_15, "The heading of the menu the browser opens on, its folder's")
    assertEqual(assert(selectedRow().entry):getPath(), GAME.lastReplayPath, "The selected replay")
    assertEqual(shownCard().lineLabel.text, ReplayTextFormatter.getCardLine(entryOf(endlessReplayData(0))), "The card")
    for _, title in ipairs({NOVEMBER_15, NOVEMBER, "2026", "v049"}) do
      back()
      assertEqual(selectedRow().title, title, "The row back selects")
    end
    assertEqual(#browser.menus, 1, "The menus left after the last back")
  end)
  logger.trace("passed test testGoToLatestOpensOnTheLastSavedReplay")
end

-- A list of more replays than a menu shows splits into the years, months or days they were played on
local function testALongListSplitsByDate()
  withReplaysFolder(function()
    writeReplays(BASE .. "/mine", {["1.json"] = json.encode(endlessReplayData(0, 14)),
                                   ["2.json"] = json.encode(endlessReplayData(0, 15)),
                                   ["3.json"] = json.encode(endlessReplayData(1, 15))})
    local mostRows = ReplayListMenu.MOST_REPLAY_ROWS
    ReplayListMenu.MOST_REPLAY_ROWS = 2
    openBrowser()
    openRowTitled("mine")
    assertList(rowTitles(), {loc("rp_search"), "Nov 14th 2026", "Nov 15th 2026"})
    assertEqual(shownMenuRows().shownRows[3].badge, "2", "The replays of the later day")
    openRowTitled("Nov 15th 2026")
    assertEqual(#rowTitles(), 2, "The later day's replays")
    ReplayListMenu.MOST_REPLAY_ROWS = mostRows
  end)
  logger.trace("passed test testALongListSplitsByDate")
end

-- A folder shown while its replays are read says so over its rows, and fills in as they are read
local function testAMenuFillsInAsTheReplaysAreRead()
  withReplaysFolder(function()
    writeReplays(BASE, {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0))})
    local browser = ReplayBrowserScene({basePath = BASE})
    -- takes nothing the thread read yet, however fast it is
    browser.library.update = function()
    end
    GAME.navigationStack:push(browser)
    settle()
    assertList(rowTitles(), {loc("rp_search"), loc("rp_go_to_latest"), "rp_show_results"})
    assertEqual(browser.menus[1].shownReadingHeading, browser:getReadingHeading(), "The heading while reading")
    assert(browser.menus[1].shownReadingHeading ~= nil, "a folder being read says so")
    browser.library.update = nil
    finishReading(browser)
    assertList(rowTitles(), {loc("rp_search"), loc("rp_go_to_latest"), "rp_show_results",
                             ReplayTextFormatter.getTitle(entryOf(endlessReplayData(0)), true)})
    assertEqual(browser.menus[1].shownReadingHeading, nil, "The heading once read")
  end)
  logger.trace("passed test testAMenuFillsInAsTheReplaysAreRead")
end

local function testAnUnreadableReplayIsListedButDoesntStart()
  withReplaysFolder(function()
    writeReplays(BASE .. "/broken", {["v049-2026-11-15-18-00-00-endless.json"] = "{}"})
    openBrowser()
    openRowTitled("broken")
    assertList(rowTitles(), {loc("rp_search"), "v049-2026-11-15-18-00-00-endless.json"})
    local card = shownCard()
    assertEqual(card.lineLabel.text, "v049-2026-11-15-18-00-00-endless.json · " .. loc("rp_unreadable"), "The card's line")
    assert(not card.players.isVisible, "the card shows no players")
    local playCancelSfx = GAME.theme.playCancelSfx
    local cancelled = false
    GAME.theme.playCancelSfx = function()
      cancelled = true
    end
    local browser = GAME.navigationStack:getActiveScene()
    openRowTitled("v049-2026-11-15-18-00-00-endless.json")
    GAME.theme.playCancelSfx = playCancelSfx
    assert(GAME.navigationStack:getActiveScene() == browser, "an unreadable replay starts nothing")
    assert(cancelled, "opening it plays the cancel sound")
  end)
  logger.trace("passed test testAnUnreadableReplayIsListedButDoesntStart")
end

-- The browser plays the menu's music and a replay starts silent, its stage track playing only once its countdown ends
local function testAReplayStartsWithoutTheMenusMusic()
  TrackRecorder.run({"main"}, function()
    withReplaysFolder(function()
      writeReplays(BASE .. "/mine", {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0))})
      openBrowser()
      openRowTitled("mine")
      assertEqual(TrackRecorder.playingTrack(), "main", "The track playing in the browser")
      local browser = GAME.navigationStack:getActiveScene()

      openRowTitled(ReplayTextFormatter.getTitle(entryOf(endlessReplayData(0)), true))
      local isReplayPlaying = GAME.navigationStack:isTopScene(ReplayGameScene)
      local track = TrackRecorder.playingTrack()
      GAME.navigationStack:popTo(browser)

      assert(isReplayPlaying, "the replay should start")
      assertEqual(track, nil, "The track playing as the replay starts")
    end)
  end)
  logger.trace("passed test testAReplayStartsWithoutTheMenusMusic")
end

local function testBackOnTheRootLeavesTheBrowser()
  withReplaysFolder(function()
    openBrowser()
    back()
    assert(GAME.navigationStack:getActiveScene() == GAME.navigationStack.scenes[1], "back leaves the browser")
  end)
  logger.trace("passed test testBackOnTheRootLeavesTheBrowser")
end

-- The browser reads its replays into its library from when it is shown, not before, and stops when it is left; a new browser
-- reads them anew. They are in a folder the game doesn't save to, so the browser opens on its first menu.
local function testTheBrowserReadsItsReplaysOnlyWhileOnTheStack()
  withReplaysFolder(function()
    local files = {}
    for minute = 1, 20 do
      files[minute .. ".json"] = json.encode(endlessReplayData(minute))
    end
    writeReplays(BASE .. "/mine", files)
    local browser = ReplayBrowserScene({basePath = BASE})
    assertEqual(browser.library:getEntryCount(), 0, "The replays read before the browser is shown")
    GAME.navigationStack:push(browser)
    settle()
    assert(browser.library.thread ~= nil, "the browser reads its replays once shown")
    back()
    assert(browser.library.thread == nil, "the browser stops reading once left")

    browser = openBrowser()
    assertEqual(browser.library:getEntryCount(), 0, "The replays a new browser has before a folder of them is shown")
    openRowTitled("mine")
    assertEqual(browser.library:getEntryCount(), 20, "The replays the browser read")
  end)
  logger.trace("passed test testTheBrowserReadsItsReplaysOnlyWhileOnTheStack")
end

-- Returns whether every element under the element lies within the rect
---@param element UiElement
---@param left number
---@param right number
---@return boolean
local function liesWithin(element, left, right)
  for _, child in ipairs(element.children) do
    if child.isVisible then
      local x = child:getScreenPos()
      if x < left - 0.5 or x + child.layoutRect.width > right + 0.5 or not liesWithin(child, left, right) then
        return false
      end
    end
  end
  return true
end

-- On a phone the card is as wide as the screen less 12 each side, with everything on it inside it, and at the canvas size as wide
-- as the column
local function testTheCardFitsAnyScreen()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0))})
    for _, size in ipairs({{390, 844, 12, 366}, {consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, 422, 436}}) do
      openBrowser(size[1], size[2])
      openNovember15()
      local card = shownCard()
      local x = card:getScreenPos()
      assertEqual(x, size[3], "The card's left on a " .. size[1] .. " wide screen")
      assertEqual(card.layoutRect.width, size[4], "The card's width on a " .. size[1] .. " wide screen")
      assert(liesWithin(card, x, x + card.layoutRect.width), "everything on the card is inside it on a " .. size[1] .. " wide screen")
    end
  end)
  logger.trace("passed test testTheCardFitsAnyScreen")
end

-- Returns how many of the browser's rows are wholly shown under its card
---@return integer
local function wholeRowsShown()
  local menu = shownMenuRows().menu
  local _, menuTop = menu:getScreenPos()
  local menuBottom = menuTop + menu.layoutRect.height
  local count = 0
  for _, item in ipairs(menu.menuItems) do
    local _, y = item:getScreenPos()
    if item.isVisible and y >= menuTop - 0.5 and y + item.layoutRect.height <= menuBottom + 0.5 then
      count = count + 1
    end
  end
  return count
end

-- A day of versus replays shows the card of the selected one and at least 11 whole rows under it on a phone held upright, and
-- at least 8 at the canvas size
local function testADayShowsSeveralRowsUnderTheCard()
  withReplaysFolder(function()
    local files = {}
    for minute = 0, 11 do
      files[string.format("v049-2026-11-15-18-%02d-00-vs.json", minute)] = json.encode(versusReplayData(minute))
    end
    writeReplays(DAY_FOLDER, files)
    for _, size in ipairs({{390, 844, 11}, {consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, 8}}) do
      openBrowser(size[1], size[2])
      openNovember15()
      settle()
      local shown = wholeRowsShown()
      assert(shown >= size[3], shown .. " whole rows are shown at " .. size[1] .. "x" .. size[2] .. ", expected " .. size[3])
    end
  end)
  logger.trace("passed test testADayShowsSeveralRowsUnderTheCard")
end

-- A controller's press on the search's field stops the typing and goes on to the menu, as does the keyboard's arrow down
local function testAControllerPressLeavesTheField()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0))})
    openBrowser()
    inputManager.lastDeviceType = "keyboard"
    openRowTitled(loc("rp_search"))
    local field = searchField()
    assert(field.isEditing, "the search starts typing, the keyboard used last")
    inputManager.lastDeviceType = "controller"
    inputManager.mappedKeys.isDown["controller:down"] = 1
    TestInput.dispatchToScene(GAME.navigationStack:getActiveScene(), UIKeyPress.DOWN)
    inputManager.mappedKeys.isDown["controller:down"] = nil
    settle()
    assert(not field.isEditing, "a controller's press stops the typing")
    assertEqual(shownMenuRows().menu.selectedIndex, 2, "The row the press moves to, under the field")
    inputManager.lastDeviceType = "keyboard"
    shownMenuRows().menu:setSelectedIndex(1)
    searchField():startEditing()
    inputManager.allKeys.isDown.down = 1
    TestInput.dispatchToScene(GAME.navigationStack:getActiveScene(), UIKeyPress.DOWN)
    inputManager.allKeys.isDown.down = nil
    settle()
    assert(not searchField().isEditing, "the arrow key down stops the typing")
    assertEqual(shownMenuRows().menu.selectedIndex, 2, "The row the arrow key moves to")
    back()
    inputManager.lastDeviceType = "controller"
    openRowTitled(loc("rp_search"))
    assert(not searchField().isEditing, "the search opened with a controller doesn't start typing")
  end)
  logger.trace("passed test testAControllerPressLeavesTheField")
end

-- A count that changes while a slider is dragged doesn't end the drag: the rows are worked out again once the finger is off
local function testADragOnASliderGoesOnWhileTheCountChanges()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0))})
    openBrowser()
    openRowTitled(loc("rp_search"))
    searchField():stopEditing()
    openRowTitled(loc("rp_add_filter"))
    openRowTitled(loc("rp_filter_length"))
    local bar = shownMenuRows().menu.menuItems[1].slider.bar
    local x, y = bar:getScreenPos()
    local width, middleY = bar.layoutRect.width, y + bar.layoutRect.height / 2
    touchHandler:touch(x, middleY)
    for _, fraction in ipairs({0.25, 0.5, 0.75}) do
      touchHandler:drag(x + width * fraction, middleY)
      finishReading(assert(lastOpenedBrowser))
    end
    touchHandler:release(x + width * 0.75, middleY)
    finishReading(assert(lastOpenedBrowser))

    assertEqual(shownMenuRows().menu.menuItems[1].slider.value, 450, "The seconds the slider was dragged to, three quarters of 10:00")
    assertEqual(rowTitles()[3], loc("rp_add"), "The last row")
    assert(not shownMenuRows().shownRows[3].isSetBack, "the range can be added once the finger is off")
  end)
  logger.trace("passed test testADragOnASliderGoesOnWhileTheCountChanges")
end

-- A replay in a folder of a year but of no day is listed on the day its name says, and one without a date by itself, which has no
-- dates to search by
local function testAReplayOutsideTheDaysFoldersIsListed()
  withReplaysFolder(function()
    local undated = endlessReplayData(0)
    undated.metadata.timestamp = nil
    writeReplays(BASE .. "/v049/2026/Favorites", {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                                                  ["best.json"] = json.encode(undated)})
    openBrowser()
    openRowTitled("v049")
    assertList(rowTitles(), {loc("rp_search"), loc("rp_unknown_date"), "2026"})
    openRows({"2026", NOVEMBER, NOVEMBER_15, "Favorites"})
    assertEqual(#rowTitles(), 2, "The search and the replay")
    for _ = 1, 4 do
      back()
    end
    openRowTitled(loc("rp_unknown_date"))
    assertList(rowTitles(), {"Favorites"})
  end)
  logger.trace("passed test testAReplayOutsideTheDaysFoldersIsListed")
end

-- Each bound of a range moves the other along when set past it, and a select on a slider moves on to Add
local function testARangesBoundsMoveEachOtherAlong()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0))})
    openBrowser()
    openRowTitled(loc("rp_search"))
    searchField():stopEditing()
    openRowTitled(loc("rp_add_filter"))
    openRowTitled(loc("rp_filter_length"))
    local items = shownMenuRows().menu.menuItems
    local least, most = items[1].slider, items[2].slider
    most:setValue(60, true)
    least:setValue(120, true)
    finishReading(assert(lastOpenedBrowser))
    items = shownMenuRows().menu.menuItems
    assertEqual(items[2].slider.value, 120, "The most, moved up to the least")
    items[1].slider:setValue(30, true)
    finishReading(assert(lastOpenedBrowser))
    assertEqual(shownMenuRows().menu.menuItems[2].slider.value, 120, "The most, kept above the least")
    shownMenuRows().menu.menuItems[2].slider:setValue(20, true)
    finishReading(assert(lastOpenedBrowser))
    assertEqual(shownMenuRows().menu.menuItems[1].slider.value, 20, "The least, moved down to the most")
    shownMenuRows().menu.menuItems[1].slider:setValue(600, true)
    shownMenuRows().menu.menuItems[1].slider:setValue(30, true)
    finishReading(assert(lastOpenedBrowser))
    assertEqual(shownMenuRows().menu.menuItems[2].slider.value, 600, "The most, moved along to its end, Any")
    shownMenuRows().menu.menuItems[2].slider:setValue(20, true)
    finishReading(assert(lastOpenedBrowser))
    shownMenuRows().menu:setSelectedIndex(1)
    TestInput.dispatchToScene(GAME.navigationStack:getActiveScene(), UIKeyPress.SELECT)
    settle()
    assertEqual(selectedRow().title, loc("rp_add"), "A select on a slider moves on to Add")
    openRowTitled(loc("rp_add"))
    assertEqual(shownPage().topBar.heading.text, loc("rp_search"), "Add returns to the search")
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_length"), ReplayFilterKind.LENGTH.formatValue(20))})
    openFilterPill(1)
    assertEqual(rowTitles()[1], loc("rp_remove_filter"), "The first row of the editor of a filter in use")
    shownMenuRows().menu.menuItems[3].slider:setValue(600, true)
    finishReading(assert(lastOpenedBrowser))
    back()
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_length"),
                                        loc("rp_at_least", ReplayFilterKind.LENGTH.formatValue(20)))})
  end)
  logger.trace("passed test testARangesBoundsMoveEachOtherAlong")
end

-- The card of the results shows their newest once the replay it showed is no longer among them
local function testTheCardMovesToTheResultsOnceItsReplayIsFilteredOut()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                              ["v049-2026-11-15-19-00-00-vs.json"] = json.encode(versusReplayData(60, "Cobalt"))})
    openBrowser()
    inputManager.lastDeviceType = "keyboard"
    openRowTitled(loc("rp_search"))
    local card = shownCard()
    assertEqual(card.lineLabel.text, ReplayTextFormatter.getCardLine(entryOf(versusReplayData(60, "Cobalt"))), "The card at first")
    local field = searchField()
    field:setValue("esme")
    field:confirm()
    runFrame()
    assertEqual(shownCard().lineLabel.text, ReplayTextFormatter.getCardLine(entryOf(versusReplayData(0))), "The card once filtered")
  end, "Rattles")
  logger.trace("passed test testTheCardMovesToTheResultsOnceItsReplayIsFilteredOut")
end

-- A search finding nothing says so once it has looked through every replay
local function testASearchFindingNothingSaysSo()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0))})
    local browser = openBrowser()
    openSearch(browser, {players = {{name = "Nobody"}}})
    local titles = rowTitles()
    assertEqual(titles[#titles], loc("rp_no_matches"), "The last row")
    assertEqual(shownMenuRows().shownRows[#titles].heading, loc("rp_matches", 0), "The heading over it")
  end)
  logger.trace("passed test testASearchFindingNothingSaysSo")
end

-- The similar press on a game the player wasn't in searches both its players, and on an Endless game its level
local function testTheSimilarPressOfAnotherPlayersGame()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0)),
                              ["v049-2026-11-15-18-30-00-endless.json"] = json.encode(endlessReplayData(30))})
    openBrowser()
    openNovember15()
    local browser = GAME.navigationStack:getActiveScene()
    shownMenuRows().menu:setSelectedIndex(2)
    TestInput.dispatchToScene(browser, UIKeyPress.SHOW_SIMILAR_REPLAYS)
    settle()
    finishReading(assert(lastOpenedBrowser))
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_player"), "Rattles"),
                                    loc("rp_filter_value", loc("rp_filter_player"), "Esme"),
                                    loc("rp_filter_value", loc("rp_filter_mode"), loc("menu_versus"))})
    back()
    shownMenuRows().menu:setSelectedIndex(3)
    TestInput.dispatchToScene(browser, UIKeyPress.SHOW_SIMILAR_REPLAYS)
    settle()
    finishReading(assert(lastOpenedBrowser))
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_mode"), loc("menu_endless")),
                                    loc("rp_filter_value", loc("rp_filter_level"), "5")})
  end)
  logger.trace("passed test testTheSimilarPressOfAnotherPlayersGame")
end

-- A folder of no replays and no folders says so
local function testAnEmptyFolderSaysSo()
  withReplaysFolder(function()
    love.filesystem.createDirectory(BASE .. "/empty")
    openBrowser()
    openRowTitled("empty")
    assertList(rowTitles(), {loc("rp_search"), loc("rp_none")})
  end)
  logger.trace("passed test testAnEmptyFolderSaysSo")
end

-- A folder of more replays than a menu shows is split by day from its first replays read, not only once it has them all
local function testAFolderOfManyIsSplitWhileRead()
  withReplaysFolder(function()
    writeReplays(BASE .. "/mine", {["1.json"] = json.encode(endlessReplayData(0, 14)),
                                   ["2.json"] = json.encode(endlessReplayData(1, 14)),
                                   ["3.json"] = json.encode(endlessReplayData(2, 14))})
    local mostRows = ReplayListMenu.MOST_REPLAY_ROWS
    ReplayListMenu.MOST_REPLAY_ROWS = 2
    local browser = openBrowser()
    local secondsHolding = ReplayListMenu.SECONDS_HOLDING_REPLAYS
    ReplayListMenu.SECONDS_HOLDING_REPLAYS = 0
    writeReplays(BASE .. "/partly", {["1.json"] = json.encode(endlessReplayData(0, 14))})
    pretendFolderHolds(browser, BASE .. "/partly", 3)
    browser:openMenu(browser:createFolderMenu(BASE .. "/partly"))
    finishReading(browser)
    assertList(rowTitles(), {loc("rp_search"), "Nov 14th 2026"})
    ReplayListMenu.SECONDS_HOLDING_REPLAYS = secondsHolding
    back()
    openRowTitled("mine")
    assertList(rowTitles(), {loc("rp_search"), ReplayTextFormatter.getTitle(entryOf(endlessReplayData(0, 14)), true),
                             ReplayTextFormatter.getTitle(entryOf(endlessReplayData(1, 14)), true),
                             ReplayTextFormatter.getTitle(entryOf(endlessReplayData(2, 14)), true)})
    ReplayListMenu.MOST_REPLAY_ROWS = mostRows
  end)
  logger.trace("passed test testAFolderOfManyIsSplitWhileRead")
end

-- The dates editor's presets set the latest days, added from the search
local function testTheDatePresetsSetTheLatestDays()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-vs.json"] = json.encode(versusReplayData(0))})
    openBrowser()
    openRowTitled(loc("rp_search"))
    searchField():stopEditing()
    openRowTitled(loc("rp_add_filter"))
    openRowTitled(loc("rp_filter_dates"))
    assertList(rowTitles(), {loc("rp_today"), loc("rp_last_7_days"), loc("rp_last_30_days"), loc("rp_this_year"), loc("rp_from"),
                             loc("rp_to"), loc("rp_add")})
    openRowTitled(loc("rp_last_7_days"))
    assertEqual(selectedRow().title, loc("rp_add"), "A preset moves on to Add")
    openRowTitled(loc("rp_add"))
    local date = Time.getDate("*t", os.time() - 6 * 24 * 60 * 60)
    assertList(filterPillTitles(), {loc("rp_filter_value", loc("rp_filter_dates"),
                                        loc("rp_from_day", DateFormat.formatDayWithYear(date.year, date.month, date.day)))})
  end)
  logger.trace("passed test testTheDatePresetsSetTheLatestDays")
end

-- The browser is one scene on the navigation stack however deep its menus go, its top bar's crumb naming the menus under the one
-- shown, and each back shows the menu below on the row it was left on
local function testTheMenusAreOneSceneWhoseCrumbFollowsThem()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0))})
    local browser = openBrowser()
    local sceneCount = #GAME.navigationStack.scenes
    openRows({"v049", "2026", NOVEMBER})
    assertEqual(#GAME.navigationStack.scenes, sceneCount, "The scenes on the stack")
    assertEqual(#browser.menus, 4, "The menus open")
    assertEqual(shownPage().topBar.heading.text, NOVEMBER, "The heading of a month's menu")
    assertList(browser:getCrumb({}), {"v049", "2026"})
    assertEqual(#browser.uiRoot.children, 1, "The pages in the scene, the shown menu's only")
    back()
    assertEqual(shownPage().topBar.heading.text, "2026", "The heading after a back")
    assertList(browser:getCrumb({}), {loc("menu_replays"), "v049"})
    assertEqual(selectedRow().title, NOVEMBER, "The row selected after a back")
  end)
  logger.trace("passed test testTheMenusAreOneSceneWhoseCrumbFollowsThem")
end

-- Go to Latest, before a game was played this run, opens on the newest replay the game saved
-- The game saves a replay in the folder of its day in UTC; the browser lists it on the day it was played in the player's time zone,
-- before reading it by the time its file's name says and then by the time it says
local function testAReplayIsListedOnTheDayItWasPlayedWhereThePlayerIs()
  withReplaysFolder(function()
    local lateEvening, pastMidnight = endlessReplayData(0), endlessReplayData(0)
    lateEvening.metadata.timestamp = to_UTC(os.time({year = 2026, month = 11, day = 15, hour = 23, min = 30}))
    pastMidnight.metadata.timestamp = to_UTC(os.time({year = 2026, month = 11, day = 16, hour = 0, min = 30}))
    saveAsTheGameDoes(lateEvening)
    saveAsTheGameDoes(pastMidnight)
    openBrowser()
    openRows({"v" .. lateEvening.engineVersion, "2026", NOVEMBER})
    assertList(rowTitles(), {loc("rp_search"), NOVEMBER_15, DateFormat.formatDayWithYear(2026, 11, 16)})
    openRows({NOVEMBER_15, ReplayTextFormatter.getNameOfMode("endless")})
    local titles = rowTitles()
    assertEqual(#titles, 2)
    assertEqual(assert(selectedRow().entry):getTimestamp(), lateEvening.metadata.timestamp)
  end)
  logger.trace("passed test testAReplayIsListedOnTheDayItWasPlayedWhereThePlayerIs")
end

local function testGoToLatestOpensOnTheNewestSavedReplay()
  withReplaysFolder(function()
    writeReplays(DAY_FOLDER, {["v049-2026-11-15-18-00-00-endless.json"] = json.encode(endlessReplayData(0)),
                              ["v049-2026-11-15-18-30-00-endless.json"] = json.encode(endlessReplayData(30))})
    writeReplays(BASE .. "/v049/2026/11/14", {["v049-2026-11-14-18-00-00-endless.json"] = json.encode(endlessReplayData(0, 14))})
    openBrowser()
    openRowTitled(loc("rp_go_to_latest"))
    assertEqual(shownPage().topBar.heading.text, NOVEMBER_15, "The heading of the menu Go to Latest opens")
    assertEqual(assert(selectedRow().entry):getPath(), DAY_FOLDER .. "/v049-2026-11-15-18-30-00-endless.json", "The selected replay")
  end)
  logger.trace("passed test testGoToLatestOpensOnTheNewestSavedReplay")
end

logger.info("running ReplayBrowserTests")
testTheMenuBackgroundIsUnderTheBrowser()
testTheRootSearchesThenListsTheReplaysFolder()
testAFolderListsItsReplaysOldestFirst()
testTheSimilarPressSearchesTheModeAndOpponent()
testASearchFindsInItsFolder()
testTypingListsSuggestionsAndReturnPicksTheHighlighted()
testAModeTheOtherFiltersRuleOutIsStillOffered()
testTypingAYearSuggestsItsDates()
testPickingAPlayerAddsThemBesideTheOthers()
testAddFilterAddsWithItsAddRow()
testTheFoldersAreListedAsOnDisk()
testBackToAListOfReplaysShowsItsReplayOnItsCard()
testTheCardShowsTheSelectedReplay()
testTheCardShowsEachPlayerOnALine()
testTheWinnersDetailsAreAsLargeAsTheOthersOnAPhone()
testEachPlayersTileShowsTheirCharactersIcon()
testTheSwitchOnTheFirstMenuHidesLengthAndWins()
testGoToLatestOpensOnTheLastSavedReplay()
testGoToLatestIsSetBackWithoutReplays()
testAFolderHoldsItsReplaysBackAMomentWhileRead()
testAFolderPartlyReadSplitsByItsFileNamesSpan()
testALongListSplitsByDate()
testAMenuFillsInAsTheReplaysAreRead()
testAnUnreadableReplayIsListedButDoesntStart()
testAReplayStartsWithoutTheMenusMusic()
testBackOnTheRootLeavesTheBrowser()
testTheBrowserReadsItsReplaysOnlyWhileOnTheStack()
testTheCardFitsAnyScreen()
testADayShowsSeveralRowsUnderTheCard()
testAControllerPressLeavesTheField()
testADragOnASliderGoesOnWhileTheCountChanges()
testAReplayOutsideTheDaysFoldersIsListed()
testARangesBoundsMoveEachOtherAlong()
testTheCardMovesToTheResultsOnceItsReplayIsFilteredOut()
testASearchFindingNothingSaysSo()
testTheSimilarPressOfAnotherPlayersGame()
testAnEmptyFolderSaysSo()
testAFolderOfManyIsSplitWhileRead()
testTheDatePresetsSetTheLatestDays()
testTheMenusAreOneSceneWhoseCrumbFollowsThem()
testAReplayIsListedOnTheDayItWasPlayedWhereThePlayerIs()
testGoToLatestOpensOnTheNewestSavedReplay()
