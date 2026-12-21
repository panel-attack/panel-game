local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")

local ICON_ROOM = 3

---@class PingLabelOptions : UiElementOptions
---@field player Player
---@field fontSize integer

-- A player's recent average ping, in the warning color beside the theme's warning picture while it makes rollback likely.
---@class PingLabel : UiElement
---@field player Player
---@field ping PingSummary? the one shown
---@field icon ImageContainer
---@field label Label
---@overload fun(options: PingLabelOptions): PingLabel
local PingLabel = class(
---@param self PingLabel
---@param options PingLabelOptions
function(self, options)
  self.player = options.player
  self:setLayoutRule("childGap", 4)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  local iconSize = options.fontSize + ICON_ROOM
  self.icon = ui.ImageContainer({image = GAME.theme.images.IMG_connectionWarning,
                                 layoutRules = {sizing = Layout.fixedSize(iconSize, iconSize)}})
  self.label = ui.Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = options.fontSize,
                         textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
  self:addChild(self.icon)
  self:addChild(self.label)
  self:showPing(GAME.netClient:pingOf(self.player.publicId))
end, ui.UiElement)
PingLabel.TYPE = "PingLabel"

---@param ping PingSummary? nil before it is measured
function PingLabel:showPing(ping)
  self.ping = ping
  local isSlow = ui.ConnectionWarning.rollbackLikely(ping)
  self.icon:setHiddenAndFloating(not isSlow)
  if ping then
    self.label:setText(loc("ss_ping_average", ping.average), nil, false)
  else
    self.label:setText("", nil, false)
  end
  if isSlow then
    self.label.textColor = ui.ConnectionWarning.WARNING_COLOR
  else
    self.label:setTextColorName(Theme.TEXT_COLOR_NAMES.SUBTITLE)
  end
end

-- Follows the pings the server sends, which no signal tells of
function PingLabel:updateSelf()
  local ping = GAME.netClient:pingOf(self.player.publicId)
  if ping ~= self.ping then
    self:showPing(ping)
  end
end

return PingLabel
