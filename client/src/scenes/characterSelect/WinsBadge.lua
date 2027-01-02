local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")

local SIZING = {horizontal = Layout.FIT, vertical = Layout.fixed(44)}
local PADDING = {left = 6, right = 6, top = 1, bottom = 0}

---@class WinsBadgeOptions : MenuItemBadgeOptions
---@field player MatchParticipant
---@field room BattleRoom

-- How many matches a player has won in the room, in the accent color while they have won more than anyone else in it.
---@class WinsBadge : MenuItemBadge
---@field player MatchParticipant
---@field room BattleRoom
---@overload fun(options: WinsBadgeOptions): WinsBadge
local WinsBadge = class(
---@param self WinsBadge
---@param options WinsBadgeOptions
function(self, options)
  self.player = options.player
  self.room = options.room
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("padding", PADDING)
  self:showWins()
  for _, participant in ipairs(options.room.players) do
    participant:connectSignal("winsChanged", self, self.showWins)
  end
  options.room:connectSignal("playersChanged", self, self.showWins)
end, ui.MenuItemBadge)
WinsBadge.TYPE = "WinsBadge"

---@param player MatchParticipant
---@param room BattleRoom
---@return WinsBadge
function WinsBadge.create(player, room)
  return WinsBadge({player = player, room = room, value = "", caption = loc("ss_win_count"), valueFontSize = 20})
end

-- Returns no least width, so the room at the badge's left and right is the same as over and under its texts
---@return number natural
---@return number smallest
function WinsBadge:measureContentWidth()
  return 0, 0
end

---@return boolean
function WinsBadge:isPlayerAhead()
  local wins = self.player:getWinCountForDisplay()
  return tableUtils.trueForAll(self.room.players, function(participant)
    return participant == self.player or participant:getWinCountForDisplay() < wins
  end)
end

function WinsBadge:showWins()
  self.label:setText(tostring(self.player:getWinCountForDisplay()), nil, false)
  if self:isPlayerAhead() then
    self.label:setTextColorName(Theme.TEXT_COLOR_NAMES.ACCENT)
  else
    self.label:setTextColorName(Theme.TEXT_COLOR_NAMES.NORMAL)
  end
end

return WinsBadge
