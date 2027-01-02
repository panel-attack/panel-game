local ReplayTextFormatter = require("client.src.ReplayTextFormatter")
local ReplayEntry = require("client.src.ReplayEntry")
local DateFormat = require("client.src.DateFormat")
local consts = require("common.engine.consts")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")
local Time = require("common.lib.Time")
require("common.lib.timezones")

local assertEqual = TestUtils.assertEqual

-- Returns the time the replay was recorded today at the hour and minute, as a replay keeps it, and that time
---@param hour integer
---@param minute integer
---@return integer timestamp
---@return integer time
local function recordedToday(hour, minute)
  local date = Time.getDate("*t")
  date.hour, date.min, date.sec = hour, minute, 0
  local time = os.time(date)
  return to_UTC(time), time
end

-- Returns a ranked versus replay of Rattles winning against Esme, 2 wins to 1 going into it, recorded today at 9:42 PM
---@return ReplayV3
---@return integer time
local function versusReplay()
  local timestamp, time = recordedToday(21, 42)
  local replay = {engineVersion = consts.ENGINE_VERSION, rules = {}, stacks = {{stackType = 1}, {stackType = 1}},
                  metadata = {timestamp = timestamp, gameModeName = "VS", ranked = true, duration = 151 * 60, winnerIndex = 1,
                              stageId = "noSuchStage",
                              stacks = {{stackIndex = 1, name = "Rattles", characterId = "noSuchCharacter", level = 10, wins = 2},
                                        {stackIndex = 2, name = "Esme", characterId = "noSuchCharacter", level = 10, wins = 1}}}}
  return replay, time
end

-- Returns a single player replay of the mode, recorded today at 6:18 PM and lasting 6:41
---@param mode string
---@param player table the player's metadata
---@return ReplayV3
local function soloReplay(mode, player)
  player.stackIndex = 1
  local replay = {engineVersion = consts.ENGINE_VERSION, rules = {}, stacks = {{stackType = 1, levelData = {startingSpeed = 1}}},
                  metadata = {timestamp = recordedToday(18, 18), gameModeName = mode, duration = 401 * 60, stacks = {player}}}
  return replay
end

-- Returns a challenge replay of Rattles against the difficulty's stage, recorded today at 6:18 PM
---@param difficulty integer
---@param stage integer
---@return ReplayV3
local function challengeReplay(difficulty, stage)
  local replay = {engineVersion = consts.ENGINE_VERSION, rules = {}, stacks = {{stackType = 1}, {stackType = 2}},
                  metadata = {timestamp = recordedToday(18, 18), gameModeName = "challenge", duration = 401 * 60,
                              stacks = {{stackIndex = 1, name = "Rattles", characterId = "noSuchCharacter", level = 5},
                                        {stackIndex = 2, characterId = "noSuchCharacter", challengeModeDifficulty = difficulty,
                                         stageIndex = stage}}}}
  return replay
end

-- Returns the entry the library makes of the replay
---@param replay ReplayV3
---@return ReplayEntry
local function entryOf(replay)
  return ReplayEntry.createFromReplay("test.json", replay)
end

-- Runs the test as the player of the name, putting the player's name back afterwards
---@param name string
---@param test fun()
local function asPlayer(name, test)
  local oldName = config.name
  config.name = name
  test()
  config.name = oldName
end

local function testAVersusRowNamesTheOpponent()
  local replay = versusReplay()
  asPlayer("Rattles", function()
    assertEqual(ReplayTextFormatter.getWhat(entryOf(replay)), "Esme")
  end)
  asPlayer("Esme", function()
    assertEqual(ReplayTextFormatter.getWhat(entryOf(replay)), "Rattles")
  end)
  asPlayer("Magellan", function()
    assertEqual(ReplayTextFormatter.getWhat(entryOf(replay)), "Rattles vs Esme")
  end)
  assertEqual(ReplayTextFormatter.getIconOfMode(entryOf(replay):getMode()), "versus")
  logger.trace("passed test testAVersusRowNamesTheOpponent")
end

