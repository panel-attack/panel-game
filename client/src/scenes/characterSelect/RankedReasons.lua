local LONGEST_ON_ROW = 40

-- Reads the server's reasons for a match being ranked or casual.
---@class RankedReasons
local RankedReasons = {}

---@param comments string? the server's reasons, one a line
---@return string[]
function RankedReasons.split(comments)
  local reasons = {}
  for reason in (comments or ""):gmatch("[^\n]+") do
    reasons[#reasons + 1] = reason
  end
  return reasons
end

---@param reason string
---@return boolean # whether it is short enough to read on a player's ranked row
function RankedReasons.canFitOnRow(reason)
  return #reason <= LONGEST_ON_ROW
end

return RankedReasons
