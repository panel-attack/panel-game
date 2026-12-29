local ReplayDatesEditor = require("client.src.scenes.replayBrowser.ReplayDatesEditor")
local ReplayFilterKind = require("client.src.scenes.replayBrowser.ReplayFilterKind")
local ReplayLevelEditor = require("client.src.scenes.replayBrowser.ReplayLevelEditor")
local ReplayModeEditor = require("client.src.scenes.replayBrowser.ReplayModeEditor")
local ReplayPlayerEditor = require("client.src.scenes.replayBrowser.ReplayPlayerEditor")
local ReplayRangeEditor = require("client.src.scenes.replayBrowser.ReplayRangeEditor")

---@type table<ReplayFilterKind, fun(browser: ReplayBrowserScene, options: ReplayFilterEditorOptions): ReplayFilterEditor>
local EDITORS = {
  [ReplayFilterKind.PLAYER] = ReplayPlayerEditor,
  [ReplayFilterKind.MODE] = ReplayModeEditor,
  [ReplayFilterKind.LEVEL] = ReplayLevelEditor,
  [ReplayFilterKind.LENGTH] = ReplayRangeEditor,
  [ReplayFilterKind.ACTIONS] = ReplayRangeEditor,
  [ReplayFilterKind.GARBAGE] = ReplayRangeEditor,
  [ReplayFilterKind.DATES] = ReplayDatesEditor,
}

-- Makes the menu setting each kind of filter
local ReplayFilterEditors = {}

-- Returns the menu setting the kind of the search's filter; a kind not in use yet is set on a copy, which the menu's Add row adds
---@param searchMenu ReplaySearchMenu
---@param kind ReplayFilterKind
---@param player ReplayPlayer? the player whose pill opens it, whom its Remove row takes out
---@return ReplayFilterEditor
function ReplayFilterEditors.create(searchMenu, kind, player)
  local query = searchMenu.query
  if not kind:isInUse(query.filter) then
    query = query:copy()
  end
  return EDITORS[kind](searchMenu.browser, {searchMenu = searchMenu, query = query, kind = kind, player = player})
end

return ReplayFilterEditors
