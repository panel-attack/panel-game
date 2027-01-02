local KeyDataEncoding = require("common.data.KeyDataEncoding")
local Localization = require("client.src.localization")
local Match = require("common.engine.Match")
local MatchDrawingTestingUtils = require("client.tests.MatchDrawingTestingUtils")
local MatchResults = require("client.src.MatchResults")
local MatchResultsTable = require("client.src.ui.MatchResultsTable")
local TestScreen = require("client.tests.TestScreen")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual

local FRAMES_PER_MINUTE = 3600

---@class StackSetup
---@field name string
---@field framesSurvived integer
---@field garbageLinesSent number
---@field usualGarbageLinesSent number? without what the boost added, all of it if nil
---@field health number? left at the end of 100, 0 if nil
---@field boost Boost?
---@field input string? what the player pressed on their first frame, left if nil

-- Returns the stack of a player as the results read it
---@param index integer
---@param setup StackSetup
---@return table
local function createStack(index, setup)
  local health = setup.health or 0
  local gameOverClock = setup.framesSurvived
  if health > 0 then
    gameOverClock = 0
  end
  return {
    player = {name = setup.name, publicId = index, boost = setup.boost},
    getMaxHealth = function() return 100 end,
    analytic = {data = {sent_garbage_lines = setup.usualGarbageLinesSent or setup.garbageLinesSent}},
    engine = {which = index, clock = setup.framesSurvived, game_over_clock = gameOverClock, health = health, inputMethod = "controller",
              confirmedInput = {setup.input or KeyDataEncoding.left},
              outgoingGarbage = {countLinesPushed = function() return setup.garbageLinesSent end}},
  }
end

-- Returns a match that ended
---@param setups StackSetup[]
---@param places integer[] of the stacks
---@return table
local function createMatch(setups, places)
  local stacks, engineStacks = {}, {}
  for i, setup in ipairs(setups) do
    stacks[i] = createStack(i, setup)
    engineStacks[i] = stacks[i].engine
  end
  return {
    stacks = stacks,
    engine = {stacks = engineStacks, getPlaceOfStack = function(_, index) return places[index] end, getPerformance = Match.getPerformance},
  }
end

---@return Boost
local function createBoost(healthMultiplier, attackMultiplier)
  return {healthMultiplier = healthMultiplier, attackMultiplier = attackMultiplier}
end

local function testResultsAreInTheOrderOfThePlaces()
  local results = MatchResults.create(createMatch({
    {name = "Second", framesSurvived = 7200, garbageLinesSent = 90},
    {name = "Tied, later in the alphabet", framesSurvived = 3600, garbageLinesSent = 10},
    {name = "First", framesSurvived = 7200, garbageLinesSent = 20, health = 20.4},
    {name = "Tied", framesSurvived = 3600, garbageLinesSent = 5},
  }, {2, 3, 1, 3}))
  local first, second = results.players[1], results.players[2]
  assertEqual(first.name, "First", "First")
  assertEqual(first.healthLeft, 21, "Health of who was still in")
  assertEqual(first.garbageLinesPerMinute, 10, "Lines per minute of the first")
  assertEqual(second.name, "Second", "Second")
  assertEqual(second.healthLeft, nil, "Health of who went out")
  assertEqual(results.players[3].name, "Tied", "Third")
  assertEqual(results.hasBoosts, false, "Boosts")
  assertEqual(results.averageFramesSurvived, nil, "Average without boosts")
end

-- The averages are those the server measures the boosts against, so they leave out who gave up or pressed nothing
local function testResultsShowWhatBoostsAreMeasuredAgainst()
  local results = MatchResults.create(createMatch({
    {name = "Won", framesSurvived = 3600, garbageLinesSent = 30, usualGarbageLinesSent = 24, health = 50, boost = createBoost(1, 1.25)},
    {name = "Went out", framesSurvived = 1800, garbageLinesSent = 60, usualGarbageLinesSent = 59, boost = createBoost(1.5, 1)},
    {name = "Gave up", framesSurvived = 60, garbageLinesSent = 0, health = 100, boost = createBoost(1, 1)},
    {name = "Pressed nothing", framesSurvived = 60, garbageLinesSent = 0, boost = createBoost(1, 1), input = KeyDataEncoding.idle},
  }, {1, 2, 3, 4}))
  local won, wentOut = results.players[1], results.players[2]
  assertEqual(results.hasBoosts, true, "Boosts")
  assertEqual(won.garbageLinesPerMinute, 24, "Lines per minute without the boost")
  assertEqual(won.boostLinesPerMinute, 6, "Lines per minute the boost added")
  assertEqual(wentOut.garbageLinesPerMinute, 120, "Lines per minute of attacks that send the usual")
  assertEqual(wentOut.boostLinesPerMinute, 0, "Lines per minute added to them")
  assertEqual(math.round(results.averageFramesSurvived), math.round(math.sqrt(2 * FRAMES_PER_MINUTE * 0.5 * FRAMES_PER_MINUTE)), "Average time")
  assertEqual(math.round(results.averageLinesPerMinute), math.round(math.sqrt(30 * 120)), "Average lines per minute")
end

---@param place integer
---@param boost Boost?
---@return PlayerResult
local function createResult(place, boost)
  local healthLeft
  if place == 1 then
    healthLeft = 3000
  end
  return {name = "WWWWWWWWWWWWWWWW", publicId = place, isOwn = place == 3, place = place, framesSurvived = 60 * FRAMES_PER_MINUTE / place,
          healthLeft = healthLeft, garbageLinesPerMinute = 200 - 10 * place, boostLinesPerMinute = 100, boost = boost}
end

