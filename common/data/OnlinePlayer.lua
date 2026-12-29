local class = require("common.lib.class")
local ModeRating = require("common.data.ModeRating")

---@class OnlinePlayerMessage
---@field publicPlayerID PublicPlayerID
---@field name string
---@field ratings table<GameModeID, ModeRatingMessage>

-- A player of the server as the clients know them: their public ID, their name and their rating in each mode they have one in
---@class OnlinePlayer
---@field publicPlayerID PublicPlayerID
---@field name string
---@field ratings table<GameModeID, ModeRating>
---@overload fun(publicPlayerID: PublicPlayerID, name: string, ratings: table<GameModeID, ModeRating>): OnlinePlayer
local OnlinePlayer = class(
---@param self OnlinePlayer
function(self, publicPlayerID, name, ratings)
  self.publicPlayerID = publicPlayerID
  self.name = name
  self.ratings = ratings
end)

---@param gameModeId GameModeID
---@return ModeRating? # nil when the player has no rating in the mode
function OnlinePlayer:getRating(gameModeId)
  return self.ratings[gameModeId]
end

---@return OnlinePlayerMessage
function OnlinePlayer:toMessage()
  local ratings = {}
  for gameModeId, rating in pairs(self.ratings) do
    ratings[gameModeId] = rating:toMessage()
  end
  return {publicPlayerID = self.publicPlayerID, name = self.name, ratings = ratings}
end

---@param message OnlinePlayerMessage
---@return OnlinePlayer
function OnlinePlayer.fromMessage(message)
  local ratings = {}
  for gameModeId, rating in pairs(message.ratings) do
    ratings[gameModeId] = ModeRating.fromMessage(rating)
  end
  return OnlinePlayer(message.publicPlayerID, message.name, ratings)
end

return OnlinePlayer