-- A row's line names what was played against or at, the mode for a replay of neither, then its length with the results
local function testASinglePlayerRowNamesItsSettings()
  assertEqual(ReplayTextFormatter.getWhat(entryOf(soloReplay("endless", {difficulty = 1}))), loc("rp_speed_difficulty", 1, loc("easy")))
  assertEqual(ReplayTextFormatter.getWhat(entryOf(soloReplay("endless", {level = 5}))), loc("rp_level", 5))
  assertEqual(ReplayTextFormatter.getWhat(entryOf(soloReplay("timeattack", {level = 8}))), loc("rp_level", 8))
  assertEqual(ReplayTextFormatter.getWhat(entryOf(soloReplay("vsSelf", {level = 8}))), loc("rp_level", 8))
  assertEqual(ReplayTextFormatter.getWhat(entryOf(soloReplay("training", {}))), loc("menu_training"))
  assertEqual(ReplayTextFormatter.getWhat(entryOf(soloReplay("puzzle", {}))), loc("menu_missions"))
  assertEqual(ReplayTextFormatter.getIconOfMode(entryOf(soloReplay("timeattack", {level = 8})):getMode()), "timeAttack")
  assertEqual(ReplayTextFormatter.getIconOfMode(entryOf(soloReplay("endless", {level = 8})):getMode()), "endless")
  logger.trace("passed test testASinglePlayerRowNamesItsSettings")
end

local function testAChallengeRowNamesItsDifficultyAndStage()
  local challenge = loc("challenge_difficulty_3") .. " · " .. loc("rp_browser_info_challenge_stage") .. " 4"
  local replay = challengeReplay(3, 4)
  assertEqual(ReplayTextFormatter.getWhat(entryOf(replay)), challenge)
  assertEqual(ReplayTextFormatter.getPlayerDetail(entryOf(replay), 2), challenge, "a character that isn't installed is left out")
  logger.trace("passed test testAChallengeRowNamesItsDifficultyAndStage")
end

-- The names and wins of all its players wouldn't fit
local function testARowNamesAFreeForAllByItsMode()
  local replay = versusReplay()
  replay.metadata.gameModeName = "freeForAll"
  local thirdStack = {stackType = 1}
  replay.stacks[3] = thirdStack
  replay.metadata.stacks[3] = {stackIndex = 3, name = "Third", wins = 0}
  assertEqual(ReplayTextFormatter.getWhat(entryOf(replay)), loc("rp_mode_free_for_all"))
  assertEqual(ReplayTextFormatter.getScore(entryOf(replay), true), nil)
  assertEqual(ReplayTextFormatter.getDayFolderTitle("Free For All"), loc("rp_mode_free_for_all"))
  logger.trace("passed test testARowNamesAFreeForAllByItsMode")
end

local function testAReplayOfAModeTheBrowserDoesntKnowIsUnknown()
  assertEqual(ReplayTextFormatter.getWhat(entryOf(soloReplay("someNewMode", {}))), loc("rp_unknown_mode"))
  assertEqual(ReplayTextFormatter.getWhat(entryOf(soloReplay("2p_timeattack", {}))), loc("rp_mode_2p_time_attack"))
  assertEqual(ReplayTextFormatter.getIconOfMode(entryOf(soloReplay("someNewMode", {level = 5})):getMode()), "replays")
  logger.trace("passed test testAReplayOfAModeTheBrowserDoesntKnowIsUnknown")
end

-- A replay's row says what the replay was and when, then the game's length only while the results are shown
local function testARowSaysWhatAndWhenAndTheLengthOnlyWithTheResults()
  local replay, time = versusReplay()
  local date = Time.getDate("*t", time)
  local day = DateFormat.formatDayWithYear(date.year, date.month, date.day)
  asPlayer("Magellan", function()
    assertEqual(ReplayTextFormatter.getTitle(entryOf(replay), true), "Rattles vs Esme · " .. day .. " 9:42 PM · 2:31")
    assertEqual(ReplayTextFormatter.getTitle(entryOf(replay), false), "Rattles vs Esme · " .. day .. " 9:42 PM")
    assertEqual(ReplayTextFormatter.getTitle(entryOf(replay), false, {day = true}), "Rattles vs Esme · 9:42 PM", "In a day's folder")
    assertEqual(ReplayTextFormatter.getTitle(entryOf(replay), true, {day = true, players = true}), "Rattles vs Esme · 9:42 PM · 2:31",
                "In the players' folder, the characters, here not installed so their players")
  end)
  logger.trace("passed test testARowSaysWhatAndWhenAndTheLengthOnlyWithTheResults")
