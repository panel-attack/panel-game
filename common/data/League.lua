local class = require("common.lib.class")

-- One league of the ladder online players are ranked into by their versus rating
---@class League
---@field name string
---@field minRating number? the lowest rating in the league, nil for the lowest league, which has no lowest rating
---@overload fun(range: LeagueRange): League
local League = class(
---@param self League
function(self, range)
  self.name = range.name
  self.minRating = range.minRating
end)

return League
