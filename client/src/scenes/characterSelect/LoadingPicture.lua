local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")

---@class LoadingPictureOptions : ImageContainerOptions
---@field player MatchParticipant

-- The theme's loading picture, shown while a player's character and stage load.
---@class LoadingPicture : ImageContainer
---@field player MatchParticipant
---@overload fun(options: LoadingPictureOptions): LoadingPicture
local LoadingPicture = class(
---@param self LoadingPicture
---@param options LoadingPictureOptions
function(self, options)
  self.player = options.player
  self:showLoading()
  self.player:connectSignal("hasLoadedChanged", self, self.showLoading)
end, ui.ImageContainer)
LoadingPicture.TYPE = "LoadingPicture"

---@param player MatchParticipant
---@param height number
---@return LoadingPicture
function LoadingPicture.create(player, height)
  local image = themes[config.theme].images.IMG_loading
  return LoadingPicture({player = player, image = image, layoutRules = {
    sizing = Layout.fixedSize(height * image:getWidth() / image:getHeight(), height)
  }})
end

function LoadingPicture:showLoading()
  self:setHiddenAndFloating(self.player.hasLoaded)
end

return LoadingPicture
