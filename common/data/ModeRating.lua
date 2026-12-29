local class = require("common.lib.class")
local Time = require("common.lib.Time")
require("common.lib.mathExtensions")

---@class ModeRatingMessage
---@field rating integer
---@field rankedGamesPlayed integer?
---@field lastRankedGameDate string?

-- Returns a rating as players see it, a whole number
---@param rating number
---@return integer
local function getShownRating(rating)
  return math.round(rating)
end

-- A player's standing in one game mode, as the server tells it to the clients
---@class ModeRating
---@field rating integer a whole number
---@field rankedGamesPlayed integer?
---@field lastRankedGameDate string? the UTC day of the player's last ranked game as YYYY-MM-DD, nil for a player of no ranked
--- game since 2026-10-12
---@overload fun(options: {rating: number, rankedGamesPlayed: integer?, lastRankedGameDate: string?}): ModeRating
local ModeRating = class(
---@param self ModeRating
function(self, options)
  self.rating = getShownRating(options.rating)
  self.rankedGamesPlayed = options.rankedGamesPlayed
  self.lastRankedGameDate = options.lastRankedGameDate
end)

ModeRating.getShownRating = getShownRating

-- Returns how many days before the day their last ranked game was
---@param today UTCDate
---@return integer? # nil for a player of no ranked game since 2026-10-12
function ModeRating:getDaysSinceLastRankedGame(today)
  local lastRankedGameDate = Time.parseUTCDate(self.lastRankedGameDate)
  return lastRankedGameDate and Time.getDaysBetween(lastRankedGameDate, today)
end

---@return ModeRatingMessage
function ModeRating:toMessage()
  return {rating = self.rating, rankedGamesPlayed = self.rankedGamesPlayed, lastRankedGameDate = self.lastRankedGameDate}
end

---@param message ModeRatingMessage
---@return ModeRating
function ModeRating.fromMessage(message)
  return ModeRating(message)
end

return ModeRating
