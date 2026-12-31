local ReplayLibrary = require("client.src.ReplayLibrary")
local ReplayEntry = require("client.src.ReplayEntry")
local ReplayFilter = require("client.src.ReplayFilter")
local ReplaySearch = require("client.src.ReplaySearch")
local DateFormat = require("client.src.DateFormat")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")
local LevelPresets = require("common.data.LevelPresets")
local consts = require("common.engine.consts")
local Match = require("common.engine.Match")
local TestUtils = require("common.tests.TestUtils")
local json = require("common.lib.dkjson")
local logger = require("common.lib.logger")
local Time = require("common.lib.Time")

local assertEqual = TestUtils.assertEqual

local BASE = "__ReplayLibraryTests"
local LOAD_TIMEOUT_SECONDS = 5
local FIXTURES = "common/tests/engine/replays/"
local SECONDS_PER_DAY = 86400

local LATE_DECEMBER_14_UTC = os.time({year = 2026, month = 12, day = 14, hour = 23, min = 30, sec = 0})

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

-- Returns the data of a versus replay of Alice beating Bob in a minute, as the game saves one, with the metadata changed by the
-- changes
---@param changes table?
---@return table
local function makeVersusReplayData(changes)
  local mode = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)
  local match = Match(GeneratorSource(1, false), mode.matchRules)
  match:createStackWithSettings(LevelPresets.getModern(8), false, "controller")
  match:createStackWithSettings(LevelPresets.getModern(10), false, "controller")
  local replay = json.decode(json.encode(match:createNewReplay()))
  replay.stacks[1].inputs = "A600"
  replay.stacks[2].inputs = "A600"
  local metadata = replay.metadata
  metadata.gameModeName = "VS"
  metadata.timestamp = LATE_DECEMBER_14_UTC
  metadata.stacks = {
    {stackIndex = 1, name = "Alice", publicId = 11, level = 8, characterId = "lip", wins = 2,
     analytics = {swap_count = 50, move_count = 70, sent_garbage_lines = 30, score = 0}},
    {stackIndex = 2, name = "Bob", publicId = 22, level = 10, characterId = "windy", wins = 1,
     analytics = {swap_count = 20, move_count = 40, sent_garbage_lines = 6, score = 0}},
  }
  metadata.winnerIndex = 1
  metadata.ranked = true
  metadata.duration = 3600
  metadata.stageId = "flower"
  for key, value in pairs(changes or {}) do
    metadata[key] = value
  end
  return replay
end

-- Returns the data of an endless replay of Alice at the time, lasting the seconds
---@param timestamp integer
---@param seconds integer
---@return table
local function makeEndlessReplayData(timestamp, seconds)
  local data = makeVersusReplayData({gameModeName = "endless", timestamp = timestamp, duration = seconds * 60, ranked = false,
                                     stacks = {{stackIndex = 1, name = "Alice", level = 5,
                                                analytics = {swap_count = 10, move_count = 10, score = 900}}}})
  data.metadata.winnerIndex = nil
  return data
end

-- Writes a replays folder holding the files, by their paths under it, in place of any the last test left
---@param files table<string, string> each file's contents by its path under the replays folder
local function writeReplays(files)
  removeReplays()
  for path, contents in pairs(files) do
    love.filesystem.createDirectory((BASE .. "/" .. path):match("(.*)/"))
    assert(love.filesystem.write(BASE .. "/" .. path, contents))
  end
end

-- Updates the started library until it has read every replay asked for
---@param library ReplayLibrary
local function waitForReading(library)
  local startTime = love.timer.getTime()
  library:update()
  while library:isReading() do
    assert(love.timer.getTime() - startTime < LOAD_TIMEOUT_SECONDS, "the library reads within " .. LOAD_TIMEOUT_SECONDS .. "s")
    love.timer.sleep(0.005)
    library:update()
  end
end

-- Returns a library of the test's replays folder, as the player Alice, once it has read every replay, its thread stopped
---@return ReplayLibrary
local function loadLibrary()
  local library = ReplayLibrary(BASE, "Alice")
  library:start()
  library:walk(BASE)
  waitForReading(library)
  library:stop()
  return library
end

-- Returns the names of the entries' files, in order, joined by commas
---@param entries ReplayEntry[]
---@return string
local function namesOf(entries)
  local names = {}
  for i, entry in ipairs(entries) do
    names[i] = entry:getFileName()
  end
  return table.concat(names, ",")
end

-- Returns the library's replays read so far that match every part of the filter, oldest first
---@param library ReplayLibrary
---@param parts ReplayFilterParts
---@return ReplayEntry[]
local function find(library, parts)
  local search = ReplaySearch(library, ReplayFilter(parts))
  search:continueSearching()
  return search:getSortedEntries()
end

---@param library ReplayLibrary
---@param path string under the test's replays folder
---@return ReplayEntry
local function entryAt(library, path)
  return assert(library:getEntry(BASE .. "/" .. path), "no entry for " .. path)
end

