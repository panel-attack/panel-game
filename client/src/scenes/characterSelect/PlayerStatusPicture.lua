local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local PopInElement = require("client.src.scenes.characterSelect.PopInElement")

---@class PlayerStatusPictureOptions : UiElementOptions
---@field player MatchParticipant
---@field animator Animator
---@field readyHeight number
---@field loadingHeight number

-- The theme's loading picture while a player's character and stage load, then its READY picture, which pops in, once they are ready.
---@class PlayerStatusPicture : PopInElement
---@field player MatchParticipant
---@field animator Animator
---@field loadingPicture ImageContainer
---@field readyPicture ImageContainer
---@overload fun(options: PlayerStatusPictureOptions): PlayerStatusPicture
local PlayerStatusPicture = class(
---@param self PlayerStatusPicture
---@param options PlayerStatusPictureOptions
function(self, options)
  self.player = options.player
  self.animator = options.animator
  local images = themes[config.theme].images
  local function createPicture(image, height)
    return ui.ImageContainer({image = image, layoutRules = {
      sizing = Layout.fixedSize(height * image:getWidth() / image:getHeight(), height)
    }})
  end
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self.loadingPicture = createPicture(images.IMG_loading, options.loadingHeight)
  self.readyPicture = createPicture(images.IMG_ready, options.readyHeight)
  self:addChild(self.loadingPicture)
  self:addChild(self.readyPicture)
  self:showStatus()
  self.player:connectSignal("hasLoadedChanged", self, self.onStatusChanged)
  self.player:connectSignal("wantsReadyChanged", self, self.onStatusChanged)
end, PopInElement)
PlayerStatusPicture.TYPE = "PlayerStatusPicture"

function PlayerStatusPicture:showStatus()
  local hasLoaded = self.player.hasLoaded
  self.loadingPicture:setHiddenAndFloating(hasLoaded)
  self.readyPicture:setHiddenAndFloating(not (hasLoaded and self.player.settings.wantsReady))
end

function PlayerStatusPicture:onStatusChanged()
  local wasReady = self.readyPicture.isVisible
  self:showStatus()
  if self.readyPicture.isVisible and not wasReady then
    self:popIn(self.animator)
  end
end

return PlayerStatusPicture
