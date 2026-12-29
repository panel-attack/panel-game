local ReplayDateGroup = require("client.src.ReplayDateGroup")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

-- A group has the days of its year, month or day, the last day of a month as the calendar has it
local function testAGroupHasItsDays()
  local leapFebruary = ReplayDateGroup.createContaining("month", 20240210)
  local first, last = leapFebruary:getDays()
  assertEqual(first, 20240201, "The first day")
  assertEqual(last, 20240229, "The last day")
  assert(leapFebruary:contains(20240229) and not leapFebruary:contains(20240301), "only the days of the month")
  assert(not leapFebruary:contains(nil), "a replay that doesn't say when is in no month")
  assertEqual(ReplayDateGroup.createContaining("year", 20240210):getTitle(), "2024", "A year's title")
  assertEqual(ReplayDateGroup.createContaining("day", nil):getTitle(), loc("rp_unknown_date"), "The title of no date")
  logger.trace("passed test testAGroupHasItsDays")
end

-- Two days are found as the year, month or day they are exactly the ends of
local function testTheEndsOfAGroupFindIt()
  assertEqual(assert(ReplayDateGroup.findExact(20260101, 20261231)).level, "year", "A whole year")
  assertEqual(assert(ReplayDateGroup.findExact(20261101, 20261130)).level, "month", "A whole month")
  assertEqual(assert(ReplayDateGroup.findExact(20261115, 20261115)).level, "day", "One day")
  assertEqual(ReplayDateGroup.findExact(20261101, 20261129), nil, "A part of a month")
  assertEqual(ReplayDateGroup.findExact(20261101, nil), nil, "No last day")
  logger.trace("passed test testTheEndsOfAGroupFindIt")
end

-- Replays split at the largest level they span more than one group of
local function testReplaysSplitAtTheLargestLevelTheySpan()
  assertEqual(ReplayDateGroup.findSplitLevel(20251231, 20260101), "year", "Two years")
  assertEqual(ReplayDateGroup.findSplitLevel(20261101, 20261231), "month", "Two months")
  assertEqual(ReplayDateGroup.findSplitLevel(20261101, 20261102), "day", "Two days")
  assertEqual(ReplayDateGroup.findSplitLevel(20261101, 20261101), nil, "One day")
  assertEqual(ReplayDateGroup.findSplitLevel(nil, 20261101), "year", "One without a date")
  local groups = ReplayDateGroup.createAllContaining("month", {20261115, 0, 20260102, 20261101})
  assertEqual(#groups, 3, "The groups")
  assert(groups[1]:isUnknown() and groups[2].key == 20260100 and groups[3].key == 20261100, "oldest first, after those of no date")
  logger.trace("passed test testReplaysSplitAtTheLargestLevelTheySpan")
end

logger.info("running ReplayDateGroupTests")
testAGroupHasItsDays()
testTheEndsOfAGroupFindIt()
testReplaysSplitAtTheLargestLevelTheySpan()