-- A replay's entry holds what its file says: versions, mode, players, results, stage, length and the time it was saved
local function testAnEntryHoldsWhatItsFileSays()
  local data = makeVersusReplayData()
  writeReplays({["v050/2026/12/14/match.json"] = json.encode(data)})
  local entry = entryAt(loadLibrary(), "v050/2026/12/14/match.json")
  assertEqual(entry:getProblem(), nil, "A readable replay's problem")
  assertEqual(entry:getFolder(), BASE .. "/v050/2026/12/14", "The folder")
  assertEqual(entry:getFileName(), "match.json", "The file's name")
  assertEqual(entry:getMode(), "VS", "The mode")
  assertEqual(entry:getTimestamp(), LATE_DECEMBER_14_UTC, "The time as saved")
  assertEqual(entry:isRanked(), true, "Ranked")
  assertEqual(entry:getDurationFrames(), 3600, "The length in frames")
  assertEqual(entry:getStageId(), "flower", "The stage")
  assertEqual(entry:getPlayerCount(), 2, "The players")
  assertEqual(entry:getPlayerName(1), "Alice", "The first player's name")
  assertEqual(entry:getPlayerPublicId(2), 22, "The second player's public id")
  assertEqual(entry:getPlayerLevel(2), 10, "The second player's level")
  assertEqual(entry:getPlayerCharacterId(1), "lip", "The first player's character")
  assertEqual(entry:getPlayerWins(1), 2, "The first player's wins")
  assert(entry:isPlayerWinner(1) and not entry:isPlayerWinner(2), "Alice won")
  assertEqual(entry:getPlayerActionsPerMinute(1), 120, "Alice's swaps and moves a minute")
  assertEqual(entry:getPlayerGarbagePerMinute(2), 6, "Bob's garbage lines a minute")
  assert(entry:canBeViewed(), "a replay of this version can be watched")
  removeReplays()
  logger.trace("passed test testAnEntryHoldsWhatItsFileSays")
end

local function testEveryPlayerOfTheWinningTeamIsAWinner()
  local data = makeVersusReplayData({winnerIndex = 2})
  data.rules.teams = {{1}, {2, 3}}
  data.stacks[3] = deepcpy(data.stacks[2])
  data.metadata.stacks[3] = {stackIndex = 3, name = "Cleo", publicId = 33, level = 10, characterId = "windy", wins = 1}
  writeReplays({["v050/2026/12/14/match.json"] = json.encode(data)})
  local entry = entryAt(loadLibrary(), "v050/2026/12/14/match.json")
  assert(not entry:isPlayerWinner(1) and entry:isPlayerWinner(2) and entry:isPlayerWinner(3))
  removeReplays()
  logger.trace("passed test testEveryPlayerOfTheWinningTeamIsAWinner")
end

local ENTRY_GETTERS = {"getProblem", "getMode", "getTimestamp", "isRanked", "getDurationFrames",
                       "getStageId", "canBeViewed", "getPlayerCount"}
local PLAYER_GETTERS = {"getPlayerName", "getPlayerPublicId", "getPlayerCharacterId", "getPlayerLevel", "getPlayerDifficulty",
                        "getPlayerStartingSpeed", "getPlayerWins", "getPlayerScore", "getPlayerActionsPerMinute",
                        "getPlayerGarbagePerMinute", "isPlayerWinner"}

-- Checks every value the entry holds against the ones expected, by their getters, nil for a getter not named
---@param entry ReplayEntry
---@param expected table<string, any>
---@param expectedPlayers table<string, any>[]
---@param name string what the entry is of, for a failure's message
local function assertEntry(entry, expected, expectedPlayers, name)
  for _, getter in ipairs(ENTRY_GETTERS) do
    assertEqual(entry[getter](entry), expected[getter], name .. ": " .. getter)
  end
  for i, expectedPlayer in ipairs(expectedPlayers) do
    for _, getter in ipairs(PLAYER_GETTERS) do
      assertEqual(entry[getter](entry, i), expectedPlayer[getter], name .. ": " .. getter .. " of player " .. i)
    end
  end
end

-- Returns the data of a fixture of the replay tests
---@param name string
---@return table
local function readFixture(name)
  local contents = love.filesystem.read(FIXTURES .. name) --[[@as string]]
  return json.decode(contents) --[[@as table]]
end

