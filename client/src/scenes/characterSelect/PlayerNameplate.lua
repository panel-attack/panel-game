local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local PingLabel = require("client.src.scenes.characterSelect.PingLabel")
local PlayerTexts = require("client.src.scenes.characterSelect.PlayerTexts")

local NAME_FONT_SIZE = 20
local LINE_FONT_SIZE = 13
local LINE_GAP = 10
local SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}

---@class PlayerNameplateOptions : UiElementOptions
---@field player Player
---@field room BattleRoom

-- A player's name over a small line on them, which ends with their ping in an online room.
---@class PlayerNameplate : UiElement
---@field nameLabel Label
---@field detailLabel Label
---@field pingLabel PingLabel? nil in an offline room
---@overload fun(options: PlayerNameplateOptions): PlayerNameplate
local PlayerNameplate = class(
---@param self PlayerNameplate
---@param options PlayerNameplateOptions
function(self, options)
  local player = options.player
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("layoutDirection", "topToBottom")
  self.nameLabel = ui.Label({text = PlayerTexts.getName(player), translate = false, fontSize = NAME_FONT_SIZE, shrinksToFit = true},
                            Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL)
  self:addChild(self.nameLabel)
  local line = ui.UiElement({layoutRules = {sizing = SIZING, childGap = LINE_GAP, childAlignment = Layout.CENTER_VERTICALLY}})
  self.detailLabel = ui.Label({text = "", translate = false, fontSize = LINE_FONT_SIZE, shrinksToFit = true},
                              Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  line:addChild(self.detailLabel)
  if options.room.online then
    self.pingLabel = PingLabel({player = player, fontSize = LINE_FONT_SIZE})
    line:addChild(self.pingLabel)
  end
  self:addChild(line)
  self:showDetail(nil)
end, ui.UiElement)
PlayerNameplate.TYPE = "PlayerNameplate"

---@param detail string? what the small line says before the ping, already translated, nil for nothing
function PlayerNameplate:showDetail(detail)
  self.detailLabel:setText(detail or "", nil, false)
  self.detailLabel:setHiddenAndFloating(detail == nil)
end

return PlayerNameplate
