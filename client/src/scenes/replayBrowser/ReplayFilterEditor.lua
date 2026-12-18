local class = require("common.lib.class")
local ReplayFilterMenu = require("client.src.scenes.replayBrowser.ReplayFilterMenu")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")

---@class ReplayFilterEditorOptions : ReplayFilterMenuOptions
---@field searchMenu ReplaySearchMenu
---@field kind ReplayFilterKind
---@field player ReplayPlayer?

-- The menu setting one kind of a search's filter: a row removing it when in use, the rows setting it, and for a filter being added,
-- a row adding it
---@class ReplayFilterEditor : ReplayFilterMenu
---@field searchMenu ReplaySearchMenu
---@field kind ReplayFilterKind
---@field isAdding boolean whether it sets a copy of the search's filter, added by its Add row
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterEditorOptions): ReplayFilterEditor
local ReplayFilterEditor = class(
---@param self ReplayFilterEditor
---@param browser ReplayBrowserScene
---@param options ReplayFilterEditorOptions
function(self, browser, options)
  self.searchMenu = options.searchMenu
  self.kind = options.kind
  self.isAdding = options.query ~= options.searchMenu.query
end, ReplayFilterMenu)

---@return string
function ReplayFilterEditor:getTitle()
  return loc(self.kind.title)
end

-- Adds the rows setting the kind
---@param rows ReplayBrowserRow[]
function ReplayFilterEditor:addValueRows(rows)
  error("an editor adds the rows setting its kind")
end

---@return ReplayBrowserRow[]
function ReplayFilterEditor:createRows()
  local rows = {}
  if not self.isAdding and self.kind:isInUse(self.query.filter) then
    rows[1] = self:getActionRow("remove", loc("rp_remove_filter"), function()
      self:remove()
    end)
  end
  self:addValueRows(rows)
  if self.isAdding then
    rows[#rows + 1] = self:getAddRow()
  end
  return rows
end

-- Returns the row adding the filter to the search, set back until the filter has a value; its badge counts the replays they would
-- find
---@return ReplayBrowserRow
function ReplayFilterEditor:getAddRow()
  local row = self:getActionRow("add", loc("rp_add"), function()
    self.searchMenu.query:change(function(filter)
      self.kind:copyParts(self.query.filter, filter)
    end)
    self.browser:returnTo(self.searchMenu)
  end)
  row.isSetBack = not self.kind:isInUse(self.query.filter)
  row.badge = nil
  if not row.isSetBack then
    row.badge = ReplayTextFormatter.formatMatchCount(#self.query:getFound().entries)
  end
  return row
end

-- Takes the kind out of the search's filter, back on the search
function ReplayFilterEditor:remove()
  self.query:change(function(filter)
    self.kind:clear(filter)
  end)
  self.browser:returnTo(self.searchMenu)
end

-- Sets the filter with the function, then returns to the search, or for a filter being added selects the Add row
---@param changeFilter fun(filter: ReplayFilter)
function ReplayFilterEditor:set(changeFilter)
  self.query:change(changeFilter)
  self:finish()
end

-- Returns to the search, or for a filter being added to the editor with its Add row selected
function ReplayFilterEditor:finish()
  if not self.isAdding then
    self.browser:returnTo(self.searchMenu)
    return
  end
  self.browser:returnTo(self)
  self:selectRow(self.rowCache.add)
end

return ReplayFilterEditor