-- Replays saved in the older formats are read through the same upgrade that plays them back, each value as its format keeps it
local function testEachOlderFormatIsReadInFull()
  local version2 = readFixture("rollbackFromDeath.json")
  version2.ranked = true
  version2.gameMode = {stackInteraction = GameModes.StackInteractions.VERSUS, winConditions = {1}, gameOverConditions = {1},
                       doCountdown = true}
  version2.players[2] = json.decode(json.encode(version2.players[1]))
  version2.players[1].wins = 4
  version2.players[1].publicId = 11
  version2.players[2].name = "Bob"
  writeReplays({
    ["legacyVersus.json"] = love.filesystem.read(FIXTURES
      .. "v046-2023-02-26-02-44-49-Endaris-L10-vs-z26PingMeDiscord-L10-Casual-P1wins.json"),
    ["legacyEndless.json"] = love.filesystem.read(FIXTURES .. "v047-2023-02-13-02-07-36-Spd3-Dif1-endless.json"),
    ["legacyWithoutStats.json"] = love.filesystem.read(FIXTURES .. "v046-2022-06-04-19-06-21-Hekato-L8-vs-CoreyBLD-L8-Casual-draw.txt"),
    ["version2.json"] = json.encode(version2),
    ["version2VsSelf.json"] = love.filesystem.read(FIXTURES .. "rollbackFromDeath.json"),
  })
  local library = loadLibrary()
  assertEntry(entryAt(library, "legacyVersus.json"), {
    getMode = "VS", isRanked = false, getDurationFrames = 3394,
    getStageId = "endaris_umineko_victima_propiciatoria", canBeViewed = false, getPlayerCount = 2,
  }, {
    {getPlayerName = "Endaris", getPlayerCharacterId = "endaris_umineko_characters_beatrice_hd", getPlayerLevel = 10,
     getPlayerStartingSpeed = 32, getPlayerWins = 0, getPlayerScore = 1725, isPlayerWinner = false,
     getPlayerActionsPerMinute = (86 + 206) / (3394 / 3600), getPlayerGarbagePerMinute = 15.5 / (3394 / 3600)},
    {getPlayerName = "z26PingMeDiscord", getPlayerCharacterId = "ppl_geodude", getPlayerLevel = 10, getPlayerStartingSpeed = 32,
     getPlayerWins = 1, getPlayerScore = 4096, isPlayerWinner = true,
     getPlayerActionsPerMinute = (114 + 232) / (3394 / 3600), getPlayerGarbagePerMinute = 23 / (3394 / 3600)},
  }, "A format 1 versus replay")
  assertEntry(entryAt(library, "legacyEndless.json"), {
    getMode = "endless", isRanked = false, getDurationFrames = 4347,
    getStageId = "GianaGSTD03", canBeViewed = false, getPlayerCount = 1,
  }, {
    {getPlayerName = "Player 1", getPlayerDifficulty = 1, getPlayerStartingSpeed = 1, getPlayerWins = 0, getPlayerScore = 486,
     isPlayerWinner = false, getPlayerActionsPerMinute = 0, getPlayerGarbagePerMinute = 3.5 / (4347 / 3600)},
  }, "A format 1 endless replay")
  assertEntry(entryAt(library, "legacyWithoutStats.json"), {
    getMode = "VS", isRanked = false, getDurationFrames = 10244,
    getStageId = consts.RANDOM_STAGE_SPECIAL_VALUE, canBeViewed = false, getPlayerCount = 2,
  }, {
    {getPlayerName = "Hekato", getPlayerCharacterId = "pa_characters_Feena", getPlayerLevel = 8, getPlayerStartingSpeed = 29,
     getPlayerWins = 0, isPlayerWinner = false},
    {getPlayerName = "CoreyBLD", getPlayerCharacterId = "fzgx_john_tanaka", getPlayerLevel = 8, getPlayerStartingSpeed = 29,
     getPlayerWins = 0, isPlayerWinner = false},
  }, "A format 1 replay from before stats were saved")
  assertEntry(entryAt(library, "version2.json"), {
    getMode = "VS", getTimestamp = 1729688249, isRanked = true,
    getDurationFrames = 653, getStageId = "endaris_umineko_dir", canBeViewed = false, getPlayerCount = 2,
  }, {
    {getPlayerName = "Shogundaris", getPlayerPublicId = 11, getPlayerCharacterId = "Kurtupo_AprilFools_2021_Character1",
     getPlayerLevel = 10, getPlayerStartingSpeed = 32, getPlayerWins = 4, getPlayerScore = 65, isPlayerWinner = true,
     getPlayerActionsPerMinute = 38 / (653 / 3600), getPlayerGarbagePerMinute = 0.5 / (653 / 3600)},
    {getPlayerName = "Bob", getPlayerCharacterId = "Kurtupo_AprilFools_2021_Character1", getPlayerLevel = 10,
     getPlayerStartingSpeed = 32, getPlayerWins = 0, getPlayerScore = 65, isPlayerWinner = false,
     getPlayerActionsPerMinute = 38 / (653 / 3600), getPlayerGarbagePerMinute = 0.5 / (653 / 3600)},
  }, "A format 2 versus replay")
  assertEqual(entryAt(library, "version2VsSelf.json"):getMode(), "vsSelf", "A format 2 replay's mode, worked out from its rules")
  removeReplays()
  logger.trace("passed test testEachOlderFormatIsReadInFull")
end

-- A replay of an engine too old to be watched isn't checked before it is listed, so a file holding something odd is listed as one that
-- can't be read and the other replays are read all the same; a time, length or name of the wrong type is left out
local function testAnOddFileDoesntStopTheReading()
  local odd = makeVersusReplayData()
  odd.engineVersion = "040"
  odd.stacks[1].levelData = true
  local wrongTypes = makeVersusReplayData({timestamp = "yesterday", duration = {}, gameModeName = 5, stageId = 7})
  wrongTypes.metadata.stacks[1].name = {}
  wrongTypes.metadata.stacks[1].challengeModeDifficulty = {}
  wrongTypes.metadata.stacks[1].characterId = 5
  writeReplays({["1.json"] = json.encode(makeVersusReplayData()), ["2.json"] = json.encode(odd),
                ["3.json"] = json.encode(wrongTypes)})
  local library = loadLibrary()
  assertEqual(library:getEntryCount(), 3, "The files read")
  assert(entryAt(library, "2.json"):getProblem(), "the odd file can't be read")
  local entry = entryAt(library, "3.json")
  assertEqual(entry:getProblem(), nil, "A replay with values of the wrong type")
  assertEqual(entry:getTimestamp(), nil, "A time that isn't a number")
  assertEqual(entry:getDurationFrames(), 600, "A length that isn't a number, counted from the inputs")
  assertEqual(entry:getMode(), "VS", "A mode that isn't a name")
  assertEqual(entry:getStageId(), nil, "A stage that isn't a name")
  assertEqual(entry:getPlayerName(1), nil, "A name that isn't text")
  assertEqual(entry:getPlayerChallengeDifficulty(1), nil, "A difficulty that isn't a number")
  assertEqual(entry:getPlayerCharacterId(1), nil, "A character that isn't a name")
  removeReplays()
  logger.trace("passed test testAnOddFileDoesntStopTheReading")
end

