local ServerGame = require("server.Game")
local Leaderboard = require("server.Leaderboard")
local LevelPresets = require("common.data.LevelPresets")
local GameModes = require("common.data.GameModes")
-- we don't want to test the persistence part here, do that explicitly elsewhere instead
local MockPersistence = require("server.tests.MockPersistence")
local ServerTesting = require("server.tests.ServerTesting")
local ServerProtocol = require("common.network.ServerProtocol")
local JsonSafePrecision = require("common.data.JsonSafePrecision")

local leaderboard = Leaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), MockPersistence)
leaderboard.consts.PLACEMENT_MATCH_COUNT_REQUIREMENT = 2
leaderboard.consts.RATING_SPREAD_MODIFIER = 400
leaderboard.consts.ALLOWABLE_RATING_SPREAD_MULTIPLIER = .9
leaderboard.consts.K = 10
leaderboard.consts.PLACEMENT_MATCH_K = 50
leaderboard.consts.PLACEMENT_MATCHES_ENABLED = true
leaderboard.consts.MIN_LEVEL_FOR_RANKED = 1
leaderboard.consts.MAX_LEVEL_FOR_RANKED = 10

---@param players ServerPlayer[]
---@return ServerGame
local function createGame(players)
  return ServerGame(players, 1, GameModes.getJSONData(leaderboard.gameMode), "stage", true, 0)
end

for i, player in ipairs(ServerTesting.players) do
  ServerTesting.addToLeaderboard(leaderboard, player)
end

local p1 = ServerTesting.players[1]
local p2 = ServerTesting.players[2]
local p3 = ServerTesting.players[3]
local p4 = ServerTesting.players[4]
local p5 = ServerTesting.players[5]
local p6 = ServerTesting.players[6]

assert(leaderboard.players[p2.userId].rating == 1732)
assert(leaderboard.players[p2.userId].placement_done)
assert(leaderboard.players[p4.userId].rating == 1500)
assert(not leaderboard.players[p4.userId].placement_done)
assert(leaderboard.players[p4.userId].placement_rating == 1300)

local function testRankedApproved()
  -- two unrated players cannot play ranked
  assert(not leaderboard:rating_adjustment_approved({p1, p4}))
  -- same unmodified legal level, both rated, both controller, in ranked range
  assert(leaderboard:rating_adjustment_approved({p2, p3}))
  -- rating too far apart
  assert(not leaderboard:rating_adjustment_approved({p2, p6}))
  -- rating too far apart even though p1 is unranked
  assert(not leaderboard:rating_adjustment_approved({p1, p6}))

  p4:updateSettings({inputMethod = "touch"})
  -- touch is illegal
  assert(not leaderboard:rating_adjustment_approved({p3, p4}))
  p4:updateSettings({inputMethod = "controller"})

  -- illegal level
  p5:updateSettings({level = 11})
  assert(not leaderboard:rating_adjustment_approved({p3, p5}))
  -- different levels
  p5:updateSettings({level = 8})
  assert(not leaderboard:rating_adjustment_approved({p3, p5}))

  -- modified level data
  p5:updateSettings({level = 10, levelData = LevelPresets.getModern(8)})
  assert(not leaderboard:rating_adjustment_approved({p3, p5}))
  p5:updateSettings({level = 10, levelData = LevelPresets.getModern(10)})

  -- same unmodified legal level, both rated, both controller, in ranked range even though p1 is unranked
  assert(leaderboard:rating_adjustment_approved({p1, p2}))

  -- same unmodified legal level, both rated, both controller, but not in hidden ranked range
  assert(not leaderboard:rating_adjustment_approved({p4, p2}))
end

local function testSimpleGameProcessing()
  local game = createGame({p2, p3})
  game.winnerId = p2.publicPlayerID

  local ratingChanges = leaderboard:processGameResult(game)
  assert(ratingChanges[1].userId == p2.userId)
  assert(ratingChanges[1].old == 1732)
  assert(ratingChanges[2].old == 1458)
  assert(math.round(ratingChanges[1].new, 8) == 1733.71182352)
  assert(ratingChanges[1].difference == - ratingChanges[2].difference)
  -- Check if the rating update also has been applied on the leaderboard
  assert(leaderboard:getRating(p2) == ratingChanges[1].new)
  assert(leaderboard:getRating(p3) == ratingChanges[2].new)

  -- the public id and time of the last ranked game get tracked
  assert(leaderboard.players[p2.userId].public_player_id == p2.publicPlayerID)
  assert(leaderboard.players[p3.userId].public_player_id == p3.publicPlayerID)
  assert(leaderboard.players[p2.userId].last_ranked_game_time)
  assert(math.abs(leaderboard.players[p2.userId].last_ranked_game_time - os.time()) <= 1)
