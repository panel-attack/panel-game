local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")

local SEPARATOR = "  ·  "

-- Writes what the character select screen says about a player.
---@class PlayerTexts
local PlayerTexts = {}

---@param parts string[]
---@return string
function PlayerTexts.join(parts)
  return table.concat(parts, SEPARATOR)
end

---@param player Player
---@return string? # how the last match changed the player's rating, nil where it didn't
function PlayerTexts.getRatingChange(player)
  local ratingDiff = player:getRatingDiff()
  if ratingDiff ~= 0 then
    return string.format("(%+d)", ratingDiff)
  end
end

-- Returns the player's rating with how the last match changed it, nil for a player without a rating. The rating of a player in
-- placement is a sentence from the server, such as "3/30 placement matches played.", of which only the count is shown.
---@param player Player
---@return string?
function PlayerTexts.getRatingText(player)
  if not player.rating then
    return nil
  end
  local text = tostring(player.rating)
  if not player.league and player:isInPlacement() then
    text = loc("ss_provisional") .. " " .. (text:match("%d+/%d+") or text)
  end
  local change = PlayerTexts.getRatingChange(player)
  if change then
    text = text .. " " .. change
  end
  return text
end

-- Returns the text after the name of the player's league, or as it is for a player without a league
---@param player Player
---@param text string?
---@return string?
function PlayerTexts.addLeague(player, text)
  local league = player.league
  if league and text then
    return league.name .. " " .. text
  end
  return text
end

-- Returns the player's win rate, after the text on their rating if there is one
---@param player Player
---@param ratingText string?
---@return string[]
function PlayerTexts.listStats(player, ratingText)
  local stats = {ratingText}
  stats[#stats + 1] = loc("ss_winrate") .. " " .. player.winrate .. "%"
  return stats
end

-- Returns the speed and difficulty of a player on classic, nil for one on a modern level
---@param player Player
---@return string?
function PlayerTexts.getClassicText(player)
  local settings = player.settings
  if settings.style ~= GameModes.Styles.CLASSIC then
    return nil
  end
  return loc("rp_speed_difficulty", settings.speed, loc(LevelPresets.CLASSIC_DIFFICULTY_NAME_KEYS[settings.difficulty]))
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
