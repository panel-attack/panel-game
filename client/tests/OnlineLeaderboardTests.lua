local OnlineLeaderboard = require("client.src.network.OnlineLeaderboard")
local LeagueLadder = require("common.data.LeagueLadder")
local OnlinePlayer = require("common.data.OnlinePlayer")
local ModeRating = require("common.data.ModeRating")
local GameModes = require("common.data.GameModes")
local logger = require("common.lib.logger")
local Time = require("common.lib.Time")
local assertEqual = require("common.tests.TestUtils").assertEqual

local LADDER = LeagueLadder({{name = "Copper"}, {name = "Gold", minRating = 1500}})

---@param daysAgo integer
---@return string # the UTC day the given number of days before today, as the server writes it
local function daysAgo(daysAgo)
  return Time.formatDate("!%Y-%m-%d", os.time() - daysAgo * 24 * 60 * 60)
end

---@param lines LeaderboardLine[]
---@return string # each line's rank and name in their order
local function describe(lines)
  local texts = {}
  for i, line in ipairs(lines) do
    texts[i] = line.rank .. " " .. line.player.onlinePlayer.name
  end
  return table.concat(texts, ",")
end

local OWN_PUBLIC_PLAYER_ID = 3

-- Returns a player of the server's leaderboard with their versus rating and the day of their last ranked game, nil for none
---@param name string
---@param rating integer
---@param publicPlayerID PublicPlayerID
---@param lastRankedGameDate string?
---@return OnlinePlayer
local function rankedPlayer(name, rating, publicPlayerID, lastRankedGameDate)
  local versusRating = ModeRating({rating = rating, lastRankedGameDate = lastRankedGameDate})
  return OnlinePlayer(publicPlayerID, name, {[GameModes.IDs.TWO_PLAYER_VS] = versusRating})
end


---@return OnlinePlayer[] # Ann played 30 days ago, Bo 31, Cy, the player, never, and Di 2
local function report()
  return {
    rankedPlayer("Ann", 1800, 1, daysAgo(30)),
    rankedPlayer("Bo", 1600, 2, daysAgo(31)),
    rankedPlayer("Cy", 1400, OWN_PUBLIC_PLAYER_ID),
    rankedPlayer("Di", 1200, 4, daysAgo(2)),
  }
end

-- Each player knows their place among everyone, their league and how many days ago they last played ranked
local function testPlayersKnowTheirRankLeagueAndLastGame()
  local leaderboard = OnlineLeaderboard(report(), LADDER, OWN_PUBLIC_PLAYER_ID)
  local ann, bo, cy = leaderboard.players[1], leaderboard.players[2], leaderboard.players[3]
  assert(ann.rank == 1 and ann.daysSinceLastRankedGame == 30, "Ann is first and played 30 days ago")
  assertEqual(bo.leagueName, "Gold", "The league of a 1600 rating")
  assert(cy.rank == 3 and cy.isOwn and cy.daysSinceLastRankedGame == nil, "the player's own line is third, with no game")
  assertEqual(bo.onlinePlayer.publicPlayerID, 2, "Bo's public player ID")
  assert(leaderboard.ownPlayer == cy, "the player's own line is theirs")
  logger.trace("passed test testPlayersKnowTheirRankLeagueAndLastGame")
end

-- The lines of a league or of every league, of the players of a ranked game in the last days, on the last day too, or of every
-- player; each ranked among every league's players shown with them, the player's own line always among them
local function testTheLinesRankThePlayersOfTheLastDays()
  local leaderboard = OnlineLeaderboard(report(), LADDER, OWN_PUBLIC_PLAYER_ID)
  assertEqual(describe(leaderboard:getLines(nil, nil)), "1 Ann,2 Bo,3 Cy,4 Di", "Every player")
  assertEqual(describe(leaderboard:getLines(nil, 30)), "1 Ann,2 Cy,3 Di", "The players of the last 30 days")
  assertEqual(describe(leaderboard:getLines(nil, 7)), "1 Cy,2 Di", "The players of the last 7 days")
  assertEqual(describe(leaderboard:getLines("Gold", nil)), "1 Ann,2 Bo", "The players of Gold")
  assertEqual(describe(leaderboard:getLines("Copper", 30)), "2 Cy,3 Di", "Copper's players of the last 30 days")
  logger.trace("passed test testTheLinesRankThePlayersOfTheLastDays")
end

-- Without a league ladder no player has a league
local function testWithoutALadderNoPlayerHasALeague()
  local leaderboard = OnlineLeaderboard(report(), nil, OWN_PUBLIC_PLAYER_ID)
  assert(leaderboard.players[1].leagueName == nil, "without a ladder a player has no league")
  logger.trace("passed test testWithoutALadderNoPlayerHasALeague")
end

testPlayersKnowTheirRankLeagueAndLastGame()
testTheLinesRankThePlayersOfTheLastDays()
testWithoutALadderNoPlayerHasALeague()
