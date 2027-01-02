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

-- What an open room shows beside its player's column: what the next match waits for, over the results of the last one,
-- or over everyone else in the room while there are none or more players are needed.
---@class NextMatchPanel : UiElement
---@field options NextMatchPanelOptions
---@field shownStatus string
---@field heading MenuSectionHeading? over the list, nil while the results show
---@field opponentList OpponentList? nil while the results show or nobody else is in the room
---@field resultsTable MatchResultsTable? nil while the list shows
---@overload fun(options: NextMatchPanelOptions): NextMatchPanel
local NextMatchPanel = class(
---@param self NextMatchPanel
---@param options NextMatchPanelOptions
function(self, options)
  self.options = options
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(options.width), vertical = Layout.fit(nil, options.mostHeight)})
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childGap", GAP)
  self:showRoom()
  options.room:connectSignal("playersChanged", self, self.showRoom)
  options.room:connectSignal("lastResultsChanged", self, self.showRoom)
end, ui.UiElement)
NextMatchPanel.TYPE = "NextMatchPanel"

-- Shows the results or the list, whichever the room has now
function NextMatchPanel:showRoom()
  local room, host = self.options.room, self.options.host
  self.shownStatus = host:getStatus()
  if room.lastResults and not host:isWaitingForPlayers() then
    self:showResults(room.lastResults)
  else
    self:showPlayers()
  end
end

function NextMatchPanel:clear()
  while #self.children > 0 do
    self.children[1]:detach()
  end
  self.heading, self.opponentList, self.resultsTable = nil, nil, nil
end

-- Shows the results with the boosts the server last told, in the same table as long as they are of the same match
---@param results MatchResults
function NextMatchPanel:showResults(results)
  local resultsTable = self.resultsTable
  if not resultsTable or resultsTable.results ~= results then
    self:clear()
    resultsTable = ui.MatchResultsTable({results = results, title = self.shownStatus, width = self.options.width,
                                              mostHeight = self.options.mostHeight})
    self.resultsTable = resultsTable
    self:addChild(resultsTable)
  end
  local boosts = {}
  for _, player in ipairs(self.options.room.players) do
    boosts[player.publicId] = self.options.host:getNextBoost(player)
  end
  resultsTable:setNextBoosts(boosts)
  self:showStatus()
end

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
  if not self.heading or not areSamePlayers(others, listed) then
    self:clear()
    self.heading = ui.MenuSectionHeading({text = self.shownStatus, translate = false, roomAbove = 0})
    self:addChild(self.heading)
    if #others > 0 then
      self.opponentList = OpponentList({players = others, room = options.room, setup = options.setup, width = options.width,
                                        mostHeight = options.mostHeight - HEADING_ROOM, hasOnlyRows = true})
      self:addChild(self.opponentList)
    end
  end
  self:showStatus()
end

function NextMatchPanel:showStatus()
  local heading, resultsTable = self.heading, self.resultsTable
  if resultsTable then
    resultsTable:setTitle(self.shownStatus)
  elseif heading then
    heading.label:setText(self.shownStatus, nil, false)
  end
end

-- Takes over how far the bars of the panel it replaces have grown
---@param previous NextMatchPanel
function NextMatchPanel:showSameAs(previous)
  local resultsTable, previousTable = self.resultsTable, previous.resultsTable
  if resultsTable and previousTable then
    resultsTable.secondsShown = previousTable.secondsShown
  end
end

-- Keeps the seconds until the next match up to date
function NextMatchPanel:updateSelf()
  local status = self.options.host:getStatus()
  if status ~= self.shownStatus then
    self.shownStatus = status
    self:showStatus()
  end
end

return NextMatchPanel
