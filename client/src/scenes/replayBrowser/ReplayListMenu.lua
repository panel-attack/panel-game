local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local ReplayCard = require("client.src.scenes.components.ReplayCard")
local ReplayDateGroup = require("client.src.ReplayDateGroup")
local ReplayMenu = require("client.src.scenes.replayBrowser.ReplayMenu")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")

-- A menu listing replays, oldest first, under a card of the selected one. More replays than it shows are split into the years,
-- months or days they were played in.
---@class ReplayListMenu : ReplayMenu
---@field folderFacts ReplayFolderFacts? what the folder its replays are in says of them all, so their rows leave it out
---@field holdStartTime number? when it started holding back its replays' rows while they are read, so they come in all at once;
--- nil while it shows them as they are read
---@field card ReplayCard? made once there is a replay to show
---@field cardRow ReplayBrowserRow? the replay row the card shows
---@field entryToSelect ReplayEntry? the replay to select once the menu shows it
---@overload fun(browser: ReplayBrowserScene, options: table): ReplayListMenu
local ReplayListMenu = class(
---@param self ReplayListMenu
---@param browser ReplayBrowserScene
---@param options table
function(self, browser, options)
  self.followsLastRow = true
end, ReplayMenu)

ReplayListMenu.MOST_REPLAY_ROWS = 150
ReplayListMenu.SECONDS_HOLDING_REPLAYS = 0.5

---@class ReplayDateGroupMenuOptions
---@field source ReplayListMenu
---@field group ReplayDateGroup

-- The replays of another menu played in one year, month or day
---@class ReplayDateGroupMenu : ReplayListMenu
---@field source ReplayListMenu the menu whose replays it lists a part of
---@field group ReplayDateGroup
---@overload fun(browser: ReplayBrowserScene, options: ReplayDateGroupMenuOptions): ReplayDateGroupMenu
local ReplayDateGroupMenu = class(
---@param self ReplayDateGroupMenu
---@param browser ReplayBrowserScene
---@param options ReplayDateGroupMenuOptions
function(self, browser, options)
  self.source = options.source
  self.group = options.group
  self.folderFacts = options.source.folderFacts
end, ReplayListMenu)

-- Returns the replays read so far, oldest first
---@return ReplayEntry[]
function ReplayListMenu:getEntries()
  error("a menu of replays gets its replays")
end

-- Returns how many replay files the menu shows, nil while not known
---@return integer?
function ReplayListMenu:getFileCount()
  return nil
end

-- Returns the days the names of the menu's oldest and newest files say they were saved on, nil when they don't say
---@return integer? oldestDay
---@return integer? newestDay
function ReplayListMenu:getDaysSpannedByNames()
  return nil
end

-- Returns whether the menu's replays are all of one day, so they are listed however many there are
---@return boolean
function ReplayListMenu:isOfOneDay()
  return false
end

