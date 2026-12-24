require("common.lib.timezones")
local Time = require("common.lib.Time")

-- Writes dates and times in the game's language, whose texts name the months, put a date's parts in their order
-- and say whether its clock counts 12 or 24 hours. The system's own date names follow the system's language, not the game's.
local DateFormat = {}

-- Returns the date and time of the UTC time in the player's time zone
---@param utcTime integer
---@return CalendarDate
function DateFormat.toLocalDate(utcTime)
  return Time.getDate("*t", fromUTC(utcTime))
end

-- Returns the day of the month as an ordinal, as "1st", "12th" or "23rd" in English
---@param day integer
---@return string
local function formatOrdinalDay(day)
  local lastDigit = day % 10
  if (day < 11 or day > 13) and lastDigit >= 1 and lastDigit <= 3 then
    return loc("date_ordinal_" .. lastDigit, day)
  end
  return loc("date_ordinal_other", day)
end

-- Returns the day with its month shortened and its year, the day as an ordinal, as "Dec 5th 2026"
---@param year integer
---@param month integer
---@param day integer
---@return string
function DateFormat.formatDayWithYear(year, month, day)
  return loc("date_day_year", loc("date_month_short_" .. month), formatOrdinalDay(day), year, month)
end

-- Returns the date's time of day, as "9:42 PM" on a 12 hour clock or "21:42" on a 24 hour one
---@param date {hour: integer, min: integer}
---@return string
function DateFormat.formatTime(date)
  local minutes = string.format("%02d", date.min)
  if loc("date_clock_hours") == "12" then
    local hour = (date.hour - 1) % 12 + 1
    return loc("date_time", hour, minutes, loc(date.hour < 12 and "date_am" or "date_pm"))
  end
  return loc("date_time", string.format("%02d", date.hour), minutes, "")
end

-- Returns the month's name and year, as "November 2026"
---@param year integer
---@param month integer
---@return string
function DateFormat.formatMonth(year, month)
  return loc("date_month_year", loc("date_month_" .. month), year, month)
end

return DateFormat
