local ModMenuItem = require("client.src.ui.ModMenuItem")
local Theme = require("client.src.mods.Theme")
local logger = require("common.lib.logger")

-- Checks that the row's name is written in the theme's text color of the name
---@param row ModMenuItem
---@param colorKey string the key of the color in Theme.TEXT_COLOR_NAMES
---@param what string
local function assertTextColor(row, colorKey, what)
  assert(row.title.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES[colorKey]), what .. " should be " .. colorKey)
end

-- Returns the row of a folder at the top level, its name not a localization key
---@param options table? options the row is made with besides those
---@return ModMenuItem
local function createFolderRow(options)
  options = options or {}
  options.title = "Pack"
  options.translate = false
  options.depth = 0
  options.onMoveToggled = function() end
  options.onMoveStep = function() end
  options.onDragEnded = function() end
  return ModMenuItem(options)
end

-- A row set back after it was made, as while another folder's row is moved, writes its name dimmed, and in the selected
-- color while the selection is on it, as a row of a mod that is off does
local function testARowSetBackLaterIsDimmedUnlessSelected()
  local row = createFolderRow()
  assertTextColor(row, "NORMAL", "The name's color")
  row:setSetBack(true)
  assertTextColor(row, "DIMMED", "The name's color once set back")
  row:setSelected(true)
  assertTextColor(row, "SELECTED", "The name's color set back and selected")
  row:setSelected(false)
  row:setSetBack(false)
  assertTextColor(row, "NORMAL", "The name's color no longer set back")

  local offRow = createFolderRow({isDimmed = true})
  assertTextColor(offRow, "DIMMED", "The name's color of a row dimmed")
  logger.trace("passed test testARowSetBackLaterIsDimmedUnlessSelected")
end

logger.info("running ModMenuItemTests")
testARowSetBackLaterIsDimmedUnlessSelected()