-- An entry passed through a channel, as the thread sends it, is restored with every field, the ones it doesn't have included
local function testAnEntryThroughAChannelIsRestored()
  local data = makeVersusReplayData({ranked = false})
  data.metadata.stageId = nil
  local replay = assert(ReplayEntry.readReplay(data))
  local channel = love.thread.newChannel()
  channel:push({entries = {ReplayEntry.createFromReplay("a folder/b.json", replay)}})
  local copy = ReplayEntry.restore(channel:pop().entries[1])
  assertEqual(copy:getPath(), "a folder/b.json", "The path")
  assertEqual(copy:getPlayerName(2), "Bob", "The second player's name")
  assertEqual(copy:getStageId(), nil, "A stage the replay doesn't keep")
  assertEqual(copy:isRanked(), false, "Casual")
  assertEqual(copy:getTimestamp(), LATE_DECEMBER_14_UTC, "The time")
  assertEqual(copy:getPlayerActionsPerMinute(1), 120, "The actions")
  logger.trace("passed test testAnEntryThroughAChannelIsRestored")
end

-- A walk reads a folder's files, newest name first, then its folders, the last name first, so the game's dated folders go newest
-- first
local function testTheNewestReplaysComeFirst()
  local replay = json.encode(makeVersusReplayData())
  writeReplays({
    ["v049/2025/01/01/v049-2025-01-01-old.json"] = replay,
    ["v050/2026/11/30/v050-2026-11-30-a.json"] = replay,
    ["v050/2026/12/01/v050-2026-12-01-08.json"] = replay,
    ["v050/2026/12/01/v050-2026-12-01-20.json"] = replay,
    ["loose.json"] = replay,
    ["myFolder/kept.json"] = replay,
  })
  assertEqual(namesOf(loadLibrary().entries),
              "loose.json,v050-2026-12-01-20.json,v050-2026-12-01-08.json,v050-2026-11-30-a.json,v049-2025-01-01-old.json,kept.json",
              "The order the entries come in")
  removeReplays()
  logger.trace("passed test testTheNewestReplaysComeFirst")
end

-- A replay that doesn't say how long it lasted, as the server's and the older formats don't, lasted as long as its longest
-- player's inputs, compressed or not
local function testALengthNotSavedIsCountedFromTheInputs()
  local data = makeVersusReplayData()
  data.metadata.duration = nil
  data.stacks[1].inputs = "A10(BB)C5"
  data.stacks[2].inputs = "AAAABBBBBBBBBBBBBBBB"
  local replay = assert(ReplayEntry.readReplay(data))
  assertEqual(ReplayEntry.createFromReplay(BASE .. "/a.json", replay):getDurationFrames(), 20,
              "The longest inputs, those not compressed")
  data.stacks[2].inputs = "A3"
  replay = assert(ReplayEntry.readReplay(data))
  assertEqual(ReplayEntry.createFromReplay(BASE .. "/a.json", replay):getDurationFrames(), 17,
              "The longest inputs, compressed")
  logger.trace("passed test testALengthNotSavedIsCountedFromTheInputs")
end

-- A touch input is a character of two bytes, which counts once, compressed or not, in the first format too
local function testALengthNotSavedCountsTouchInputsOnce()
  local data = makeVersusReplayData()
  data.metadata.duration = nil
  data.stacks[1].inputs = "Ā600"
  data.stacks[2].inputs = ""
  assertEqual(ReplayEntry.createFromData(BASE .. "/a.json", data):getDurationFrames(), 600, "A touch held for 600 frames, compressed")
  data.stacks[1].inputs = string.rep("Ā", 600)
  assertEqual(ReplayEntry.createFromData(BASE .. "/a.json", data):getDurationFrames(), 600, "One not compressed")
  local legacy = readFixture("v047-2023-02-13-02-07-36-Spd3-Dif1-endless.json")
  legacy.endless.duration = nil
  legacy.endless.in_buf = "Ā600"
  assertEqual(ReplayEntry.createFromData(BASE .. "/a.json", legacy):getDurationFrames(), 600, "One of the first format")
  logger.trace("passed test testALengthNotSavedCountsTouchInputsOnce")
end

-- A time no date can be made of is left out, as one that isn't a number is, so the library still lists the replay
local function testATimeWithoutADateIsLeftOut()
  local library = ReplayLibrary(BASE, "Alice")
  for i, timestamp in ipairs({1e18, -1e18, "nan"}) do
    local entry = ReplayEntry.createFromData(BASE .. "/" .. i .. ".json", makeVersusReplayData({timestamp = timestamp}))
    library:addEntry(entry)
    assertEqual(entry:getProblem(), nil, "The problem of a replay at " .. timestamp)
    assertEqual(entry:getTimestamp(), nil, "Its time")
  end
  assertEqual(library:getEntryCount(), 3, "The replays listed")
  logger.trace("passed test testATimeWithoutADateIsLeftOut")
end

-- In a time zone half an hour off, as India's, midnight falls inside an hour in UTC, so files named in one can be of two days
local function testAFilesDayTurnsInsideAnHourInAHalfHourTimeZone()
  local toLocalDate = DateFormat.toLocalDate
  ---@diagnostic disable-next-line: duplicate-set-field
  DateFormat.toLocalDate = function(timestamp)
    return Time.getDate("*t", timestamp + 5.5 * 3600)
  end
  local before = ReplayLibrary.getFileDayKey("v049-2019-07-03-18-05-00-vs.json")
  local after = ReplayLibrary.getFileDayKey("v049-2019-07-03-18-40-00-vs.json")
  DateFormat.toLocalDate = toLocalDate
  assertEqual(before, 20190703, "The day of 23:35")
  assertEqual(after, 20190704, "The day of 00:10")
  logger.trace("passed test testAFilesDayTurnsInsideAnHourInAHalfHourTimeZone")
end

