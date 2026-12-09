local OptionsMenuScene = require("client.src.scenes.OptionsMenuScene")
local MenuItem = require("client.src.ui.MenuItem")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual

-- the rows of the options' first page the new settings list had no line under the title for
local ROWS_WITHOUT_A_LINE = {op_language = true, ["Modify User ID"] = true, back = true}

-- Every row of the options' first page is a compact row with an icon, as the new settings list's rows are, and the rows that list
-- had a line for show it under their title
local function everyRowOfTheFirstPageIsCompactWithAnIconAndItsLine()
  local optionsMenu = OptionsMenuScene()
  local rows = optionsMenu.menus.baseMenu.menuItems

  for _, row in ipairs(rows) do
    local title = row.title.text
    assert(row.icon ~= nil, "The row " .. title .. " should have an icon")
    assertEqual(row.title.fontSize, MenuItem.TEXT_SIZES.title, "The title's font size of the row " .. title)
    if ROWS_WITHOUT_A_LINE[title] then
      assert(row.subtitle == nil, "The row " .. title .. " should have no line under its title")
    else
      assert(row.subtitle ~= nil, "The row " .. title .. " should have a line under its title")
      assert(loc(row.subtitle.text):sub(1, 1) ~= "#", "The line under " .. title .. " should be in the localization file")
    end
  end
  assertEqual(loc(rows[2].subtitle.text), "FPS, in-game info, replays", "The line under General")
end

everyRowOfTheFirstPageIsCompactWithAnIconAndItsLine()
