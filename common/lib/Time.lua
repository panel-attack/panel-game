local SECONDS_PER_DAY = 24 * 60 * 60

-- A calendar day of UTC
---@class UTCDate
---@field year integer
---@field month integer
---@field day integer

-- Days of the UTC calendar: today's, one written as YYYY-MM-DD, and how many days lie between two
local Time = {}

---@return UTCDate
function Time.getUTCToday()
  local now = os.date("!*t") --[[@as osdate]]
  return {year = now.year, month = now.month, day = now.day}
end

---@param text string? the day as YYYY-MM-DD
---@return UTCDate? # nil when the text isn't a day
function Time.parseUTCDate(text)
  local year, month, day = (text or ""):match("^(%d+)-(%d+)-(%d+)$")
  if not year then
    return nil
  end
  return {year = tonumber(year), month = tonumber(month), day = tonumber(day)} --[[@as UTCDate]]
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