end

local function testSheetData()
  leaderboard:assignPublicIds({[p1.userId] = p1.publicPlayerID})
  assert(leaderboard.players[p1.userId].public_player_id == p1.publicPlayerID)

  leaderboard.players[p2.userId].last_ranked_game_time = 1760000000
  local privateTable, publicTable = leaderboard:toSheetData()

  local function findColumn(header, name)
    for i, column in ipairs(header) do
      if column == name then
        return i
      end
    end
  end

  local privateIdColumn = findColumn(privateTable[1], "user_id")
  local privatePublicIdColumn = findColumn(privateTable[1], "public_player_id")
  local privateTimeColumn = findColumn(privateTable[1], "last_ranked_game_time")
  assert(privatePublicIdColumn and privateTimeColumn)
  local publicPublicIdColumn = findColumn(publicTable[1], "public_player_id")
  local publicDateColumn = findColumn(publicTable[1], "last_ranked_game_date")
  assert(publicPublicIdColumn and publicDateColumn)
  -- the private user id must never end up in the public file
  assert(findColumn(publicTable[1], "user_id") == nil)

  local foundP2 = false
  for row = 2, #privateTable do
    if privateTable[row][privateIdColumn] == p2.userId then
      foundP2 = true
      assert(privateTable[row][privatePublicIdColumn] == p2.publicPlayerID)
      assert(privateTable[row][privateTimeColumn] == 1760000000)
    end
  end
  assert(foundP2)

  foundP2 = false
  for row = 2, #publicTable do
    if publicTable[row][publicPublicIdColumn] == p2.publicPlayerID then
      foundP2 = true
      assert(publicTable[row][publicDateColumn] == "2025-10-09")
    end
  end
  assert(foundP2)

  -- the private table can be imported again without losing the new columns
  local reimported = Leaderboard(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), MockPersistence)
  reimported:importData(privateTable)
  assert(reimported.players[p2.userId].public_player_id == p2.publicPlayerID)
  assert(reimported.players[p2.userId].last_ranked_game_time == 1760000000)
end