end

-- A versus row's score is the players' wins once the game ended, the winner's counting it, shown only with the results
local function testAVersusScoreIsTheWinsAfterTheGame()
  local replay = versusReplay()
  assertEqual(ReplayTextFormatter.getScore(entryOf(replay), true), "3–1")
  assertEqual(ReplayTextFormatter.getScore(entryOf(replay), false), nil)
  replay.metadata.winnerIndex = nil
  assertEqual(ReplayTextFormatter.getScore(entryOf(replay), true), "2–1", "a game without a winner counts no win")
  replay.metadata.stacks[2].wins = nil
  assertEqual(ReplayTextFormatter.getScore(entryOf(replay), true), nil, "a replay that doesn't keep the wins has no score")
  logger.trace("passed test testAVersusScoreIsTheWinsAfterTheGame")
end

-- Endless and time attack are played for their score, so their rows show it with the results
local function testAScoreModeShowsItsScoreOnlyWithTheResults()
  local replay = soloReplay("timeattack", {level = 8, analytics = {score = 12345}})
  assertEqual(ReplayTextFormatter.getScore(entryOf(replay), true), loc("rp_points", 12345))
  assertEqual(ReplayTextFormatter.getScore(entryOf(replay), false), nil)
  assertEqual(ReplayTextFormatter.getScore(entryOf(soloReplay("endless", {level = 5, analytics = {score = 870}})), true), loc("rp_points", 870))
  logger.trace("passed test testAScoreModeShowsItsScoreOnlyWithTheResults")
end

-- A mode not played for its score, or a replay saved without one, shows no score
local function testOtherModesAndReplaysWithoutAScoreShowNoScore()
  assertEqual(ReplayTextFormatter.getScore(entryOf(soloReplay("vsSelf", {level = 8, analytics = {score = 500}})), true), nil)
  assertEqual(ReplayTextFormatter.getScore(entryOf(soloReplay("endless", {level = 5})), true), nil)
  logger.trace("passed test testOtherModesAndReplaysWithoutAScoreShowNoScore")
end

-- The card's line names the mode, the day and time it was recorded, whether it was ranked, and its stage
local function testTheCardsLineNamesTheModeDateRankedAndStage()
  local replay, time = versusReplay()
  local date = Time.getDate("*t", time)
  local day = DateFormat.formatDayWithYear(date.year, date.month, date.day)
  assertEqual(ReplayTextFormatter.getCardLine(entryOf(replay)),
              loc("menu_versus") .. " · " .. day .. " · 9:42 PM · " .. loc("ss_ranked"), "a stage that isn't installed is left out")
  replay.metadata.ranked = false
  replay.metadata.stageId = nil
  assertEqual(ReplayTextFormatter.getCardLine(entryOf(replay)), loc("menu_versus") .. " · " .. day .. " · 9:42 PM · " .. loc("ss_casual"))
  logger.trace("passed test testTheCardsLineNamesTheModeDateRankedAndStage")
end

-- A replay saved without its time, as some converted from the old format are, leaves the day and time out of the card's line
local function testAReplayWithoutItsTimeLeavesItOutOfTheCard()
  local replay = soloReplay("endless", {level = 5})
  replay.metadata.timestamp = nil
  assertEqual(ReplayTextFormatter.getCardLine(entryOf(replay)), loc("menu_endless"))
  logger.trace("passed test testAReplayWithoutItsTimeLeavesItOutOfTheCard")
end