---@return ReplayBrowserRow?
function ReplayListMenu:getStartingRow()
  return self.page.shownRows[#self.page.shownRows] --[[@as ReplayBrowserRow?]]
end

function ReplayListMenu:createRows()
  local rows = {}
  self:addReplayRows(rows)
  return rows
end

-- Holds back the rows of the replays from now, for a moment at most, while they are read
function ReplayListMenu:startHoldingReplays()
  self.holdStartTime = love.timer.getTime()
end

-- Shows the replays as they are read
function ReplayListMenu:stopHoldingReplays()
  self.holdStartTime = nil
end

---@return boolean
function ReplayListMenu:isHoldingReplays()
  if not self.holdStartTime then
    return false
  end
  local fileCount = self:getFileCount()
  if fileCount and #self:getEntries() >= fileCount then
    return false
  end
  return love.timer.getTime() - self.holdStartTime < ReplayListMenu.SECONDS_HOLDING_REPLAYS
end

-- Returns the level the menu's replays are split at, nil to list them. Ones still being read are split from the first, at the
-- level their files' names span, so the rows don't turn from replays into days, or days into months, as the rest are read.
---@param entries ReplayEntry[] oldest first
---@return ReplayDateLevel?
function ReplayListMenu:findSplitLevel(entries)
  local fileCount = self:getFileCount() or 0
  if self:isOfOneDay() or math.max(#entries, fileCount) <= ReplayListMenu.MOST_REPLAY_ROWS then
    return nil
  end
  local oldestDay = entries[1] and self.library:getDayKeyOf(entries[1])
  local newestDay = entries[1] and self.library:getDayKeyOf(entries[#entries])
  if #entries >= fileCount then
    return ReplayDateGroup.findSplitLevel(oldestDay, newestDay)
  end
  local oldestNamedDay, newestNamedDay = self:getDaysSpannedByNames()
  if oldestNamedDay and newestNamedDay then
    oldestDay, newestDay = oldestNamedDay, newestNamedDay
  end
  return ReplayDateGroup.findSplitLevel(oldestDay, newestDay) or "day"
end

-- Returns whether the replays were played in more than one mode
---@param entries ReplayEntry[]
---@return boolean
local function areOfSeveralModes(entries)
  for i = 2, #entries do
    if entries[i]:getMode() ~= entries[1]:getMode() then
      return true
    end
  end
  return false
end

-- Adds a row for each of the menu's replays, or for each year, month or day they are split into
---@param rows ReplayBrowserRow[]
function ReplayListMenu:addReplayRows(rows)
  local entries = self:getEntries()
  local level = self:findSplitLevel(entries)
  if not level then
    local showsModeIcon = areOfSeveralModes(entries)
    for _, entry in ipairs(entries) do
      rows[#rows + 1] = self:getReplayRow(entry, showsModeIcon)
    end
    return
  end
  local groups, counts = ReplayDateGroup.split(level, entries, self.library)
  for i, group in ipairs(groups) do
    local row = self:getDateGroupRow(group, function()
      return ReplayDateGroupMenu(self.browser, {source = self, group = group})
    end)
    row.badge = tostring(counts[i])
    rows[#rows + 1] = row
  end
end

-- Returns the row of the replay, which watches it; a file that can't be read is named after the file and doesn't start
---@param entry ReplayEntry
---@param showsModeIcon boolean whether the row shows its mode's icon, in a list of replays of several modes
---@return ReplayBrowserRow
function ReplayListMenu:getReplayRow(entry, showsModeIcon)
  local row = self:getCachedRow(entry, function()
    ---@type ReplayBrowserRow
    local newRow = {title = "", entry = entry}
    newRow.onSelect = function()
      self:showOnCard(newRow)
    end
    newRow.open = function(page)
      self.browser:playRow(newRow, page)
    end
    return newRow
  end)
  if entry:getProblem() then
    row.title = entry:getFileName()
    return row
  end
  row.title = ReplayTextFormatter.getTitle(entry, config.show_replay_results, self.folderFacts)
  row.badge = ReplayTextFormatter.getScore(entry, config.show_replay_results)
  row.icon = nil
  if showsModeIcon then
    row.icon = ReplayTextFormatter.getIconOfMode(entry:getMode())
  end
  return row
end

-- Returns the page's rows, with the card over them while some are replays, on the replay it showed or else the newest
---@return ReplayBrowserRow[]
function ReplayListMenu:createPageRows()
  local rows = ReplayMenu.createPageRows(self)
  local lastReplayRow
  for i = #rows, 1, -1 do
    if rows[i].entry then
      lastReplayRow = rows[i]
      break
    end
  end
  self.pageOptions.card = nil
  if lastReplayRow then
    if not (self.cardRow and tableUtils.contains(rows, self.cardRow)) then
      self.cardRow = lastReplayRow
    end
    self:showOnCard(self.cardRow)
    self.pageOptions.card = self.card
  end
  return rows
end

-- Shows the row's replay, or its file that can't be read, on the menu's card
---@param row ReplayBrowserRow
function ReplayListMenu:showOnCard(row)
  self.cardRow = row
  self.card = self.card or ReplayCard({})
  local entry = row.entry --[[@as ReplayEntry]]
  if entry:getProblem() then
    self.card:updateForUnreadableFile(entry:getFileName())
  else
    self.card:updateForReplay(entry, config.show_replay_results)
  end
end

function ReplayListMenu:refresh()
  ReplayMenu.refresh(self)
  if self.entryToSelect and self:selectRow(self.rowCache[self.entryToSelect]) then
    self.entryToSelect = nil
  end
end

-- Selects the replay, once it is read, and keeps it selected as the rest are read
---@param entry ReplayEntry
function ReplayListMenu:selectEntry(entry)
  self.followsLastRow = false
  self.entryToSelect = entry
end

-- Returns the replay whose row is selected, nil for another row or a file that can't be read
---@return ReplayEntry?
function ReplayListMenu:getSelectedEntry()
  local row = self:getSelectedRow()
  if not row or row.replay then
    return nil
  end
  local entry = row.entry
  if entry and not entry:getProblem() then
    return entry
  end
end

---@return string
function ReplayDateGroupMenu:getTitle()
  return self.group:getTitle()
end

---@return integer
function ReplayDateGroupMenu:getChangeCount()
  return self.source:getChangeCount()
end

---@return ReplayEntry[]
function ReplayDateGroupMenu:getEntries()
  local entries = {}
  for _, entry in ipairs(self.source:getEntries()) do
    if self.group:contains(self.library:getDayKeyOf(entry)) then
      entries[#entries + 1] = entry
    end
  end
  return entries
end

return ReplayListMenu
