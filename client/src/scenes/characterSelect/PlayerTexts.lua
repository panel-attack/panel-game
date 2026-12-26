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

-- Returns how many of their placement matches a player in placement has played, such as "3/30", nil for any other player. The
-- server sends it as a sentence, "3/30 placement matches played.", in the place of their rating.
---@param player Player
---@return string?
function PlayerTexts.getPlacementProgress(player)
  if not player.rating or player.league or not player:isInPlacement() then
    return nil
  end
  local text = tostring(player.rating)
  return text:match("%d+/%d+") or text
end

-- Returns the player's rating with how the last match changed it, or their placement progress, nil for a player without a rating
---@param player Player
---@return string?
function PlayerTexts.getRatingText(player)
  if not player.rating then
    return nil
  end
  local text = tostring(player.rating)
  local progress = PlayerTexts.getPlacementProgress(player)
  if progress then
    text = loc("ss_provisional") .. " " .. progress
  end
  local change = PlayerTexts.getRatingChange(player)
  if change then
    text = text .. " " .. change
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
