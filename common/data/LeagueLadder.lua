local class = require("common.lib.class")
local League = require("common.data.League")

---@class LeagueRange
---@field name string
---@field minRating number? the lowest rating in the league, nil for the lowest league

-- The leagues online players are ranked into by their versus rating, built from the ranges the server sends at login
---@class LeagueLadder
---@field leagues League[] lowest first
---@overload fun(ranges: LeagueRange[]): LeagueLadder
local LeagueLadder = class(
---@param self LeagueLadder
function(self, ranges)
  assert(#ranges > 0, "a league ladder needs a league")
  self.leagues = {}
  for i, range in ipairs(ranges) do
    if i == 1 then
      assert(range.minRating == nil, "the lowest league " .. range.name .. " has a lowest rating")
    else
      assert(range.minRating and range.minRating > (ranges[i - 1].minRating or -math.huge),
             "the league " .. range.name .. " doesn't start above the league below it")
    end
    self.leagues[i] = League(range)
  end
end)

---@param rating number
---@return League # the highest league whose lowest rating the rating reaches
function LeagueLadder:getLeagueForRating(rating)
  local league = self.leagues[1]
  for i = 2, #self.leagues do
    if rating >= self.leagues[i].minRating then
      league = self.leagues[i]
    end
  end
  return league
end

---@param rating number? a player's rating, nil for a player without one
---@return string? # the name of the rating's league, nil without a rating
function LeagueLadder:getLeagueName(rating)
  if rating then
    return self:getLeagueForRating(rating).name
  end
end

---@return LeagueRange[] # the ranges the ladder was built from, lowest first, as plain data to send
function LeagueLadder:getRanges()
  local ranges = {}
  for i, league in ipairs(self.leagues) do
    ranges[i] = {name = league.name, minRating = league.minRating}
  end
  return ranges
end

return LeagueLadder
