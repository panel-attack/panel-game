local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local OpponentList = require("client.src.scenes.characterSelect.OpponentList")

local GAP = 8
local HEADING_ROOM = 40

---@class NextMatchPanelOptions : UiElementOptions
---@field room BattleRoom
---@field host ServerRoomHost the room's
---@field setup MatchSetup
---@field width number
---@field mostHeight number

-- What an open room shows beside its player's column: what the next match waits for, over everyone else in the room.
---@class NextMatchPanel : UiElement
---@field options NextMatchPanelOptions
---@field shownStatus string
---@field heading MenuSectionHeading over the list
---@field opponentList OpponentList? nil while nobody else is in the room
---@overload fun(options: NextMatchPanelOptions): NextMatchPanel
local NextMatchPanel = class(
---@param self NextMatchPanel
---@param options NextMatchPanelOptions
function(self, options)
  self.options = options
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(options.width), vertical = Layout.fit(nil, options.mostHeight)})
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childGap", GAP)
  self.shownStatus = options.host:getStatus()
  self.heading = ui.MenuSectionHeading({text = self.shownStatus, translate = false, roomAbove = 0})
  self:addChild(self.heading)
  self:showPlayers()
  options.room:connectSignal("playersChanged", self, self.showPlayers)
end, ui.UiElement)
NextMatchPanel.TYPE = "NextMatchPanel"
NextMatchPanel.LEAST_HEIGHT = HEADING_ROOM + OpponentList.LEAST_HEIGHT

---@param players Player[]
---@param otherPlayers Player[]
---@return boolean # whether both have the same players in the same order
local function areSamePlayers(players, otherPlayers)
  if #players ~= #otherPlayers then
    return false
  end
  for i, player in ipairs(players) do
    if player ~= otherPlayers[i] then
      return false
    end
  end
  return true
end

-- Shows everyone else in the room, in the same list as long as they are the same players
function NextMatchPanel:showPlayers()
  local options = self.options
  local others = tableUtils.filter(options.room.players, function(player) return not player.isLocal end)
  local opponentList = self.opponentList
  local listed = {}
  if opponentList then
    listed = opponentList.options.players
  end
  if not areSamePlayers(others, listed) then
    if opponentList then
      opponentList:detach()
      self.opponentList = nil
    end
    if #others > 0 then
      self.opponentList = OpponentList({players = others, room = options.room, setup = options.setup, width = options.width,
                                        mostHeight = options.mostHeight - HEADING_ROOM, hasOnlyRows = true})
      self:addChild(self.opponentList)
    end
  end
end

-- Keeps the seconds until the next match up to date
function NextMatchPanel:updateSelf()
  local status = self.options.host:getStatus()
  if status ~= self.shownStatus then
    self.shownStatus = status
    self.heading.label:setText(status, nil, false)
  end
end

return NextMatchPanel