-- A replay's similar ones are against the same opponents in each mode played by two
local function testSimilarToATwoPlayerTimeAttackIsAgainstTheSameOpponent()
  local entry = ReplayEntry.createFromData(BASE .. "/a.json", makeVersusReplayData({gameModeName = "2p_timeattack"}))
  local filter = ReplayFilter.createSimilar(entry, "Alice")
  assertEqual(filter.mode, "2p_timeattack", "The mode")
  assertEqual(#(filter.players or {}), 1, "The players")
  assertEqual(filter.players[1].name, "Bob", "The opponent")
  logger.trace("passed test testSimilarToATwoPlayerTimeAttackIsAgainstTheSameOpponent")
end

-- A list that grows between reads of it stays oldest first: the replays added since are merged in among the ones sorted before
local function testAGrowingListStaysOldestFirst()
  local library = ReplayLibrary(BASE, "Alice")
  local function add(name, minutes)
    local replay = assert(ReplayEntry.readReplay(makeEndlessReplayData(LATE_DECEMBER_14_UTC + minutes * 60, 30)))
    library:addEntry(ReplayEntry.createFromReplay(BASE .. "/" .. name, replay))
  end
  local list = library:getFolder(BASE)
  add("e.json", 50)
  add("c.json", 30)
  assertEqual(namesOf(list:getSortedEntries()), "c.json,e.json", "The first replays added")
  add("d.json", 40)
  add("a.json", 10)
  add("f.json", 60)
  add("b.json", 20)
  assertEqual(namesOf(list:getSortedEntries()), "a.json,b.json,c.json,d.json,e.json,f.json",
              "The replays added since, merged in")
  assertEqual(namesOf(list:getSortedEntries()), "a.json,b.json,c.json,d.json,e.json,f.json", "Read again")
  logger.trace("passed test testAGrowingListStaysOldestFirst")
end

-- A search given no time checks a part of the replays each update, oldest first, and then those read since
local function testASearchOutOfTimeGoesOnNextUpdate()
  local library = ReplayLibrary(BASE, "Alice")
  local function add(index)
    local replay = assert(ReplayEntry.readReplay(makeEndlessReplayData(LATE_DECEMBER_14_UTC + index * 60, 30)))
    library:addEntry(ReplayEntry.createFromReplay(BASE .. "/" .. index .. ".json", replay))
  end
  for index = 600, 1, -1 do
    add(index)
  end
  local search = ReplaySearch(library, ReplayFilter({}))
  search:continueSearching(0)
  local found = search:getSortedEntries()
  assert(#found > 0 and #found < 600, "A part is checked, " .. #found .. " found")
  assertEqual(found[1]:getPath(), BASE .. "/1.json", "Starting from the oldest")
  assert(not search:isCaughtUp(), "The search isn't caught up")
  add(0)
  while not search:isCaughtUp() do
    search:continueSearching(0)
  end
  found = search:getSortedEntries()
  assertEqual(#found, 601, "Every replay found")
  assertEqual(found[1]:getPath(), BASE .. "/0.json", "The one read since merged in first")
  assertEqual(found[601]:getPath(), BASE .. "/600.json", "The newest last")
  logger.trace("passed test testASearchOutOfTimeGoesOnNextUpdate")
end

-- A folder asked for is read before the rest of a walk, and reading a folder reads only the replays right in it, which its list
-- holds oldest first; an unreadable file is in its folder's list, which find leaves out
local function testAFolderAskedForIsReadFirst()
  writeReplays({
    ["v050/a/1.json"] = json.encode(makeVersusReplayData()),
    ["v050/a/2.json"] = json.encode(makeVersusReplayData({timestamp = LATE_DECEMBER_14_UTC + 60})),
    ["v050/b.json"] = json.encode(makeVersusReplayData()),
    ["v049/3.json"] = json.encode(makeVersusReplayData()),
    ["v049/broken.json"] = "not json",
    ["v049/notes.txt"] = "not a replay",
  })
  local library = ReplayLibrary(BASE, "Alice")
  library:readFolder(BASE .. "/v050/a")
  library:start()
  waitForReading(library)
  assertEqual(namesOf(library.entries), "2.json,1.json", "The replays read, the folder's only")
  assertEqual(namesOf(library:getFolder(BASE .. "/v050/a"):getSortedEntries()), "1.json,2.json",
              "The folder's replays, oldest first")
  assertEqual(#library:getFolder(BASE .. "/v050").entries, 0, "The replays right in a folder not read")
  library:walk(BASE)
  library:readFolder(BASE .. "/v049")
  waitForReading(library)
  library:stop()
  assertEqual(library.entries[3]:getFolder(), BASE .. "/v049", "The folder asked for is read before the walk's other replays")
  assertEqual(#library.entries, 5, "Every replay file once walked, the text file left out")
  assert(entryAt(library, "v049/broken.json"):getProblem(), "an unreadable file has a problem")
  assertEqual(#find(library, {}), 4, "find leaves unreadable files out")
  assertEqual(#find(library, {folder = BASE .. "/v050"}), 3, "find by folder, its folders included")
  removeReplays()
  logger.trace("passed test testAFolderAskedForIsReadFirst")
end

-- A folder walked says so once every replay in it is read, and so do its folders; another folder doesn't
local function testAWalkedFolderSaysSo()
  writeReplays({["v050/a/1.json"] = json.encode(makeVersusReplayData()), ["v049/2.json"] = json.encode(makeVersusReplayData())})
  local library = ReplayLibrary(BASE, "Alice")
  library:start()
  library:walk(BASE .. "/v050")
  assertEqual(library:isWalked(BASE .. "/v050"), false, "A folder before it is walked")
  waitForReading(library)
  library:stop()
  assertEqual(library:isWalked(BASE .. "/v050"), true, "The folder walked")
  assertEqual(library:isWalked(BASE .. "/v050/a"), true, "A folder in it")
  assertEqual(library:isWalked(BASE .. "/v049"), false, "Another folder")
  assertEqual(library:isWalked(BASE), false, "The folder above it")
  removeReplays()
  logger.trace("passed test testAWalkedFolderSaysSo")
end

-- A search finds the replays matching its filter, then on each update only among the ones read since
local function testASearchFindsAmongTheReplaysReadSince()
  writeReplays({["a/1.json"] = json.encode(makeVersusReplayData()), ["b/2.json"] = json.encode(makeVersusReplayData()),
                ["b/3.json"] = json.encode(makeEndlessReplayData(LATE_DECEMBER_14_UTC, 30))})
  local library = ReplayLibrary(BASE, "Alice")
  library:readFolder(BASE .. "/a")
  library:start()
  waitForReading(library)
  local search = ReplaySearch(library, ReplayFilter({mode = "VS"}))
  search:continueSearching()
  assertEqual(namesOf(search.entries), "1.json", "The matches among the first folder's replays")
  library:readFolder(BASE .. "/b")
  waitForReading(library)
  library:stop()
  search:continueSearching()
  assertEqual(namesOf(search:getSortedEntries()), "1.json,2.json", "The matches once the other folder is read")
  assertEqual(search.checkedCount, 3, "Every replay checked")
  removeReplays()
  logger.trace("passed test testASearchFindsAmongTheReplaysReadSince")
end

-- find picks the replays matching every part of the filter, oldest first, judging the actions and garbage by the player playing
-- the game when they played
local function testFindMatchesEveryPartOfTheFilter()
  local day = LATE_DECEMBER_14_UTC
  local carolPlayers = {{stackIndex = 1, name = "Alice", analytics = {swap_count = 300, move_count = 0, sent_garbage_lines = 90}},
                        {stackIndex = 2, name = "Carol", analytics = {swap_count = 0, move_count = 0}}}
  writeReplays({
    ["v050/bob.json"] = json.encode(makeVersusReplayData({timestamp = day})),
    ["v050/carol.json"] = json.encode(makeVersusReplayData({timestamp = day - SECONDS_PER_DAY, stacks = carolPlayers})),
    ["v050/endless.json"] = json.encode(makeEndlessReplayData(day - 3 * SECONDS_PER_DAY, 600)),
  })
  local library = loadLibrary()
  assertEqual(namesOf(find(library, {})), "endless.json,carol.json,bob.json", "Every replay, oldest first")
  assertEqual(namesOf(find(library, {mode = "VS"})), "carol.json,bob.json", "By mode")
  assertEqual(namesOf(find(library, {players = {{name = "Bob", publicId = 22}}})), "bob.json", "By player")
  assertEqual(namesOf(find(library, {minLengthSeconds = 120})), "endless.json", "At least two minutes long")
  assertEqual(namesOf(find(library, {maxLengthSeconds = 60})), "carol.json,bob.json", "At most a minute long")
  assertEqual(namesOf(find(library, {minActionsPerMinute = 200})), "carol.json", "By Alice's actions a minute")
  assertEqual(namesOf(find(library, {maxActionsPerMinute = 100, mode = "VS"})), "", "Bob's actions don't count")
  assertEqual(namesOf(find(library, {minGarbagePerMinute = 50})), "carol.json", "By Alice's garbage a minute")
  local yesterday = DateFormat.toLocalDate(day - SECONDS_PER_DAY)
  local yesterdayKey = ReplayLibrary.getDayKey(yesterday.year, yesterday.month, yesterday.day)
  assertEqual(namesOf(find(library, {fromDay = yesterdayKey})), "carol.json,bob.json", "From a day on")
  assertEqual(namesOf(find(library, {toDay = yesterdayKey})), "endless.json,carol.json", "Up to a day")
  assertEqual(namesOf(find(library, {fromDay = yesterdayKey, toDay = yesterdayKey, mode = "VS"})), "carol.json", "Several parts")
  assertEqual(namesOf(find(library, {level = 5})), "endless.json", "By Alice's level")
  assertEqual(namesOf(find(library, {level = 10})), "", "Bob's level doesn't count")
  local all = ReplaySearch(library, ReplayFilter({}))
  all:continueSearching()
  assertEqual(#all.counts:getDayKeys(), 3, "The days replays were played on")
  assertEqual(all.counts.days[yesterdayKey], 1, "The replays played the day before")
  local versus = ReplaySearch(library, ReplayFilter({mode = "VS"}))
  versus:continueSearching()
  assertEqual(#versus.counts:getDayKeys(), 2, "The days a search's replays were played on")
  removeReplays()
  logger.trace("passed test testFindMatchesEveryPartOfTheFilter")
end

-- A player of a filter is either player of a game, found by their public id, or by name, in any case, when they have none; each
-- player of a filter must have played
local function testAFilterFindsItsPlayersByPublicIdInEitherSlot()
  local function playedBetween(first, firstId, second, secondId)
    return json.encode(makeVersusReplayData({stacks = {{stackIndex = 1, name = first, publicId = firstId},
                                                       {stackIndex = 2, name = second, publicId = secondId}}}))
  end
  writeReplays({
    ["v050/1.json"] = playedBetween("Alice", 11, "Bob", 22),
    ["v050/2.json"] = playedBetween("Bobby2", 22, "Carol", 33),
    ["v050/3.json"] = playedBetween("Dave", nil, "Alice", 11),
    ["v050/4.json"] = playedBetween("Bob", nil, "Erin", nil),
  })
  local library = loadLibrary()
  local bob, alice = {name = "Bob", publicId = 22}, {name = "Alice", publicId = 11}
  assertEqual(namesOf(find(library, {players = {bob}})), "1.json,2.json", "Bob by his id, under his other name too")
  assertEqual(namesOf(find(library, {players = {alice}})), "1.json,3.json", "The player in either slot")
  assertEqual(namesOf(find(library, {players = {{name = "dAVE"}}})), "3.json", "A player without an id by name, in any case")
  assertEqual(namesOf(find(library, {players = {alice, bob}})), "1.json", "Both players")
  assertEqual(namesOf(find(library, {players = {alice, {name = "Erin"}}})), "", "Both, which no game has")
  removeReplays()
  logger.trace("passed test testAFilterFindsItsPlayersByPublicIdInEitherSlot")
end

-- The newest replay the game saved is found by its folders' and file's names: the newest engine version, then the newest day
-- with a replay, then the newest file of that day's folders
local function testTheNewestSavedReplayIsFoundByItsNames()
  local replay = json.encode(makeVersusReplayData())
  writeReplays({
    ["v049/2026/12/05/Endless/v049-2026-12-05-10-00-00-Alice-endless.json"] = replay,
    ["v050/2026/11/02/Alice-vs-Bob/v050-2026-11-02-09-00-00-Alice-Bob.json"] = replay,
    ["v050/2026/11/02/Endless/v050-2026-11-02-10-00-00-Alice-endless.json"] = replay,
    ["v050/2026/11/02/Endless/my favorite.json"] = replay,
    ["v050/2026/11/01/Endless/v050-2026-11-01-23-00-00-Alice-endless.json"] = replay,
  })
  love.filesystem.createDirectory(BASE .. "/v050/2026/11/03/Endless")
  local library = ReplayLibrary(BASE, "Alice")
  assertEqual(library:findNewestSavedReplay(), BASE .. "/v050/2026/11/02/Endless/v050-2026-11-02-10-00-00-Alice-endless.json",
              "The newest replay of the newest version, past a day without one and a file whose name has no date")
  removeReplays()
  assertEqual(library:findNewestSavedReplay(), nil, "None without replays")
  logger.trace("passed test testTheNewestSavedReplayIsFoundByItsNames")
end

-- A player saved with the public id -1, as the game saves a local player or a computer, has no id, so such players are told apart
-- by their names
local function testAPublicIdOfMinusOneIsNoId()
  writeReplays({["v050/1.json"] = json.encode(makeVersusReplayData({stacks = {{stackIndex = 1, name = "CPU 1", publicId = -1},
                                                                              {stackIndex = 2, name = "Dan", publicId = -1}}}))})
  local library = loadLibrary()
  local all = ReplaySearch(library, ReplayFilter({}))
  all:continueSearching()
  local names = {}
  for i, player in ipairs(all.counts:findPlayers("")) do
    names[i] = player.name .. "#" .. tostring(player.publicId)
  end
  table.sort(names)
  assertEqual(table.concat(names, ","), "CPU 1#nil,Dan#nil", "Two players without an id")
  removeReplays()
  logger.trace("passed test testAPublicIdOfMinusOneIsNoId")
end

-- The players are found by the start of any name they played under or of a word in it, in any case, named by the name found they
-- played under most, the most played first; a name without an id is left out once a player with an id has it. The modes come the most
-- played first. A player without a name is left out.
local function testPlayersAndModesComeMostPlayedFirst()
  local function playedBetween(first, firstId, second, secondId)
    return json.encode(makeVersusReplayData({stacks = {{stackIndex = 1, name = first, publicId = firstId},
                                                       {stackIndex = 2, name = second, publicId = secondId}}}))
  end
  writeReplays({
    ["v050/1.json"] = playedBetween("Alice", 11, "Bob", 22),
    ["v050/2.json"] = playedBetween("Alice", 11, "Bob", 22),
    ["v050/3.json"] = playedBetween("Alice", 11, "Bobby2", 22),
    ["v050/4.json"] = playedBetween("Alice", 11, "Big Ben", nil),
    ["v050/5.json"] = playedBetween("Bob", nil, "Carol", 33),
    ["v050/6.json"] = json.encode(makeEndlessReplayData(LATE_DECEMBER_14_UTC, 30)),
    ["v050/7.json"] = playedBetween("", 44, "Carol", 33),
  })
  local library = loadLibrary()
  local all = ReplaySearch(library, ReplayFilter({}))
  all:continueSearching()
  local function describePlayers(counts, text)
    local described = {}
    for i, player in ipairs(counts:findPlayers(text)) do
      described[i] = player.name .. "#" .. tostring(player.publicId) .. "=" .. counts.players[player.key]
    end
    return table.concat(described, ",")
  end
  assertEqual(describePlayers(all.counts, "b"), "Bob#22=3,Big Ben#nil=1", "Names starting with b, the id's most played name")
  assertEqual(describePlayers(all.counts, "BOBBY"), "Bobby2#22=3", "A player by another name they played under, named so")
  assertEqual(describePlayers(all.counts, "BEN"), "Big Ben#nil=1", "A name with a word starting with ben")
  assertEqual(describePlayers(all.counts, ""), "Alice#11=4,Bob#22=3,Carol#33=2,Big Ben#nil=1", "Every player, but one without a name")
  assertEqual(table.concat(all.counts:getModes(), ","), "VS,endless", "The modes")
  local endless = ReplaySearch(library, ReplayFilter({mode = "endless"}))
  endless:continueSearching()
  assertEqual(describePlayers(endless.counts, ""), "", "Alice without an id, left out as she has one")
  assertEqual(table.concat(endless.counts:getModes(), ","), "endless", "The modes among a search's replays")
  removeReplays()
  logger.trace("passed test testPlayersAndModesComeMostPlayedFirst")
end

-- Reading counts the updates that added replays, and the times it started or finished
local function testReadingCountsItsChanges()
  writeReplays({["1.json"] = json.encode(makeVersusReplayData()), ["2.json"] = json.encode(makeVersusReplayData())})
  local library = ReplayLibrary(BASE)
  assertEqual(library:isReading(), false, "Reading before it starts")
  library:start()
  library:walk(BASE)
  local readingChangeCount = library.readingChangeCount
  waitForReading(library)
  library:stop()
  assertEqual(library:getEntryCount(), 2, "The replays read")
  assert(library.changeCount >= 1, "adding replays counts a change")
  assert(library.readingChangeCount > readingChangeCount, "finishing reading counts a change")
  removeReplays()
  logger.trace("passed test testReadingCountsItsChanges")
end

-- A missing replays folder loads nothing
local function testAMissingFolderLoadsNothing()
  removeReplays()
  local library = loadLibrary()
  assertEqual(#library.entries, 0, "The entries of a missing folder")
  removeReplays()
  logger.trace("passed test testAMissingFolderLoadsNothing")
end

-- A library made without a folder reads the game's replays folder
local function testALibraryWithoutAFolderReadsTheReplaysFolder()
  assertEqual(ReplayLibrary().basePath, "replays", "The folder of a library made without one")
  logger.trace("passed test testALibraryWithoutAFolderReadsTheReplaysFolder")
end

-- Stopping ends the reading, and nothing is added afterwards
local function testStoppingEndsTheReading()
  local files = {}
  for i = 1, 20 do
    files[i .. ".json"] = json.encode(makeVersusReplayData())
  end
  writeReplays(files)
  local library = ReplayLibrary(BASE)
  library:start()
  library:walk(BASE)
  library:stop()
  assertEqual(library:isReading(), false, "Reading once stopped")
  local count = #library.entries
  love.timer.sleep(0.1)
  library:update()
  assertEqual(#library.entries, count, "The entries after stopping")
  removeReplays()
  logger.trace("passed test testStoppingEndsTheReading")
end

-- readEntryNow reads one replay at once, for the one the browser opens on, and the thread doesn't add it again
local function testReadEntryNowReadsOneReplayAtOnce()
  writeReplays({["v050/a.json"] = json.encode(makeVersusReplayData()), ["v050/b.json"] = json.encode(makeVersusReplayData())})
  local library = ReplayLibrary(BASE)
  local entry = assert(library:readEntryNow(BASE .. "/v050/a.json"), "the replay is read")
  assertEqual(entry:getMode(), "VS", "The replay read at once")
  assertEqual(library:getEntry(BASE .. "/v050/a.json"), entry, "The library holds it")
  assertEqual(library:readEntryNow(BASE .. "/v050/missing.json"), nil, "A missing replay")
  library:start()
  library:walk(BASE)
  waitForReading(library)
  library:stop()
  assertEqual(#library.entries, 2, "The entries once read")
  assertEqual(library:getEntry(BASE .. "/v050/a.json"), entry, "The entry read at once stays")
  removeReplays()
  logger.trace("passed test testReadEntryNowReadsOneReplayAtOnce")
end

-- loadReplay reads an entry's whole replay, inputs included, which entries leave out
local function testLoadReplayReadsTheWholeReplay()
  writeReplays({["a.json"] = json.encode(makeVersusReplayData())})
  local replay = assert(ReplayLibrary.loadReplay(entryAt(loadLibrary(), "a.json")), "the replay loads")
  assertEqual(replay.stacks[1].inputs, "A600", "The replay's inputs")
  assertEqual(replay.metadata.stacks[2].name, "Bob", "The replay's players")
  removeReplays()
  logger.trace("passed test testLoadReplayReadsTheWholeReplay")
end

logger.info("running ReplayLibraryTests")
testAnEntryHoldsWhatItsFileSays()
testEveryPlayerOfTheWinningTeamIsAWinner()
testEachOlderFormatIsReadInFull()
testAnOddFileDoesntStopTheReading()
testAnEntryThroughAChannelIsRestored()
testTheNewestReplaysComeFirst()
testALengthNotSavedIsCountedFromTheInputs()
testALengthNotSavedCountsTouchInputsOnce()
testATimeWithoutADateIsLeftOut()
testAFilesDayTurnsInsideAnHourInAHalfHourTimeZone()
testSimilarToATwoPlayerTimeAttackIsAgainstTheSameOpponent()
testAGrowingListStaysOldestFirst()
testASearchOutOfTimeGoesOnNextUpdate()
testAFolderAskedForIsReadFirst()
testAWalkedFolderSaysSo()
testASearchFindsAmongTheReplaysReadSince()
testFindMatchesEveryPartOfTheFilter()
testAFilterFindsItsPlayersByPublicIdInEitherSlot()
testTheNewestSavedReplayIsFoundByItsNames()
testPlayersAndModesComeMostPlayedFirst()
testReadingCountsItsChanges()
testAMissingFolderLoadsNothing()
testALibraryWithoutAFolderReadsTheReplaysFolder()
testStoppingEndsTheReading()
testReadEntryNowReadsOneReplayAtOnce()
testLoadReplayReadsTheWholeReplay()
testAPublicIdOfMinusOneIsNoId()
