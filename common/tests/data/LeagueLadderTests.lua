local LeagueLadder = require("common.data.LeagueLadder")
local logger = require("common.lib.logger")

---@type LeagueRange[]
local RANGES = {
  {name = "Copper"},
  {name = "Bronze", minRating = 1125},
  {name = "Silver", minRating = 1275},
}

-- A rating is in the highest league whose lowest rating it reaches, and a league starts at its lowest rating
local function testARatingIsInTheLeagueItReaches()
  local ladder = LeagueLadder(RANGES)

  assert(ladder:getLeagueForRating(1124).name == "Copper", "1124 is in " .. ladder:getLeagueForRating(1124).name)
  assert(ladder:getLeagueForRating(1125).name == "Bronze", "1125 is in " .. ladder:getLeagueForRating(1125).name)
  assert(ladder:getLeagueForRating(5000).name == "Silver", "5000 is in " .. ladder:getLeagueForRating(5000).name)
  logger.trace("passed test testARatingIsInTheLeagueItReaches")
end

-- The lowest league has no lowest rating, so every rating below the next league's is in it
local function testEveryRatingBelowTheSecondLeagueIsInTheLowest()
  local ladder = LeagueLadder(RANGES)

  assert(ladder:getLeagueForRating(-5000).name == "Copper", "-5000 is in " .. ladder:getLeagueForRating(-5000).name)
  logger.trace("passed test testEveryRatingBelowTheSecondLeagueIsInTheLowest")
end

-- The ranges a ladder gives are the ranges it was made from, as plain data the server can send for a client to build
-- the same ladder
local function testALadderGivesTheRangesItWasMadeFrom()
  local ranges = LeagueLadder(RANGES):getRanges()

  assert(#ranges == #RANGES, "the ladder gives " .. #ranges .. " ranges")
  for i, range in ipairs(RANGES) do
    assert(ranges[i].name == range.name and ranges[i].minRating == range.minRating,
           "range " .. i .. " is " .. ranges[i].name .. " from " .. tostring(ranges[i].minRating))
    assert(getmetatable(ranges[i]) == nil, "range " .. i .. " is a League, not plain data")
  end
  logger.trace("passed test testALadderGivesTheRangesItWasMadeFrom")
end

testARatingIsInTheLeagueItReaches()
testEveryRatingBelowTheSecondLeagueIsInTheLowest()
testALadderGivesTheRangesItWasMadeFrom()
