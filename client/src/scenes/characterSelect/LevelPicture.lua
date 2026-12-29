local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")

local SIZE = 28

---@class LevelPictureOptions : ImageContainerOptions
---@field player Player

-- The picture of a player's level, hidden while they play a classic difficulty.
---@class LevelPicture : ImageContainer
---@field player Player
---@overload fun(options: LevelPictureOptions): LevelPicture
local LevelPicture = class(
---@param self LevelPicture
---@param options LevelPictureOptions
function(self, options)
  self.player = options.player
  self:showLevel()
  self.player:connectSignal("levelChanged", self, self.showLevel)
  self.player:connectSignal("styleChanged", self, self.showLevel)
end, ui.ImageContainer)
LevelPicture.TYPE = "LevelPicture"

---@param level integer
---@return love.Texture
local function getImage(level)
  return themes[config.theme].images.IMG_levels[level]
end

---@param player Player
---@return LevelPicture
function LevelPicture.create(player)
  return LevelPicture({player = player, image = getImage(player.settings.level), layoutRules = {sizing = Layout.fixedSize(SIZE, SIZE)}})
end

function LevelPicture:showLevel()
  local settings = self.player.settings
  self:setImage(getImage(settings.level), SIZE, SIZE)
  self:setHiddenAndFloating(settings.style == GameModes.Styles.CLASSIC)
end

return LevelPicture
