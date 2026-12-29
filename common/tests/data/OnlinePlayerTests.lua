local OnlinePlayer = require("common.data.OnlinePlayer")
local ModeRating = require("common.data.ModeRating")
local GameModes = require("common.data.GameModes")
local json = require("common.lib.dkjson")
local logger = require("common.lib.logger")
local assertEqual = require("common.tests.TestUtils").assertEqual

local VS = GameModes.IDs.TWO_PLAYER_VS

-- A player sent as a message, written as JSON and read back, is the same player with the same rating in each mode
local function testAPlayerComesBackTheSameOverTheWire()
  local sent = OnlinePlayer(7, "Amy", {[VS] = ModeRating({rating = 1650, rankedGamesPlayed = 40, lastRankedGameDate = "2026-12-17"})})
  local received = OnlinePlayer.fromMessage(json.decode(json.encode(sent:toMessage())))
  assertEqual(received.publicPlayerID, 7, "The public player ID")
  assertEqual(received.name, "Amy", "The name")
  local rating = received:getRating(VS)
  assert(rating, "the versus rating came back")
  assertEqual(rating.rating, 1650, "The rating")
  assertEqual(rating.rankedGamesPlayed, 40, "The ranked games played")
  assertEqual(rating.lastRankedGameDate, "2026-12-17", "The day of the last ranked game")
  assert(received:getRating(GameModes.IDs.TWO_PLAYER_TIME_ATTACK) == nil, "no rating in a mode the player has none in")
  logger.trace("passed test testAPlayerComesBackTheSameOverTheWire")
end

-- A rating is a whole number, rounded where the leaderboard's fraction is turned into it
local function testARatingIsAWholeNumber()
  assertEqual(ModeRating({rating = 1649.5}).rating, 1650, "1649.5 rounded")
  assertEqual(ModeRating({rating = 1649.4}).rating, 1649, "1649.4 rounded")
  assertEqual(ModeRating.getShownRating(1500.6), 1501, "A rating shown on its own")
  logger.trace("passed test testARatingIsAWholeNumber")
end

testAPlayerComesBackTheSameOverTheWire()
testARatingIsAWholeNumber()
