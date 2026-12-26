local class = require("common.lib.class")
local logger = require("common.lib.logger")
local JsonSafePrecision = require("common.data.JsonSafePrecision")
local LeagueLadder = require("common.data.LeagueLadder")
local ModeRating = require("common.data.ModeRating")
local OnlinePlayer = require("common.data.OnlinePlayer")
local GameModes = require("common.data.GameModes")
local Time = require("common.lib.Time")

---@type LeagueRange[]
local LEAGUE_RANGES = {
  {name = "Copper"},
  {name = "Bronze", minRating = 1125},
  {name = "Silver", minRating = 1275},
  {name = "Gold", minRating = 1425},
  {name = "Platinum", minRating = 1575},
  {name = "Diamond", minRating = 1725},
  {name = "Master", minRating = 1875},
  {name = "Grandmaster", minRating = 2025},
}

local PROVISIONAL_LEAGUE_NAME = "Provisional"

-- Returns the UTC day of a last ranked game time as YYYY-MM-DD, the only part of it shown to others
---@param lastRankedGameTime integer?
---@return string?
local function getLastRankedGameDate(lastRankedGameTime)
  return lastRankedGameTime and Time.formatDate("!%Y-%m-%d", lastRankedGameTime)
end

---@class LeaderboardPlayer 
---@field user_name string?
---@field rating number
---@field placement_done boolean?
---@field placement_rating number?
---@field ranked_games_played integer?
---@field ranked_games_won integer?
---@field last_login_time integer?
---@field public_player_id PublicPlayerID?
---@field last_ranked_game_time integer? unix timestamp of the last ranked game the player played

-- Object that represents players rankings and placement matches, along with login times
---@class Leaderboard : Signal
---@field filePath string doubles as the filename without extension
---@field players table<string, LeaderboardPlayer>
---@field loadedPlacementMatches {incomplete: table, complete: table}
---@field playersPerGame integer
---@field consts table
---@field gameMode GameMode the game mode this leaderboard is for; currently unused
---@field persistence Persistence a collection of persistence methods; referenced directly on the leaderboard so they can be replaced for testing
---@field leagueLadder LeagueLadder
---@overload fun(gameMode: GameMode, persistence: Persistence): Leaderboard
local Leaderboard =
  class(
  function(self, gameMode, persistence)
    self.gameMode = gameMode
    self.persistence = persistence
    self.leagueLadder = LeagueLadder(LEAGUE_RANGES)
    self.players = {}
    self.loadedPlacementMatches = {
      incomplete = {},
      complete = {}
    }
    self.playersPerGame = 2

    self.consts = {
      DEFAULT_RATING = 1500,
      RATING_SPREAD_MODIFIER = 400,
      PLACEMENT_MATCH_COUNT_REQUIREMENT = 30,
      ALLOWABLE_RATING_SPREAD_MULTIPLIER = .9,
      K = 10,
      PLACEMENT_MATCHES_ENABLED = true,
      PLACEMENT_MATCH_K = 50,
      MIN_LEVEL_FOR_RANKED = 1,
      MAX_LEVEL_FOR_RANKED = 10,
    }

    logger.debug("RATING_SPREAD_MODIFIER: " .. (self.consts.RATING_SPREAD_MODIFIER or "nil"))
  end
)

---@param data {[1]: privateUserId, [2]: string, [3]: number, [4]: string, [5]: number?, [6]: integer, [7]: integer?, [8]: integer?, [9]: PublicPlayerID?, [10]: integer?}[]
--- user_id, user_name, rating, placement_done, placement_rating, ranked_games_played, ranked_games_won, last_login_time,
--- public_player_id, last_ranked_game_time
function Leaderboard:importData(data)
  if data then
    for row = 2, #data do
      local number = tostring(data[row][1])
      assert(number)
      data[row][1] = number