---@param playerCount integer
---@param hasBoosts boolean
---@return MatchResults
local function createResults(playerCount, hasBoosts)
  local results = {players = {}, hasBoosts = hasBoosts}
  local boost
  if hasBoosts then
    boost = createBoost(1, 1.4)
    results.averageFramesSurvived, results.averageLinesPerMinute = 20 * FRAMES_PER_MINUTE, 150
  end
  for i = 1, playerCount do
    results.players[i] = createResult(i, boost)
  end
  return results
end

---@param resultsTable MatchResultsTable
local function layOutTable(resultsTable)
  local screen = TestScreen.put(resultsTable, 1080, 580)
  screen:update(1)
  screen:layOut()
end

local function testTheTableFitsAFullRoomInEveryLanguage()
  local language = Localization:getCurrentLanguageCode()
  for _, code in ipairs(Localization.codes) do
    GAME:setLanguage(code)
    for _, hasBoosts in ipairs({true, false}) do
      local resultsTable = MatchResultsTable({results = createResults(20, hasBoosts), title = loc("ffa_waiting_for_players"), width = 1080, mostHeight = 580})
      resultsTable:setNextBoosts({createBoost(1.4, 1), createBoost(1 / 1.4, 1.96)})
      layOutTable(resultsTable)
      for _, row in ipairs(resultsTable.rows) do
        assert(row.layoutRect.height >= 24, "a row is only " .. row.layoutRect.height .. " high")
      end
      MatchDrawingTestingUtils.checkTextsFit(resultsTable, "in " .. code)
      assert(resultsTable.layoutRect.height <= 580, "the table is " .. resultsTable.layoutRect.height .. " high")
      resultsTable:draw()
    end
  end
  GAME:setLanguage(language)
end

local function testTheTableIsOnlyAsHighAsItsRowsNeed()
  local resultsTable = MatchResultsTable({results = createResults(1, true), title = "Next match in 9 s", width = 1080, mostHeight = 580})
  layOutTable(resultsTable)
  assert(resultsTable.layoutRect.height < 150, "a table of one row is " .. resultsTable.layoutRect.height .. " high")
end

-- The names of the columns are laid out apart from the rows
local function testTheColumnsAreUnderTheirNames()
  for _, hasBoosts in ipairs({true, false}) do
    local resultsTable = MatchResultsTable({results = createResults(6, hasBoosts), title = "Next match in 9 s", width = 1080, mostHeight = 580})
    layOutTable(resultsTable)
    local row, columnNames = resultsTable.rows[1], resultsTable.children[2]
    local xOfNames = {}
    for _, name in ipairs(columnNames.children) do
      xOfNames[name.text] = name.layoutRect.x
    end
    local garbageBar = row.bars[#row.bars]
    assertEqual(garbageBar.layoutRect.x, xOfNames.results_garbage_per_minute, "Left end of the garbage bars")
    if hasBoosts then
      assertEqual(row.bars[1].layoutRect.x, xOfNames.results_time_survived, "Left end of the time bars")
      assertEqual(assert(row.nextAttacks).parent.layoutRect.x, xOfNames.results_next_attacks, "Left end of the changes")
    end
  end
end

-- A phone beside its player's column has no room for every column and row, so the least important ones are left out
local function testASmallTableShowsWhatMattersMost()
  for _, size in ipairs({{480, 260}, {310, 200}, {296, 150}}) do
    local results = createResults(20, true)
    results.players[20].isOwn = true
    local resultsTable = MatchResultsTable({results = results, title = loc("ffa_waiting_for_players"), width = size[1], mostHeight = size[2]})
    resultsTable:setNextBoosts({createBoost(1.4, 1)})
    TestScreen.put(resultsTable, size[1], size[2]):layOut()
    local rows = resultsTable.rows
    assert(rows[1].layoutRect.height >= 24, "a row is only " .. rows[1].layoutRect.height .. " high")
    assert(#rows < 20 and rows[1].result == results.players[1], "the winner isn't shown first among " .. #rows .. " rows")
    assertEqual(rows[#rows].result, results.players[20], "The last row, which is this client's player")
    MatchDrawingTestingUtils.checkTextsFit(resultsTable, "at a width of " .. size[1])
  end
end

local function testTheTableShowsWhatTheMatchChangedAboutBoosts()
  local resultsTable = MatchResultsTable({results = createResults(3, true), title = "Next match in 9 s", width = 1080, mostHeight = 580})
  local health, attacks = assert(resultsTable.rows[1].nextHealth), assert(resultsTable.rows[1].nextAttacks)
  local unchangedHealth = assert(resultsTable.rows[2].nextHealth)
  assertEqual(health.label.shownText, "–", "Change before the server told it")
  resultsTable:setNextBoosts({createBoost(1.4, 1), createBoost(1, 1.4)})
  assertEqual(health.label.shownText, "40%", "Change of the health")
  assertEqual(health.arrow.pointsUp, true, "Arrow of the health")
  assertEqual(health.children[1], health.arrow, "What the change starts with")
  assertEqual(attacks.label.shownText, "29%", "Change of the attacks")
  assertEqual(attacks.arrow.pointsUp, false, "Arrow of the attacks")
  assertEqual(unchangedHealth.label.shownText, "–", "Change of who did like the average")
  assertEqual(unchangedHealth.arrow.parent, nil, "Arrow of who did like the average")

  resultsTable:setNextBoosts({createBoost(1, 1.4)})
  assertEqual(health.label.shownText, "–", "Change taken back")
end

testResultsAreInTheOrderOfThePlaces()
testResultsShowWhatBoostsAreMeasuredAgainst()
testTheTableFitsAFullRoomInEveryLanguage()
testTheTableIsOnlyAsHighAsItsRowsNeed()
testTheColumnsAreUnderTheirNames()
testASmallTableShowsWhatMattersMost()
testTheTableShowsWhatTheMatchChangedAboutBoosts()