local function testImpossibleGameProcessing()
  local game = createGame({p1, p4})
  game.winnerId = p1.publicPlayerID

  local ratingChanges = leaderboard:processGameResult(game)

  assert(#ratingChanges == 0)

  game = createGame({p1})
  game.winnerId = p1.publicPlayerID

  ratingChanges = leaderboard:processGameResult(game)

  assert(#ratingChanges == 0)
end

---@param ratingChanges table[]
local function assertCanBeSent(ratingChanges)
  for i, rating in ipairs(ratingChanges) do
    for _, name in ipairs({"old", "new", "difference"}) do
      assert(rating[name] == JsonSafePrecision.toSafePrecision(rating[name]), name .. " of player " .. i .. " loses precision when it is sent")
    end
  end
end

local function testPlacementGameProcessing()
  local game = createGame({p4, p5})
  game.winnerId = p5.publicPlayerID

  local ratingChanges = leaderboard:processGameResult(game)
  assertCanBeSent(ratingChanges)

  assert(ratingChanges[2].difference == 0)
  assert(not ratingChanges[2].placement_match_progress)
  assert(ratingChanges[1].difference < -30)
  assert(ratingChanges[1].placement_match_progress)
  assert(ratingChanges[1].league == "Provisional", "a player in placement is in " .. ratingChanges[1].league)
  assert(ratingChanges[2].league == leaderboard:getLeagueName(ratingChanges[2].new),
         "a rated player is in " .. ratingChanges[2].league)
  -- the official rating has not changed
  assert(leaderboard.players[p4.userId].rating == leaderboard.consts.DEFAULT_RATING)
  -- only the placement rating
  assert(leaderboard:getRating(p4) ~= leaderboard.consts.DEFAULT_RATING)
  assert(ratingChanges[1].ranked_games_played == 1)
  assert(ratingChanges[1].ranked_games_won == 0)
  -- games played against unranked players don't exist until placement is finished (lol wat)
  assert(ratingChanges[2].ranked_games_played == 0)
  assert(ratingChanges[2].ranked_games_won == 0)

  -- processing the same game twice should probably be illegal
  -- game ID should ideally get assigned right before the game is processed for the first
  -- and then the leaderboard can save the ID and verify if it has processed the same game already
  -- in realistic terms though, we just discard the game after it was processed so whatever
  ratingChanges = leaderboard:processGameResult(game)
  assertCanBeSent(ratingChanges)

  -- getting more than usually possible in one game due to placement finishing
  assert(ratingChanges[2].difference > 10)
  assert(not ratingChanges[1].placement_match_progress)

  assert(ratingChanges[1].ranked_games_played == 2)
  assert(ratingChanges[1].ranked_games_won == 0)
  assert(ratingChanges[2].ranked_games_played == 2)
  assert(ratingChanges[2].ranked_games_won == 2)
end

-- A report's line has the UTC day of its player's last ranked game, and none for a player of no ranked game since the times
-- were kept
local function testTheReportHasTheDayOfTheLastRankedGame()
  leaderboard.players[p2.userId].last_ranked_game_time = 1760000000
  local server = {playerbase = {players = {}}}
  for _, player in ipairs({p2, p6}) do
    server.playerbase.players[player.userId] = player.name
  end
  local dates = {}
  for _, line in ipairs(leaderboard:get_report(server)) do
    dates[line.user_name] = line.last_ranked_game_date or "none"
  end
  assert(dates[p2.name] == "2025-10-09", "the day of the last ranked game, not " .. tostring(dates[p2.name]))
  assert(dates[p6.name] == "none", "no day for a player without a ranked game, not " .. tostring(dates[p6.name]))
end

-- The report's players are online players, best first, their versus rating carrying the columns of the public leaderboard file,
-- beside the old report that released clients read
local function testTheReportsPlayersAreOnlinePlayers()
  leaderboard.players[p2.userId].last_ranked_game_time = 1760000000
  leaderboard.players[p2.userId].public_player_id = p2.publicPlayerID
  leaderboard.players[p2.userId].ranked_games_played = 7
  local server = {playerbase = {players = {}}}
  for _, player in ipairs({p2, p6}) do
    server.playerbase.players[player.userId] = player.name
  end
  local message = ServerProtocol.sendLeaderboard(leaderboard:get_report(server, p2.userId), leaderboard:getRankedPlayers(server)).messageText
  local playersByName = {}
  local reportedPlayers = message.players
  assert(reportedPlayers, "the report should have players")
  for _, player in ipairs(reportedPlayers) do
    playersByName[player.name] = player
  end
  local reported = playersByName[p2.name]
  assert(reported.publicPlayerID == p2.publicPlayerID, "the public player ID, not " .. tostring(reported.publicPlayerID))
  local rating = reported.ratings[GameModes.IDs.TWO_PLAYER_VS]
  assert(rating.rating == math.round(leaderboard.players[p2.userId].rating), "the rating, not " .. tostring(rating.rating))
  assert(rating.rankedGamesPlayed == 7, "the ranked games played, not " .. tostring(rating.rankedGamesPlayed))
  assert(rating.lastRankedGameDate == "2025-10-09", "the day of the last ranked game, not " .. tostring(rating.lastRankedGameDate))
  assert(playersByName[p6.name].ratings[GameModes.IDs.TWO_PLAYER_VS].lastRankedGameDate == nil,
         "no day for a player without a ranked game")
  local first, last = reportedPlayers[1], reportedPlayers[#reportedPlayers]
  assert(first.ratings[GameModes.IDs.TWO_PLAYER_VS].rating >= last.ratings[GameModes.IDs.TWO_PLAYER_VS].rating, "best first")
  assert(#message.content == #reportedPlayers, "the old report beside them, not " .. #message.content .. " lines")
  assert(message.content[1].user_name == first.name)
end

-- Released clients show the league name the server sends, so every rated league starts at the rating it always did
local function testEveryLeagueStartsWhereItAlwaysDid()
  local namesByRating = {
    [1] = "Copper", [1124] = "Copper", [1125] = "Bronze", [1274] = "Bronze", [1275] = "Silver", [1424] = "Silver",
    [1425] = "Gold", [1574] = "Gold", [1575] = "Platinum", [1724] = "Platinum", [1725] = "Diamond", [1874] = "Diamond",
    [1875] = "Master", [2024] = "Master", [2025] = "Grandmaster",
  }
  for rating, name in pairs(namesByRating) do
    assert(leaderboard:getLeagueName(rating) == name, rating .. " is in " .. leaderboard:getLeagueName(rating) .. ", not " .. name)
  end
  assert(leaderboard:getLeagueName(nil) == "Provisional", "a player in placement is in " .. leaderboard:getLeagueName(nil))
end

testRankedApproved()
testEveryLeagueStartsWhereItAlwaysDid()
testTheReportHasTheDayOfTheLastRankedGame()
testTheReportsPlayersAreOnlinePlayers()
testSimpleGameProcessing()
testImpossibleGameProcessing()
testPlacementGameProcessing()
testSheetData()