---@diagnostic disable-next-line: missing-fields
      self.players[data[row][1]] = {}
      for col = 1, #data[1] do
        -- data[row][1] is the player's user_id and data[1][col] a property name such as "rating"
        if data[row][col] == "" then
          data[row][col] = nil
        end
        if data[1][col] == "user_name" then
          self.players[data[row][1]][data[1][col]] = tostring(data[row][col])
        elseif data[1][col] == "rating" then
          self.players[data[row][1]][data[1][col]] = tonumber(data[row][col])
        elseif data[1][col] == "placement_done" then
          self.players[data[row][1]][data[1][col]] = data[row][col] and string.lower(data[row][col]) ~= "false"
        else
          self.players[data[row][1]][data[1][col]] = data[row][col]
        end
      end
    end
  end
end

--- Assigns the public player id to every leaderboard entry that has a known public id
---@param privateIdToPublicId table<privateUserId, PublicPlayerID>
function Leaderboard:assignPublicIds(privateIdToPublicId)
  for userId, leaderboardPlayer in pairs(self.players) do
    if privateIdToPublicId[userId] then
      leaderboardPlayer.public_player_id = privateIdToPublicId[userId]
    end
  end
end

function Leaderboard:update(user_id, new_rating)
  logger.debug("in Leaderboard.update")
  if self.players[user_id] then
    self.players[user_id].rating = new_rating
  else
    self.players[user_id] = {rating = new_rating}
  end

  logger.debug("new_rating = " .. new_rating)
  self.persistence.persistLeaderboard(self)
  logger.debug("done with Leaderboard.update")
end

