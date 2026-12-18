local class = require("common.lib.class")
local ReplayFilterEditor = require("client.src.scenes.replayBrowser.ReplayFilterEditor")
local ReplaySearchField = require("client.src.scenes.replayBrowser.ReplaySearchField")

local MOST_PLAYERS = 200
local TYPING_HINT_ACTIONS = {"typingDone"}

-- Sets the players of a search's filter: a field narrowing the names, then the players in its folder, checked when in use
---@class ReplayPlayerEditor : ReplayFilterEditor
---@field player ReplayPlayer? the player whose pill opened it, whom its Remove row takes out
---@field searchField ReplaySearchField
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterEditorOptions): ReplayPlayerEditor
local ReplayPlayerEditor = class(
---@param self ReplayPlayerEditor
---@param browser ReplayBrowserScene
---@param options ReplayFilterEditorOptions
function(self, browser, options)
  self.player = options.player
  self.searchField = ReplaySearchField({typingHintActions = TYPING_HINT_ACTIONS, onTextChange = function()
    self:refresh()
  end})
end, ReplayFilterEditor)

---@return string
function ReplayPlayerEditor:getRowsHeading()
  return loc("rp_player_hint")
end

---@return ReplayBrowserRow?
function ReplayPlayerEditor:getStartingRow()
  return self.searchField.row
end

---@return ReplayBrowserRow[]
function ReplayPlayerEditor:createRows()
  local rows = ReplayFilterEditor.createRows(self)
  table.insert(rows, 1, self.searchField.row)
  return rows
end

---@param rows ReplayBrowserRow[]
function ReplayPlayerEditor:addValueRows(rows)
  local players = self.query:findPlayers(self.searchField:getText())
  local counts = self.query:getFound().counts
  for i = 1, math.min(#players, MOST_PLAYERS) do
    local player = players[i]
    local row = self:getActionRow(player.key, player.name, function()
      self:set(function(filter)
        if filter:hasPlayer(player) then
          filter:removePlayer(player)
        else
          filter:addPlayer(player)
        end
      end)
    end)
    row.badge = tostring(counts.players[player.key] or 0)
    row.isChecked = self.query.filter:hasPlayer(player)
    rows[#rows + 1] = row
  end
end

function ReplayPlayerEditor:remove()
  if not self.player then
    ReplayFilterEditor.remove(self)
    return
  end
  self:set(function(filter)
    filter:removePlayer(self.player)
  end)
end

function ReplayPlayerEditor:update()
  self.searchField:takePressedKey()
  ReplayFilterEditor.update(self)
end

function ReplayPlayerEditor:onHidden()
  self.searchField.field:stopEditing()
end

return ReplayPlayerEditor
