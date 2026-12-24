local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")

local SEPARATOR = " · "

-- A row of the browser: one opening another menu, or one of a replay, which watches it
---@class ReplayBrowserRow : MenuRow
---@field createMenu (fun(): ReplayMenu)? makes the menu the row opens
---@field entry ReplayEntry? the replay it shows, nil for a row opening a menu
---@field replay ReplayV3? the replay a dropped replay's row watches, which no file holds

-- One menu of the replay browser, such as a folder or a filter's editor. The browser shows the menu opened last and goes back
-- to the one before; a menu works its rows out again as what they show changes.
---@class ReplayMenu
---@field browser ReplayBrowserScene
---@field library ReplayLibrary the browser's
---@field page MenuPage? made when the menu is first shown
---@field pageOptions MenuPageOptions
---@field rows ReplayBrowserRow[] the rows the page shows
---@field rowCache table<any, ReplayBrowserRow> the rows made, by what each shows, kept so the selected row stays the same row as
--- the rows are worked out again
---@field followsLastRow boolean whether a selection on the last row moves along as rows are added after it
---@field shownChangeCount integer the change count the rows were last worked out at
---@field shownReadingHeading string? the reading's progress its heading last showed
---@overload fun(browser: ReplayBrowserScene, options: table): ReplayMenu
local ReplayMenu = class(
---@param self ReplayMenu
---@param browser ReplayBrowserScene
---@param options table what the kind of menu needs
function(self, browser, options)
  self.browser = browser
  self.library = browser.library
  self.rows = {}
  self.rowCache = {}
  self.followsLastRow = false
  self.shownChangeCount = -1
end)

---@return string # already translated
function ReplayMenu:getTitle()
  error("a menu says its title")
end

-- Works out the menu's rows
---@return ReplayBrowserRow[]
function ReplayMenu:createRows()
  error("a menu makes its rows")
end

-- Returns a count that changes when anything the rows show changed
---@return integer
function ReplayMenu:getChangeCount()
  return self.library.changeCount + self.library.readingChangeCount
end

-- Returns the row selected when the menu opens
---@return ReplayBrowserRow?
function ReplayMenu:getStartingRow()
  return self.rows[1]
end

-- Returns what the heading over the rows says after the reading's progress, nothing by default
---@return string?
function ReplayMenu:getRowsHeading()
  return nil
end

-- Returns the row on the way to the replay, whose menu holds it or is on the way to it, listing at once what the menu needs to show
-- it; nil when the menu shows the replay itself
---@param entry ReplayEntry
---@return ReplayBrowserRow?
function ReplayMenu:getRowTowards(entry)
  return nil
end

-- Runs each frame while the menu is shown
function ReplayMenu:update()
end

-- Runs when another menu is shown in the menu's place, or the browser is left
function ReplayMenu:onHidden()
end

-- Returns the page's rows, one saying there are none in place of no rows
---@return ReplayBrowserRow[]
function ReplayMenu:createPageRows()
  self.shownChangeCount = self:getChangeCount()
  local rows = self:createRows()
  if #rows == 0 then
    rows[1] = self:getEmptyRow("rp_none", self.library:isReading())
  end
  self.rows = rows
  return rows
end

-- Returns the heading over the rows: the reading's progress, then what the menu says
---@return string?
function ReplayMenu:getHeading()
  self.shownReadingHeading = self.browser:getReadingHeading()
  local rowsHeading = self:getRowsHeading()
  if self.shownReadingHeading and rowsHeading then
    return self.shownReadingHeading .. SEPARATOR .. rowsHeading
  end
  return self.shownReadingHeading or rowsHeading
end

-- Makes the menu's page, on its starting row
function ReplayMenu:createPage()
  self.pageOptions = {title = self:getTitle(), translate = false, textSizes = ui.MenuItem.TEXT_SIZES, hasOneLineRows = true,
                      onBack = function()
                        self.browser:closeMenu()
                      end,
                      rows = function()
                        return self:createPageRows()
                      end,
                      heading = function()
                        return self:getHeading()
                      end}
  self.page = ui.MenuPage(self.pageOptions)
  self:selectRow(self:getStartingRow())