-- Returns the placed players the playerbase knows, best first, each with their private ID, their name in the
-- playerbase and their standing in the leaderboard's mode
---@param leaderboard Leaderboard
---@param server Server
---@return {userId: privateUserId, player: LeaderboardPlayer, name: string, modeRating: ModeRating}[]
local function getPlacedPlayersBestFirst(leaderboard, server)
  local placedPlayers = {}
  for userId, player in pairs(leaderboard.players) do
    local name = server.playerbase.players[userId]
    local modeRating = leaderboard:getModeRating(userId)
    if name and modeRating then
      placedPlayers[#placedPlayers + 1] = {userId = userId, player = player, name = name, modeRating = modeRating}
    end
  end
  table.sort(placedPlayers, function(a, b)
    if a.player.rating ~= b.player.rating then
      return a.player.rating > b.player.rating
    elseif a.name ~= b.name then
      return a.name < b.name
    end
    return tostring(a.userId) < tostring(b.userId)
  end)
  return placedPlayers
end

-- Returns the leaderboard as released clients read it: the placed players best first, each with their name, their rating and,
-- for the one who asked, is_you
---@param server Server
---@param user_id_of_requester privateUserId?
---@return {user_name: string, rating: integer, is_you: boolean?, last_ranked_game_date: string?}[]
function Leaderboard:get_report(server, user_id_of_requester)
  local report = {}
  for i, placed in ipairs(getPlacedPlayersBestFirst(self, server)) do
    report[i] = {user_name = placed.name, rating = placed.modeRating.rating, is_you = placed.userId == user_id_of_requester or nil,
                 last_ranked_game_date = placed.modeRating.lastRankedGameDate}
  end
  return report
end

-- Returns the placed players best first as online players
---@param server Server
---@return OnlinePlayer[]
function Leaderboard:getRankedPlayers(server)
  local rankedPlayers = {}
  for i, placed in ipairs(getPlacedPlayersBestFirst(self, server)) do
    rankedPlayers[i] = OnlinePlayer(placed.player.public_player_id, placed.name, self:getModeRatings(placed.userId))
  end
  return rankedPlayers
end

-- Returns a placed player's standing in the leaderboard's mode, the only place its rating is turned into the one players see
---@param userId privateUserId
---@return ModeRating? # nil for a player who isn't placed
function Leaderboard:getModeRating(userId)
  local player = self.players[userId]
  if player and player.placement_done and player.rating then
    return ModeRating({rating = player.rating, rankedGamesPlayed = player.ranked_games_played,
                       lastRankedGameDate = getLastRankedGameDate(player.last_ranked_game_time)})
  end
end

-- Returns a player's standings by mode, for an online player
---@param userId privateUserId
---@return table<GameModeID, ModeRating> # empty for a player who isn't placed
function Leaderboard:getModeRatings(userId)
  return {[GameModes.nameToGameModeId[self.gameMode.name]] = self:getModeRating(userId)}
end

function Leaderboard:update_timestamp(user_id)
  if self.players[user_id] then
    local timestamp = os.time()
    self.players[user_id].last_login_time = timestamp
    self.persistence.persistLeaderboard(self)
    logger.debug(user_id .. "'s login timestamp has been updated to " .. timestamp)
  else
    logger.debug(user_id .. " is not on the leaderboard, so no timestamp will be assigned at this time.")
  end
end

---@param userId privateUserId
---@return boolean processPlacementMatches if the player's placement matches should get processed
---@return string? reason why they should not get processed
function Leaderboard:qualifies_for_placement(userId)
  self:loadPlacementMatches(userId)
  local placement_matches_played = #self.loadedPlacementMatches.incomplete[userId]
  if (self.players[userId] and self.players[userId].placement_done) then
    return false, "user is already placed"
  elseif placement_matches_played < self.consts.PLACEMENT_MATCH_COUNT_REQUIREMENT then
    return false, placement_matches_played .. "/" .. self.consts.PLACEMENT_MATCH_COUNT_REQUIREMENT .. " placement matches played."
  elseif not self.consts.PLACEMENT_MATCHES_ENABLED then
    return false, ""
  end
  return true
end

---@param userId privateUserId
function Leaderboard:loadPlacementMatches(userId)
  logger.debug("Requested loading placement matches for user_id:  " .. (userId or "nil"))
  if not self.loadedPlacementMatches.incomplete[userId] then
    self.loadedPlacementMatches.incomplete[userId] = self.persistence.getPlacementData(userId)
    logger.debug(tostring(self.loadedPlacementMatches.incomplete[userId]))
    logger.debug(json.encode(self.loadedPlacementMatches.incomplete[userId]))
  else
    logger.debug("Didn't load placement matches from file. It is already loaded")
  end

  return self.loadedPlacementMatches.incomplete[userId]
end

---@param player ServerPlayer
---@return number rating 0 if no rating has been set yet
function Leaderboard:getRating(player)
  if self.players[player.userId] then
    local lp = self.players[player.userId]
    if lp.placement_done then
      return lp.rating or 0
    else
      -- the leaderboard is a backend processing component and should not have any opinions on display matters
      -- as long as it communicates someone is still in their placement matches, the client can choose to hide it
      return lp.placement_rating or 0
    end
  else
    return 0
  end
end

---@param player ServerPlayer
---@return string?
function Leaderboard:getPlacementProgress(player)
  local qualifies, progress = self:qualifies_for_placement(player.userId)
  if not (self.players[player.userId] and self.players[player.userId].placement_done) and not qualifies then
    return progress
  end
end

---@param player ServerPlayer
function Leaderboard:addToLeaderboard(player)
  if not self.players[player.userId] or not self.players[player.userId].rating then
    self.players[player.userId] = {user_name = player.name, rating = self.consts.DEFAULT_RATING}
    logger.debug("Gave " .. self.players[player.userId].user_name .. " a new rating of " .. self.consts.DEFAULT_RATING)
    if not self.consts.PLACEMENT_MATCHES_ENABLED then
      self.players[player.userId].placement_done = true
    end
    self.persistence.persistLeaderboard(self)
  end
end

-- Released clients show this name as it comes; newer clients work the league out from the rating and the ladder's ranges
---@param rating number? nil for a player in placement
---@return string # the name of the rating's league, Provisional for a player in placement
function Leaderboard:getLeagueName(rating)
  if not rating then
    return PROVISIONAL_LEAGUE_NAME
  end
  return self.leagueLadder:getLeagueForRating(rating).name
end

function Leaderboard:calculate_rating_adjustment(Rc, Ro, Oa, k) -- -- print("calculating expected outcome for") -- print(players[player_number].name.." Ranking: "..self.players[players[player_number].user_id].rating)
  --[[ --Algorithm we are implementing, per community member Bbforky:
      Formula for Calculating expected outcome:
      RATING_SPREAD_MODIFIER = 400
      Oe=1/(1+10^((Ro-Rc)/RATING_SPREAD_MODIFIER)))

      Oe= Expected Outcome
      Ro= Current rating of opponent
      Rc= Current rating

      Formula for Calculating new rating:

      Rn=Rc+k(Oa-Oe)

      Rn=New Rating
      Oa=Actual Outcome (0 for loss, 1 for win)
      k= Constant (Probably will use 10)
  ]] -- print("vs")
  -- print(players[player_number].opponent.name.." Ranking: "..self.players[players[player_number].opponent.user_id].rating)
  Oe = 1 / (1 + 10 ^ ((Ro - Rc) / self.consts.RATING_SPREAD_MODIFIER))
  Rn = Rc + k * (Oa - Oe)
  return Rn
