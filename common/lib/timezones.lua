-- Compute the difference in seconds between local time and UTC.
local function get_timezone()
  local now = os.time()
  ---@diagnostic disable-next-line: param-type-mismatch
  return os.difftime(now, os.time(os.date("!*t", now)))
end
local timezone = get_timezone()

-- Return a timezone string in ISO 8601:2000 standard form (+hhmm or -hhmm)
local function get_tzoffset(timezone)
  local h, m = math.modf(timezone / 3600)
  return string.format("%+.4d", 100 * h + 60 * m)
end

--[[ debugging
for _, tz in ipairs(arg) do
  if tz == '-' then
    tz = timezone
  else
    tz = 0 + tz
  end
  print(tz, get_tzoffset(tz))
end
--]]
-- return the timezone offset in seconds, as it was on the time given by ts
-- Eric Feliksik
local function get_timezone_offset(ts)
  local utcdate = os.date("!*t", ts)
  local localdate = os.date("*t", ts)
  localdate.isdst = false -- this is the trick
---@diagnostic disable-next-line: param-type-mismatch
  return os.difftime(os.time(localdate), os.time(utcdate))
end
local currentTimeZoneOffset = get_timezone_offset(os.time())

---@param time_to_convert integer
---@return integer
function to_UTC(time_to_convert)
  return time_to_convert + -1 * currentTimeZoneOffset
end

-- Returns the local time of a time to_UTC converted, with the offset of its own date so it keeps its daylight saving time. A UTC time
-- can fall on the other side of a change of it, so the offset is the one at the local time the first offset gives.
---@param utcTime integer
---@return integer
function fromUTC(utcTime)
  return utcTime + get_timezone_offset(utcTime + get_timezone_offset(utcTime))
end