end

-- Shows the menu's rows as they are now, keeping the selected row, or the last row when the menu follows it
function ReplayMenu:refresh()
  if not self.page then
    self:createPage()
    return
  end
  local isOnLastRow = self.page.menu.selectedIndex == #self.rows
  self.page:refresh()
  if self.followsLastRow and isOnLastRow then
    self.page.menu:setSelectedIndex(#self.rows)
  end
end

-- Shows the rows again when what they show changed, or the heading when only the reading's progress did
function ReplayMenu:refreshIfChanged()
  if self:getChangeCount() ~= self.shownChangeCount then
    self:refresh()
  elseif self.shownReadingHeading ~= self.browser:getReadingHeading() then
    self.page:refreshHeading()
  end
end

-- Selects the row if the page shows it
---@param row ReplayBrowserRow?
---@return boolean # whether it is shown
function ReplayMenu:selectRow(row)
  local index = row and tableUtils.indexOf(self.rows, row)
  if not index then
    return false
  end
  self.page.menu:setSelectedIndex(index)
  return true
end

---@return ReplayBrowserRow?
function ReplayMenu:getSelectedRow()
  return self.rows[self.page.menu.selectedIndex]
end

-- Returns the replay whose row is selected, nil for another row
---@return ReplayEntry?
function ReplayMenu:getSelectedEntry()
  return nil
end

-- Selects the replay on a menu that lists replays
---@param entry ReplayEntry
function ReplayMenu:selectEntry(entry)
end

-- Shows the replays as they are read on a menu that holds them back
function ReplayMenu:stopHoldingReplays()
end

-- Returns the menu's row of the key, made the first time it is asked for
---@param key any
---@param create fun(): ReplayBrowserRow
---@return ReplayBrowserRow
function ReplayMenu:getCachedRow(key, create)
  local row = self.rowCache[key]
  if not row then
    row = create()
    self.rowCache[key] = row
  end
  return row
end

-- Returns the menu's row of the key that runs the action
---@param key any
---@param title string already translated
---@param open fun()
---@return ReplayBrowserRow
function ReplayMenu:getActionRow(key, title, open)
  local row = self:getCachedRow(key, function()
    return {open = open}
  end)
  row.title = title
  return row
end

-- Returns the menu's row of the key that opens another menu
---@param key any
---@param title string already translated
---@param createMenu fun(): ReplayMenu
---@return ReplayBrowserRow
function ReplayMenu:getOpeningRow(key, title, createMenu)
  local row = self:getCachedRow(key, function()
    return {createMenu = createMenu, open = function()
      self.browser:openMenu(createMenu())
    end}
  end)
  row.title = title
  return row
end

-- Returns the row opening a search of what the menu shows
---@param createMenu fun(): ReplayMenu
---@return ReplayBrowserRow
function ReplayMenu:getSearchRow(createMenu)
  return self:getOpeningRow("search", loc("rp_search"), createMenu)
end

-- Returns the row in place of the replays while there are none
---@param titleKey string localization key of what it says once they are all read
---@param isFinding boolean whether there may still be some
---@return ReplayBrowserRow
function ReplayMenu:getEmptyRow(titleKey, isFinding)
  local row = self:getCachedRow("empty", function()
    return {}
  end)
  if isFinding then
    titleKey = "rp_finding"
  end
  row.title = loc(titleKey)
  return row
end

-- Returns the row opening the menu of the year, month or day
---@param group ReplayDateGroup
---@param createMenu fun(): ReplayMenu
---@return ReplayBrowserRow
function ReplayMenu:getDateGroupRow(group, createMenu)
  return self:getOpeningRow(group.level .. group.key, group:getTitle(), createMenu)
end

-- Returns the menu's row made for the year, month or day, nil for none
---@param group ReplayDateGroup
---@return ReplayBrowserRow?
function ReplayMenu:getRowOfDateGroup(group)
  return self.rowCache[group.level .. group.key]
end

return ReplayMenu
