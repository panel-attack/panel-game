local class = require("common.lib.class")
local ui = require("client.src.ui")
local GraphicsUtil = require("client.src.graphics.graphics_util")

---@class CharacterIconOptions : UiElementOptions
---@field player Player

-- The icon of the character a player picked, filling the element.
---@class CharacterIcon : UiElement
---@field player Player
---@overload fun(options: CharacterIconOptions): CharacterIcon
local CharacterIcon = class(
---@param self CharacterIcon
---@param options CharacterIconOptions
function(self, options)
  self.player = options.player
end, ui.UiElement)
CharacterIcon.TYPE = "CharacterIcon"

---@return love.Texture
function CharacterIcon:getImage()
  return characters[self.player.settings.selectedCharacterId].images.icon
end

function CharacterIcon:drawSelf()
  local image = self:getImage()
  GraphicsUtil.draw(image, 0, 0, 0, self.layoutRect.width / image:getWidth(), self.layoutRect.height / image:getHeight())
end

return CharacterIcon
