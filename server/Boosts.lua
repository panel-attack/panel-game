local class = require("common.lib.class")
local BoostRule = require("common.data.BoostRule")
local JsonSafePrecision = require("common.data.JsonSafePrecision")
local logger = require("common.lib.logger")

-- What a player did in a match, with their name for the log
---@class NamedPlayerPerformance : PlayerPerformance
---@field name string

-- The boosts of everyone who played, which every match moves toward one the players would all do equally well in.
-- As they are part of a match, they settle once they make up for the difference in strength.
---@class Boosts
---@field package persistence Persistence
---@field package boostsByPlayer table<PublicPlayerID, Boost>
---@overload fun(persistence: Persistence): Boosts
local Boosts = class(
---@param self Boosts
---@param persistence Persistence
function(self, persistence)
  self.persistence = persistence
  self.boostsByPlayer = {}
end)

-- Returns the player's boost, which changes nothing if they have never played
---@param publicPlayerID PublicPlayerID
---@return Boost
function Boosts:getBoost(publicPlayerID)
  local boost = self.boostsByPlayer[publicPlayerID]
  if not boost then
    boost = self.persistence.getBoost(publicPlayerID) or {healthMultiplier = 1, attackMultiplier = 1}
    self.boostsByPlayer[publicPlayerID] = boost
  end
  return boost
end

-- Returns the player's boost as it is now, to be sent to clients
---@param publicPlayerID PublicPlayerID
---@return Boost
function Boosts:createBoostToSend(publicPlayerID)
  local boost = self:getBoost(publicPlayerID)
  return {
    healthMultiplier = JsonSafePrecision.toSafePrecision(boost.healthMultiplier),
    attackMultiplier = JsonSafePrecision.toSafePrecision(boost.attackMultiplier),
  }
end

-- Adjusts everyone's boost to how they did compared with the average player of the match
---@param performances table<PublicPlayerID, NamedPlayerPerformance>
function Boosts:adjustToMatch(performances)
  local averageFrames, averageAttackRate = BoostRule.getAverages(performances)
  for publicPlayerID, performance in pairs(performances) do
    local boost = self:getBoost(publicPlayerID)
    local adjusted = BoostRule.adjustBoost(boost, performance, averageFrames, averageAttackRate)
    local isSameHealth = adjusted.healthMultiplier == boost.healthMultiplier
    if not isSameHealth or adjusted.attackMultiplier ~= boost.attackMultiplier then
      self.boostsByPlayer[publicPlayerID] = adjusted
      self.persistence.persistBoost(publicPlayerID, adjusted)
      logger.info(string.format("Boost of %s is now %.2f times the health and %.2f times the attacks", performance.name,
                                adjusted.healthMultiplier, adjusted.attackMultiplier))
    end
  end
end

return Boosts
