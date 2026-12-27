local DateFormat = require("client.src.DateFormat")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local Time = require("common.lib.Time")
require("common.lib.timezones")

local EVENING = {year = 2026, month = 11, day = 17, hour = 21, min = 42}
local MORNING = {year = 2026, month = 11, day = 17, hour = 9, min = 7}

---@param actual any
---@param expected any
local function assertEqual(actual, expected)
  assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

-- Runs the test with the game's texts in the language, putting the language back afterwards
---@param code LanguageCode
---@param test fun()
local function inLanguage(code, test)
  local oldIndex = Localization.lang_index
  Localization.lang_index = tableUtils.indexOf(Localization:get_list_codes(), code)
  test()
  Localization.lang_index = oldIndex
end

local function testEnglishDatesUseNamesAndATwelveHourClock()
  inLanguage("EN", function()
    assertEqual(DateFormat.formatTime(EVENING), "9:42 PM")
    assertEqual(DateFormat.formatTime(MORNING), "9:07 AM")
    assertEqual(DateFormat.formatTime({hour = 0, min = 5}), "12:05 AM")
    assertEqual(DateFormat.formatTime({hour = 12, min = 0}), "12:00 PM")
    assertEqual(DateFormat.formatMonth(2026, 11), "November 2026")
  end)
  logger.trace("passed test testEnglishDatesUseNamesAndATwelveHourClock")
end

local function testEnglishDaysWithTheirYearWriteTheDayAsAnOrdinal()
  inLanguage("EN", function()
    assertEqual(DateFormat.formatDayWithYear(2026, 12, 5), "Dec 5th 2026")
    local ordinals = {[1] = "1st", [2] = "2nd", [3] = "3rd", [4] = "4th", [11] = "11th", [12] = "12th", [13] = "13th",
                      [21] = "21st", [22] = "22nd", [23] = "23rd", [24] = "24th", [30] = "30th", [31] = "31st"}
    for day, ordinal in pairs(ordinals) do
      assertEqual(DateFormat.formatDayWithYear(2025, 1, day), "Jan " .. ordinal .. " 2025")
    end
  end)
  inLanguage("JP", function()
    assertEqual(DateFormat.formatDayWithYear(2026, 12, 5), "2026年12月5日")
  end)
  inLanguage("GE", function()
    assertEqual(DateFormat.formatDayWithYear(2026, 12, 1), "1. Dez. 2026")
  end)
  logger.trace("passed test testEnglishDaysWithTheirYearWriteTheDayAsAnOrdinal")
end

local function testOtherLanguagesOrderTheDateTheirWayWithATwentyFourHourClock()
  inLanguage("JP", function()
    assertEqual(DateFormat.formatTime(MORNING), "09:07")
    assertEqual(DateFormat.formatMonth(2026, 11), "2026年11月")
  end)
  inLanguage("GE", function()
    assertEqual(DateFormat.formatTime(EVENING), "21:42")
    assertEqual(DateFormat.formatMonth(2026, 3), "März 2026")
  end)
  inLanguage("FR", function()
    assertEqual(DateFormat.formatDayWithYear(2026, 11, 17), "17 nov. 2026")
  end)
  logger.trace("passed test testOtherLanguagesOrderTheDateTheirWayWithATwentyFourHourClock")
end

local function testEveryLanguageNamesEveryMonth()
  for _, code in ipairs(Localization:get_list_codes()) do
    inLanguage(code, function()
      for month = 1, 12 do
        local day = DateFormat.formatDayWithYear(2026, month, 1)
        assert(not day:find("date_"), code .. " is missing a name in " .. day)
        assert(not DateFormat.formatMonth(2026, month):find("date_"), code .. " is missing " .. DateFormat.formatMonth(2026, month))
      end
      for day = 1, 31 do
        local dayWithYear = DateFormat.formatDayWithYear(2026, 1, day)
        assert(not dayWithYear:find("date_"), code .. " is missing a text in " .. dayWithYear)
      end
    end)
  end
  logger.trace("passed test testEveryLanguageNamesEveryMonth")
end

local function testALocalDateIsTheUtcTimeInThePlayersTimeZone()
  local time = os.time({year = 2026, month = 11, day = 17, hour = 21, min = 42, sec = 0})
  local date = DateFormat.toLocalDate(to_UTC(time))
  assertEqual(date.hour, 21)
  assertEqual(date.min, 42)
  assertEqual(date.day, 17)
  logger.trace("passed test testALocalDateIsTheUtcTimeInThePlayersTimeZone")
end

-- Returns how far the player's time zone is ahead of UTC at the time
---@param time integer
---@return number seconds
local function getOffset(time)
  local utcDate = Time.getDate("!*t", time)
  local localDate = Time.getDate("*t", time)
  localDate.isdst = false
  return os.difftime(os.time(localDate), os.time(utcDate))
end

-- A UTC time turns into a local time that turns back into it, in the hours around a change of daylight saving time too
local function testEachLocalTimeOfAYearTurnsBackIntoItsUtcTime()
  local start = os.time({year = 2026, month = 1, day = 1, hour = 0, min = 30})
  for hour = 0, 365 * 24 do
    local time = start + hour * 3600
    local utcTime = time - getOffset(time)
    local localTime = fromUTC(utcTime)
    assertEqual(localTime - getOffset(localTime), utcTime)
  end
  logger.trace("passed test testEachLocalTimeOfAYearTurnsBackIntoItsUtcTime")
end

logger.info("running DateFormatTests")
testEnglishDatesUseNamesAndATwelveHourClock()
testEnglishDaysWithTheirYearWriteTheDayAsAnOrdinal()
testOtherLanguagesOrderTheDateTheirWayWithATwentyFourHourClock()
testEveryLanguageNamesEveryMonth()
testALocalDateIsTheUtcTimeInThePlayersTimeZone()
testEachLocalTimeOfAYearTurnsBackIntoItsUtcTime()
