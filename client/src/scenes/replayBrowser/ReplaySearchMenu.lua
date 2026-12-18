local class = require("common.lib.class")
local ui = require("client.src.ui")
local inputManager = require("client.src.inputManager")
local ReplayFilter = require("client.src.ReplayFilter")
local ReplayFilterEditors = require("client.src.scenes.replayBrowser.ReplayFilterEditors")
local ReplayFilterKind = require("client.src.scenes.replayBrowser.ReplayFilterKind")
local ReplayFilterKindsMenu = require("client.src.scenes.replayBrowser.ReplayFilterKindsMenu")
local ReplayFilterSuggestions = require("client.src.scenes.replayBrowser.ReplayFilterSuggestions")
local ReplayListMenu = require("client.src.scenes.replayBrowser.ReplayListMenu")
local ReplayQuery = require("client.src.scenes.replayBrowser.ReplayQuery")
local ReplaySearchField = require("client.src.scenes.replayBrowser.ReplaySearchField")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")

local TYPING_HINT_ACTIONS = {"typingPick", "typingDone"}

---@class ReplaySearchMenuOptions
---@field filter ReplayFilterParts with the folder to search
---@field title string? already translated, Search when nil

-- A search of a folder's replays: a field suggesting filters, the filters in use as pills, a row adding one, then the replays
-- matching them
---@class ReplaySearchMenu : ReplayListMenu
---@field title string
---@field query ReplayQuery
---@field searchField ReplaySearchField
---@field suggestions ReplayFilterSuggestions
---@field suggestionList FieldSuggestionList
---@overload fun(browser: ReplayBrowserScene, options: ReplaySearchMenuOptions): ReplaySearchMenu
local ReplaySearchMenu = class(
---@param self ReplaySearchMenu
---@param browser ReplayBrowserScene
---@param options ReplaySearchMenuOptions
function(self, browser, options)
  self.followsLastRow = false
  self.title = options.title or loc("rp_search")
  self.query = ReplayQuery(self.library, ReplayFilter(options.filter))
  self.suggestionList = ui.FieldSuggestionList({buttons = {}})
  self.searchField = ReplaySearchField({subtitle = "rp_filter_hint", typingHintActions = TYPING_HINT_ACTIONS,
                                        suggestionList = self.suggestionList, onTextChange = function()
                                          self:refresh()
                                        end})
  self.suggestions = ReplayFilterSuggestions({query = self.query, pickKind = function(kind)
    self:stopTyping()
    self.browser:openMenu(ReplayFilterEditors.create(self, kind))
  end, pickChange = function(changeFilter)
    self.query:change(changeFilter)
    self:stopTyping()
  end})
  self.library:walk(self.query.filter.folder)
end, ReplayListMenu)

-- Returns the search of an engine version's replays played in the year, month or day, which are read before the others
---@param browser ReplayBrowserScene
---@param files ReplayVersionFiles
---@param group ReplayDateGroup
---@return ReplaySearchMenu
function ReplaySearchMenu.createForDates(browser, files, group)
  files:read(files:getFiles(group))
  local fromDay, toDay = group:getDays()
  return ReplaySearchMenu(browser, {filter = {folder = files.path, fromDay = fromDay, toDay = toDay}})
end

---@return string
function ReplaySearchMenu:getTitle()
  return self.title
end

---@return ReplayBrowserRow?
function ReplaySearchMenu:getStartingRow()
  return self.searchField.row
end

---@return ReplayEntry[]
function ReplaySearchMenu:getEntries()
  return self.query:getFound():getSortedEntries()
end

---@return integer
function ReplaySearchMenu:getChangeCount()
  return self.query:getChangeCount()
end

-- Makes the menu's page, typing into its field from the start when it has no filters and the keyboard was used last
function ReplaySearchMenu:createPage()
  ReplayListMenu.createPage(self)
  if not ReplayFilterKind.isAnyInUse(self.query.filter) and inputManager.lastDeviceType == "keyboard" then
    self.searchField.field:startEditing()
  end
end

-- Stops typing and empties the field, as its text only finds suggestions
function ReplaySearchMenu:stopTyping()
  self.searchField.field:stopEditing()
  self.searchField.field:setValue("")
end

-- Picks the highlighted suggestion once return was pressed, and goes on searching
function ReplaySearchMenu:update()
  if self.searchField:takePressedKey() == "return" and self.suggestionList:hasSuggestions() then
    self.suggestionList:pickHighlighted()
  end
  if not self.searchField.field.isEditing and self.searchField.field.value ~= "" then
    self:stopTyping()
  end
  self.query:continueSearching()
end

function ReplaySearchMenu:onHidden()
  self.searchField.field:stopEditing()
  self.suggestionList:hide()
end

-- Returns the row of the filters in use, a pill each opening its editor, one for each player; the row keeps the pill selected as it
-- is made again
---@return ReplayBrowserRow
function ReplaySearchMenu:getFiltersRow()
  return self:getCachedRow("filters", function()
    local selectedPillIndex = 1
    return {title = "rp_filters", translate = true, createItem = function()
      return ui.ButtonRowMenuItem.createWrapping(self:createFilterPills(), selectedPillIndex, function(index)
        selectedPillIndex = index
      end)
    end}
  end)
end

---@return PillMenuItem[]
function ReplaySearchMenu:createFilterPills()
  local pills = {}
  local function addPill(kind, value, player)
    pills[#pills + 1] = ui.PillMenuItem.create(loc("rp_filter_value", loc(kind.title), value), function(pill)
      pill:playValidationSfx()
      self.browser:openMenu(ReplayFilterEditors.create(self, kind, player))
    end)
  end
  for _, kind in ipairs(ReplayFilterKind.ALL) do
    if kind == ReplayFilterKind.PLAYER then
      for _, player in ipairs(self.query.filter.players or {}) do
        addPill(kind, player.name, player)
      end
    elseif kind:isInUse(self.query.filter) then
      addPill(kind, kind.describe(self.query.filter))
    end
  end
  return pills
end

-- Returns the menu's rows, with how many replays match over the first of them
---@return ReplayBrowserRow[]
function ReplaySearchMenu:createRows()
  self.suggestionList:setSuggestions(self.suggestions:find(self.searchField:getText():lower()))
  local rows = {self.searchField.row}
  if ReplayFilterKind.isAnyInUse(self.query.filter) then
    rows[#rows + 1] = self:getFiltersRow()
  end
  rows[#rows + 1] = self:getOpeningRow("add", loc("rp_add_filter"), function()
    return ReplayFilterKindsMenu(self.browser, {searchMenu = self, query = self.query})
  end)
  local firstReplayIndex = #rows + 1
  self:addReplayRows(rows)
  for i = firstReplayIndex, #rows do
    rows[i].heading = nil
  end
  if #rows < firstReplayIndex then
    local none = self:getCachedRow("none", function()
      return {}
    end)
    local titleKey = "rp_no_matches"
    if self.query:isSearching() then
      titleKey = "rp_finding"
    end
    none.title = loc(titleKey)
    rows[firstReplayIndex] = none
  end
  rows[firstReplayIndex].heading = ReplayTextFormatter.formatMatchCount(#self:getEntries())
  return rows
end

return ReplaySearchMenu