end

---@param player ServerPlayer
---@return integer
function Leaderboard:getK(player)
  local k
  if self.players[player.userId].placement_done then
    k = self.consts.K
  else
    k = self.consts.PLACEMENT_MATCH_K
  end
  return k
end

---@param player ServerPlayer
---@param opponent ServerPlayer
---@param result (0 | 1)
function Leaderboard:addPlacementResult(player, opponent, result)
  local placementMatches = self:loadPlacementMatches(player.userId)
  placementMatches[#placementMatches+1] = {
    op_user_id = opponent.userId,
    op_name = opponent.name,
    op_rating = self.players[opponent.userId].rating,
    outcome = result
  }

  logger.debug("PRINTING PLACEMENT MATCHES FOR USER")
  logger.debug(json.encode(self.loadedPlacementMatches.incomplete[player.userId]))
  self.persistence.persistPlacementGames(player.userId, self.loadedPlacementMatches.incomplete[player.userId])

  local leaderboardPlayer = self.players[player.userId]
  leaderboardPlayer.placement_rating = self:calculate_rating_adjustment(leaderboardPlayer.placement_rating or self.consts.DEFAULT_RATING, self.players[opponent.userId].rating, result, self:getK(player))
  logger.debug("New newcomer rating: " .. leaderboardPlayer.placement_rating)
end

-- Returns the player of the game who hasn't finished their placement games, whose placement game it is; nil when all have
---@param game ServerGame
---@return ServerPlayer?
function Leaderboard:getPlacementPlayer(game)
  for _, player in ipairs(game.players) do
    if not self.players[player.userId].placement_done then
      return player
    end
  end
  return nil
end

---@alias RatingUpdate {old: number, new: number, difference: number, ranked_games_played: integer, ranked_games_won: integer, userId: privateUserId, placement_match_progress: string, league: string}

-- Sets the new rating and how far it is from the old one, in the precision that JSON keeps
---@param update RatingUpdate
---@param newRating number
local function setNewRating(update, newRating)
  update.new = JsonSafePrecision.toSafePrecision(newRating)
  update.difference = JsonSafePrecision.toSafePrecision(newRating - update.old)
end