local function testThePlayersAreNamedWithTheirDetailsAndTheWinner()
  local replay = versusReplay()
  asPlayer("Esme", function()
    assertEqual(ReplayTextFormatter.getPlayerName(entryOf(replay), 1), "Rattles")
    assertEqual(ReplayTextFormatter.getPlayerName(entryOf(replay), 2), loc("lb_you"))
  end)
  assertEqual(ReplayTextFormatter.getPlayerDetail(entryOf(replay), 1), loc("rp_level", 10))
  assertEqual(ReplayTextFormatter.getPlayerDetail(entryOf(replay), 2), loc("rp_level", 10))
  assert(ReplayTextFormatter.isWinner(entryOf(replay), 1, true), "Rattles won")
  assert(not ReplayTextFormatter.isWinner(entryOf(replay), 2, true), "Esme didn't win")
  assert(not ReplayTextFormatter.isWinner(entryOf(replay), 1, false), "the winner isn't shown while the results are hidden")
  assertEqual(ReplayTextFormatter.getLength(entryOf(replay)), "2:31")
  assertEqual(ReplayTextFormatter.getStageName(entryOf(replay)), nil)
  logger.trace("passed test testThePlayersAreNamedWithTheirDetailsAndTheWinner")
end

local function testASinglePlayerGameHasNoWinner()
  local replay = soloReplay("endless", {level = 5, wins = 0})
  replay.metadata.winnerIndex = 1
  assert(not ReplayTextFormatter.isWinner(entryOf(replay), 1, true), "a game of one player has no winner")
  assertEqual(ReplayTextFormatter.getPlayerDetail(entryOf(replay), 1), loc("rp_level", 5))
  logger.trace("passed test testASinglePlayerGameHasNoWinner")
end

-- The folders of a day are named by the mode they are for or by the players of a versus folder, and what such a folder says of its
-- replays is left out of their rows
local function testDayFoldersAreNamedByWhatTheGameNamedThemFor()
  assertEqual(ReplayTextFormatter.getDayFolderTitle("Vs Self"), loc("menu_vs_yourself"))
  assertEqual(ReplayTextFormatter.getDayFolderTitle("Teams"), loc("rp_teams"))
  assertEqual(ReplayTextFormatter.getDayFolderTitle("Puzzle"), loc("menu_missions"))
  assertEqual(ReplayTextFormatter.getDayFolderTitle("Ann-vs-Bo-Bo"), "Ann vs Bo-Bo")
  local inMode = ReplayTextFormatter.getDayFolderFacts("Endless")
  assert(inMode.day and not inMode.players, "A mode's folder of a day names the day")
  local inVersus = ReplayTextFormatter.getDayFolderFacts("Ann-vs-Bo")
  assert(inVersus.day and inVersus.players, "A versus folder of a day names the day and players")
  logger.trace("passed test testDayFoldersAreNamedByWhatTheGameNamedThemFor")
end

local function testAPlayerWithAnEmptyNameIsNamedByTheirNumber()
  assertEqual(ReplayTextFormatter.getPlayerName(entryOf(soloReplay("vsSelf", {name = "", level = 4})), 1), loc("player_n", 1))
  logger.trace("passed test testAPlayerWithAnEmptyNameIsNamedByTheirNumber")
end

logger.info("running ReplayTextFormatterTests")
testAVersusRowNamesTheOpponent()
testASinglePlayerRowNamesItsSettings()
testAChallengeRowNamesItsDifficultyAndStage()
testARowNamesAFreeForAllByItsMode()
testAReplayOfAModeTheBrowserDoesntKnowIsUnknown()
testDayFoldersAreNamedByWhatTheGameNamedThemFor()
testARowSaysWhatAndWhenAndTheLengthOnlyWithTheResults()
testAVersusScoreIsTheWinsAfterTheGame()
testAScoreModeShowsItsScoreOnlyWithTheResults()
testOtherModesAndReplaysWithoutAScoreShowNoScore()
testTheCardsLineNamesTheModeDateRankedAndStage()
testAReplayWithoutItsTimeLeavesItOutOfTheCard()
testThePlayersAreNamedWithTheirDetailsAndTheWinner()
testASinglePlayerGameHasNoWinner()
testAPlayerWithAnEmptyNameIsNamedByTheirNumber()
