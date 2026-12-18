local Time = require("common.lib.Time")
local logger = require("common.lib.logger")
local assertEqual = require("common.tests.TestUtils").assertEqual

-- A UTC date as YYYY-MM-DD reads as its year, month and day, and other text reads as no date
local function testAUTCDateReadsAsItsDay()
  local date = Time.parseUTCDate("2026-03-07")
  assert(date and date.year == 2026 and date.month == 3 and date.day == 7, "2026-03-07 is the 7th of March 2026")
  assert(Time.parseUTCDate("2026-3") == nil, "a part of a date is no date")
  assert(Time.parseUTCDate("") == nil, "no text is no date")
  assert(Time.parseUTCDate(nil) == nil, "nothing is no date")
  logger.trace("passed test testAUTCDateReadsAsItsDay")
end

-- The days between two dates count each midnight passed, over a month's end, a year's end, a leap day and a daylight saving
-- change
local function testTheDaysBetweenCountEachMidnight()
  local function daysBetween(earlier, later)
    return Time.getDaysBetween(Time.parseUTCDate(earlier) --[[@as UTCDate]], Time.parseUTCDate(later) --[[@as UTCDate]])
  end
  assertEqual(daysBetween("2026-03-07", "2026-03-07"), 0, "The days within a day")
  assertEqual(daysBetween("2025-12-31", "2026-01-01"), 1, "The days over a year's end")
  assertEqual(daysBetween("2024-02-28", "2024-03-01"), 2, "The days over a leap day")
  assertEqual(daysBetween("2026-03-01", "2026-03-31"), 30, "The days over March's daylight saving change")
  assertEqual(daysBetween("2026-10-20", "2026-11-10"), 21, "The days over November's daylight saving change")
  logger.trace("passed test testTheDaysBetweenCountEachMidnight")
end

-- Today is the UTC date of now
local function testTodayIsTheUTCDateOfNow()
  local today = Time.getUTCToday()
  assertEqual(string.format("%04d-%02d-%02d", today.year, today.month, today.day), os.date("!%Y-%m-%d"), "Today")
  logger.trace("passed test testTodayIsTheUTCDateOfNow")
end

testAUTCDateReadsAsItsDay()
testTheDaysBetweenCountEachMidnight()
testTodayIsTheUTCDateOfNow()
