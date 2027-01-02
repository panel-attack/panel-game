local class = require("common.lib.class")
local LevelPresets = require("common.data.LevelPresets")

-- Has everyone in a room play the level they chose.
---@class ChosenLevelRule : LevelRule
---@overload fun(): ChosenLevelRule
local ChosenLevelRule = class(function(self) end)

ChosenLevelRule.isLevelChosen = true

-- Returns the level data the player plays with
---@param player ServerPlayer
---@return LevelData
function ChosenLevelRule:createLevelData(player)
  return player.levelData or LevelPresets.getModern(player.level)
end

-- Returns the number shown as the player's level or difficulty
---@param player ServerPlayer
---@return integer
function ChosenLevelRule:getShownLevel(player)
  return player.level
end

-- Returns nil, as nobody has a boost
---@return nil
function ChosenLevelRule:getBoost()
  return nil
end

-- Does nothing, as a match changes no player's choice
function ChosenLevelRule:onMatchEnded()
end

return ChosenLevelRule
