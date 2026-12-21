local ReplayTextFormatter = require("client.src.ReplayTextFormatter")
local GameModes = require("common.data.GameModes")

local SEPARATOR = "  ·  "

-- Writes what the character select screen says about a player.
---@class PlayerTexts
local PlayerTexts = {}

---@param parts string[]
---@return string
function PlayerTexts.join(parts)
  return table.concat(parts, SEPARATOR)
end

-- Returns the player's league and rating with how the last match changed it, nil for a player without a rating. The rating of a
-- player in placement is a sentence from the server, such as "3/30 placement matches played.", of which only the count is shown.
---@param player Player
---@return string?
function PlayerTexts.getRatingText(player)
  if not player.rating then
    return nil
  end
  local text = tostring(player.rating)
  if player.league then
    text = player.league.name .. " " .. text
  elseif player:isInPlacement() then
    text = loc("ss_provisional") .. " " .. (text:match("%d+/%d+") or text)
  end
  local ratingDiff = player:getRatingDiff()
  if ratingDiff ~= 0 then
    text = text .. string.format(" (%+d)", ratingDiff)
  end
  return text
end

-- Returns the player's wins and win rate, after their rating online
---@param player MatchParticipant
---@param isOnline boolean
---@return string
function PlayerTexts.getStatsText(player, isOnline)
  local parts = {}
  if isOnline then
    ---@cast player Player
    parts[1] = PlayerTexts.getRatingText(player)
  end
  parts[#parts + 1] = loc("ss_wins") .. " " .. player:getWinCountForDisplay()
  parts[#parts + 1] = loc("ss_winrate") .. " " .. player.winrate .. "%"
  return PlayerTexts.join(parts)
end

-- Returns the speed and difficulty of a player on classic, nil for one on a modern level
---@param player Player
---@return string?
function PlayerTexts.getClassicText(player)
  local settings = player.settings
  if settings.style ~= GameModes.Styles.CLASSIC then
    return nil
  end
  return loc("rp_speed_difficulty", settings.speed, loc(ReplayTextFormatter.DIFFICULTY_NAMES[settings.difficulty]))
end

-- Returns the player's name, or their number for one who hasn't picked a name
---@param player MatchParticipant
---@return string
function PlayerTexts.getName(player)
  if player.name == nil or player.name == "" then
    return loc("player_n", player.playerNumber)
  end
  return player.name
end

return PlayerTexts
