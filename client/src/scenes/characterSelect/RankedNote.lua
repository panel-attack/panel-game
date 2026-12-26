local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")

local FONT_SIZE = 14
local PADDING = {left = 14, right = 14, top = 6, bottom = 6}
local LABEL_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}

---@class RankedNoteOptions : UiElementOptions
---@field room BattleRoom

-- Whether the room's next match is ranked, with every reason the server gives, where the players' own rows don't say it all: to a
-- spectator, who has no rows, and for a casual match with reasons.
---@class RankedNote : MenuCard
---@field room BattleRoom
---@field label Label
---@overload fun(options: RankedNoteOptions): RankedNote
local RankedNote = class(
---@param self RankedNote
---@param options RankedNoteOptions
function(self, options)
  self.room = options.room
  self:setLayoutRule("padding", PADDING)
  self.label = ui.Label({text = "", translate = false, fontSize = FONT_SIZE, wraps = true, layoutRules = {sizing = LABEL_SIZING}},
                        Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  self:addChild(self.label)
  self:refresh()
end, ui.MenuCard)
RankedNote.TYPE = "RankedNote"

---@param width number the note's
---@return number # how high it is with its whole text
function RankedNote:measureHeight(width)
  return self.label:measureContentHeight(width - PADDING.left - PADDING.right) + PADDING.top + PADDING.bottom
end

function RankedNote:refresh()
  local room = self.room
  local text = loc("ss_casual")
  if room.ranked then
    text = loc("ss_ranked")
  end
  local comments = room.rankedComments or ""
  if comments ~= "" then
    text = text .. ": " .. comments
  end
  self.label:setText(text, nil, false)
  local isCasualWithReasons = not room.ranked and comments ~= ""
  self:setHiddenAndFloating(not (room.spectating or isCasualWithReasons))
end

return RankedNote
