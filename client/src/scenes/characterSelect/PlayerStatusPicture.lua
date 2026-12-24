local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local PopInElement = require("client.src.scenes.characterSelect.PopInElement")

---@class PlayerStatusPictureOptions : UiElementOptions
---@field player MatchParticipant
---@field animator Animator
---@field readyHeight number? without it the READY picture is not shown
---@field loadingHeight number? without it the loading picture is not shown

-- The theme's loading picture while a player's character and stage load, then its READY picture, which pops in, once they are ready.
---@class PlayerStatusPicture : PopInElement
---@field player MatchParticipant
---@field animator Animator
---@field loadingPicture ImageContainer?
---@field readyPicture ImageContainer?
---@overload fun(options: PlayerStatusPictureOptions): PlayerStatusPicture
local PlayerStatusPicture = class(
---@param self PlayerStatusPicture
---@param options PlayerStatusPictureOptions
function(self, options)
  self.player = options.player
  self.animator = options.animator
  local images = themes[config.theme].images
  local function addPicture(image, height)
    if not height then
      return nil
    end
    local picture = ui.ImageContainer({image = image, layoutRules = {
      sizing = Layout.fixedSize(height * image:getWidth() / image:getHeight(), height)
    }})
    self:addChild(picture)
    return picture
  end
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self.loadingPicture = addPicture(images.IMG_loading, options.loadingHeight)
  self.readyPicture = addPicture(images.IMG_ready, options.readyHeight)
  self:showStatus()
  self.player:connectSignal("hasLoadedChanged", self, self.onStatusChanged)
  self.player:connectSignal("wantsReadyChanged", self, self.onStatusChanged)
end, PopInElement)
PlayerStatusPicture.TYPE = "PlayerStatusPicture"

function PlayerStatusPicture:showStatus()
  local hasLoaded = self.player.hasLoaded
  local loadingPicture, readyPicture = self.loadingPicture, self.readyPicture
  if loadingPicture then
    loadingPicture:setHiddenAndFloating(hasLoaded)
  end
  if readyPicture then
    readyPicture:setHiddenAndFloating(not (hasLoaded and self.player.settings.wantsReady))
  end
end

function PlayerStatusPicture:onStatusChanged()
  local readyPicture = self.readyPicture
  local wasReady = readyPicture and readyPicture.isVisible
  self:showStatus()
  if readyPicture and readyPicture.isVisible and not wasReady then
    self:popIn(self.animator)
  end
end

return PlayerStatusPicture