---@param game ServerGame
---@return RatingUpdate[] # The rating changes for each player in the game
function Leaderboard:processGameResult(game)
  if not game.winnerId then
    -- the current approach is to ignore ties
    return {}
  end

  if #game.players ~= self.playersPerGame then
    logger.error("This leaderboard is only made to process results from games between two players")
    return {}
  end

  if not self:rating_adjustment_approved(game.players) then
    return {}
  end

  for _, player in ipairs(game.players) do
    self:addToLeaderboard(player)
  end

  local ratings = {}

  local placementPlayer = self:getPlacementPlayer(game)
  for i, player in ipairs(game.players) do
    local rating = {}
    rating.old = JsonSafePrecision.toSafePrecision(self:getRating(player))
    ratings[i] = rating
  end

  if placementPlayer then
    -- if it is a placement match we only need to calculate the placement player and possible finalize placement if the game finished their placements
    -- for the other player there is either no calculation or the calculation is done in the placement finalization

    local placementIndex
    local rankedIndex
    local rankedPlayer
    if game.players[1] == placementPlayer then
      placementIndex = 1
      rankedIndex = 2
    else
      placementIndex = 2
      rankedIndex = 1
    end
    rankedPlayer = game.players[rankedIndex]

    local Oa = (game.winnerId == placementPlayer.publicPlayerID) and 1 or 0
    self:addPlacementResult(placementPlayer, rankedPlayer, Oa)
    local processPlacementMatches, reason = self:qualifies_for_placement(placementPlayer.userId)
    if processPlacementMatches then
      self:process_placement_matches(placementPlayer.userId)
    else
      ratings[placementIndex].placement_match_progress = reason
    end
    for i, player in ipairs(game.players) do
      setNewRating(ratings[i], self:getRating(player))
    end
  else
    local Oa = (game.winnerId == game.players[1].publicPlayerID) and 1 or 0
    setNewRating(ratings[1], self:calculate_rating_adjustment(ratings[1].old, ratings[2].old, Oa, self:getK(game.players[1])))

    Oa = (Oa == 1 and 0 or 1)
    setNewRating(ratings[2], self:calculate_rating_adjustment(ratings[2].old, ratings[1].old, Oa, self:getK(game.players[2])))
  end

  local gameTime = os.time()
  for i, player in ipairs(game.players) do
    local leaderboardPlayer = self.players[player.userId]
    leaderboardPlayer.public_player_id = player.publicPlayerID
    leaderboardPlayer.last_ranked_game_time = gameTime
    if not placementPlayer or player == placementPlayer then
      -- placement games don't count as games for ranked players until they are done at which point these stats are updated from the placement match data
      leaderboardPlayer.ranked_games_played = (leaderboardPlayer.ranked_games_played or 0) + 1
      if player.publicPlayerID == game.winnerId then
        leaderboardPlayer.ranked_games_won = (leaderboardPlayer.ranked_games_won or 0) + 1
      end
    end
    if leaderboardPlayer.placement_done then
      leaderboardPlayer.rating = ratings[i].new
    end
    ratings[i].ranked_games_played = leaderboardPlayer.ranked_games_played or 0
    ratings[i].ranked_games_won = leaderboardPlayer.ranked_games_won or 0
    ratings[i].userId = player.userId
    if ratings[i].placement_match_progress then
      ratings[i].league = self:getLeagueName(nil)
    else
      ratings[i].league = self:getLeagueName(ratings[i].new)
    end
  end

  logger.debug("done with Leaderboard.processGameResult")
  self.persistence.persistLeaderboard(self)

  return ratings
end

---@param userId privateUserId
function Leaderboard:process_placement_matches(userId)
  self:loadPlacementMatches(userId)
  local placement_matches = self.loadedPlacementMatches.incomplete[userId]
  if #placement_matches < 1 then
    logger.error("Failed to process placement matches because we couldn't find any")
    return
  end

  self.players[userId].rating = self.players[userId].placement_rating
  self.players[userId].placement_done = true
  logger.debug("FINAL PLACEMENT RATING for " .. (self.players[userId].user_name or "nil") .. ": " .. (self.players[userId].rating or "nil"))

  logger.debug("adjusting opponent rating(s) for these placement matches")
  for i = 1, #placement_matches do
    if placement_matches[i].outcome == 0 then
      op_outcome = 1
    else
      op_outcome = 0
    end
    local op_rating_change = self:calculate_rating_adjustment(placement_matches[i].op_rating, self.players[userId].placement_rating, op_outcome, 10) - placement_matches[i].op_rating
    self.players[placement_matches[i].op_user_id].rating = self.players[placement_matches[i].op_user_id].rating + op_rating_change
    self.players[placement_matches[i].op_user_id].ranked_games_played = (self.players[placement_matches[i].op_user_id].ranked_games_played or 0) + 1
    self.players[placement_matches[i].op_user_id].ranked_games_won = (self.players[placement_matches[i].op_user_id].ranked_games_won or 0) + op_outcome
  end
  self.players[userId].placement_done = true

  self.persistence.persistPlacementFinalization(userId)
  self.persistence.persistLeaderboard(self)
end

