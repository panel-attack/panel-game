local SECONDS_PER_DAY = 24 * 60 * 60

-- A calendar day of UTC
---@class UTCDate
---@field year integer
---@field month integer
---@field day integer

-- The parts of a date and its time of day
---@class CalendarDate : osdate
---@field year integer
---@field month integer
---@field day integer
---@field hour integer
---@field min integer
---@field sec integer

-- Dates and times: a time's parts and text, and days of the UTC calendar: today's, one written as YYYY-MM-DD, and how many days
-- lie between two
local Time = {}

---@type fun(format: "*t"|"!*t", time: number?): CalendarDate the time's date, now's when nil: local for "*t", UTC for "!*t"
Time.getDate = os.date

---@type fun(format: string, time: number?): string the time written as the format says, now when nil
Time.formatDate = os.date

-- Returns the number a part of a written date is
---@param digits string
---@return integer
function Time.parseDatePart(digits)
  return math.floor(assert(tonumber(digits)))
end

---@return UTCDate
function Time.getUTCToday()
  local now = Time.getDate("!*t")
  return {year = now.year, month = now.month, day = now.day}
end

---@param text string? the day as YYYY-MM-DD
---@return UTCDate? # nil when the text isn't a day
function Time.parseUTCDate(text)
  local year, month, day = (text or ""):match("^(%d+)-(%d+)-(%d+)$")
  if not year then
    return nil
  end
  return {year = Time.parseDatePart(year), month = Time.parseDatePart(month), day = Time.parseDatePart(day)}
end

-- Returns how many midnights lie between the two days. os.time reads a date as local time, so each day is read at noon: a
-- daylight saving change moves noon by an hour, which the rounding takes away.
---@param earlierDate UTCDate
---@param laterDate UTCDate
---@return integer
function Time.getDaysBetween(earlierDate, laterDate)
  local earlierNoon = os.time({year = earlierDate.year, month = earlierDate.month, day = earlierDate.day, hour = 12})
  local laterNoon = os.time({year = laterDate.year, month = laterDate.month, day = laterDate.day, hour = 12})
  return math.floor((laterNoon - earlierNoon) / SECONDS_PER_DAY + 0.5)
end

return Time