---@param players ServerPlayer[]
---@return boolean # if the players can play ranked with their current settings
---@return string[] reasons why the players cannot play ranked with each other
function Leaderboard:rating_adjustment_approved(players)
  local reasons = {}
  local caveats = {}
  local both_players_are_placed = nil

  if self.consts.PLACEMENT_MATCHES_ENABLED then
    if self.players[players[1].userId] and self.players[players[1].userId].placement_done and self.players[players[2].userId] and self.players[players[2].userId].placement_done then
      both_players_are_placed = true
    elseif not (self.players[players[1].userId] and self.players[players[1].userId].placement_done) and not (self.players[players[2].userId] and self.players[players[2].userId].placement_done) then
      reasons[#reasons + 1] = "Neither player has finished enough placement matches against already ranked players"
    end
  else
    both_players_are_placed = true
  end
  if players[1].userId == players[2].userId then
    reasons[#reasons + 1] = "Players cannot use the same account"
  end

  local ratings = {}
  for k, v in ipairs(players) do
    if self.players[v.userId] then
      if not self.players[v.userId].placement_done and self.players[v.userId].placement_rating then
        ratings[k] = self.players[v.userId].placement_rating
      elseif self.players[v.userId].rating and self.players[v.userId].rating ~= 0 then
        ratings[k] = self.players[v.userId].rating
      else
        ratings[k] = self.consts.DEFAULT_RATING
      end
    else
      ratings[k] = self.consts.DEFAULT_RATING
    end
  end
  if math.abs(ratings[1] - ratings[2]) > self.consts.RATING_SPREAD_MODIFIER * self.consts.ALLOWABLE_RATING_SPREAD_MULTIPLIER then
    reasons[#reasons + 1] = "Players' ratings are too far apart"
  end

  local player_level_out_of_bounds_for_ranked = false
  for i = 1, 2 do
    if (players[i].level < self.consts.MIN_LEVEL_FOR_RANKED or players[i].level > self.consts.MAX_LEVEL_FOR_RANKED) then
      player_level_out_of_bounds_for_ranked = true
    end
  end
  if player_level_out_of_bounds_for_ranked then
    reasons[#reasons + 1] = "Only levels between " .. self.consts.MIN_LEVEL_FOR_RANKED .. " and " .. self.consts.MAX_LEVEL_FOR_RANKED .. " are allowed for ranked play."
  end
  if players[1].level ~= players[2].level then
    reasons[#reasons + 1] = "Levels don't match"
  end

  for i, player in ipairs(players) do
    if player:usesModifiedLevelData() then
      reasons[#reasons + 1] = player.name .. " uses modified level data"
    end
  end

  if players[1].inputMethod == "touch" or players[2].inputMethod == "touch" then
    reasons[#reasons + 1] = "Touch input is not currently allowed in ranked matches."
  end

  if reasons[1] then
    return false, reasons
  else
    if self.consts.PLACEMENT_MATCHES_ENABLED and not both_players_are_placed and ((self.players[players[1].userId] and self.players[players[1].userId].placement_done) or (self.players[players[2].userId] and self.players[players[2].userId].placement_done)) then
      caveats[#caveats + 1] = "Note: Rating adjustments for these matches will be processed when the newcomer finishes placement."
    end
    return true, caveats
  end
end

---@return table[] # the leaderboard with full information for saving internally
---@return table[] # the leaderboard with a reduced data set for saving in a publicly accessible location
function Leaderboard:toSheetData()
  local leaderboard_table = {}
  local public_leaderboard_table = {}
  leaderboard_table[#leaderboard_table + 1] = {
    "user_id", "user_name", "rating", "placement_done", "placement_rating", "ranked_games_played", "ranked_games_won", "last_login_time",
    "public_player_id", "last_ranked_game_time"
  }
  --excluding ranked_games_won for now because it doesn't track properly, and user_id because they are secret.
  public_leaderboard_table[#public_leaderboard_table + 1] = {
    "user_name", "rating", "ranked_games_played", "public_player_id", "last_ranked_game_date"
  }
  for user_id, v in pairs(self.players) do
    leaderboard_table[#leaderboard_table + 1] = {
      user_id, v.user_name, v.rating, tostring(v.placement_done or ""), v.placement_rating,
      v.ranked_games_played, v.ranked_games_won, v.last_login_time, v.public_player_id, v.last_ranked_game_time
    }
    -- only the day is published so the public file does not reveal when people play
    local lastRankedGameDate = getLastRankedGameDate(v.last_ranked_game_time)
    public_leaderboard_table[#public_leaderboard_table + 1] = {
      v.user_name, v.rating, v.ranked_games_played, v.public_player_id, lastRankedGameDate
    }
  end

  return leaderboard_table, public_leaderboard_table
end

return Leaderboard