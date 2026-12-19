local SystemInfo = require("client.src.SystemInfo")
local SystemInfoScene = require("client.src.scenes.SystemInfoScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local ui = require("client.src.ui")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local CharacterLoader = require("client.src.mods.CharacterLoader")
local StageLoader = require("client.src.mods.StageLoader")
local PanelLoader = require("client.src.mods.PanelLoader")
local TestScreen = require("client.tests.TestScreen")

local assertEqual = TestUtils.assertEqual

local ENTRIES = {
  {name = "Operating System", value = "Test OS"},
  {name = "Graphics Card", value = "A graphics card with a name too long for one line at full size"},
  {name = "Save Data Directory Path", value = "/home/player/.local/share/love/Panel Attack/a folder/another folder", breaksAfter = "/\\"}
}
for i = #ENTRIES + 1, 11 do
  ENTRIES[i] = {name = "Value " .. i, value = tostring(i)}
end

-- Lays the scene out at the size, as a canvas of that shape does
---@param scene SystemInfoScene
---@param width number
---@param height number
local function layOutAt(scene, width, height)
  TestScreen.put(scene.uiRoot, width, height)
  scene:layOut()
end

-- System info shows its entries on a panel under a top bar, both in a menu's column, over the menu background, and names itself
-- System info
local function testTheInformationIsAPanelUnderATopBarInTheColumn()
  local scene = SystemInfoScene({entries = ENTRIES})
  layOutAt(scene, consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  local barX, barY = scene.page.topBar:getScreenPos()
  local panelX, panelY = scene.infoPanel:getScreenPos()
  assertEqual(scene.page.topBar.layoutRect.width, 436, "The top bar's width, the column's")
  assertEqual(barX, (consts.CANVAS_WIDTH - 436) / 2, "The top bar's left, the centered column's")
  assertEqual(panelX, barX, "The panel's left, the column's")
  assertEqual(scene.infoPanel.layoutRect.width, 436, "The panel's width, the column's")
  assertEqual(panelY, barY + scene.page.topBar.layoutRect.height + 12, "The panel's top, 12 under the top bar")
  assert(panelY + scene.infoPanel.layoutRect.height <= consts.CANVAS_HEIGHT, "the panel ends on the screen")
  local first = scene.entries[1]
  local entryX, entryY = first:getScreenPos()
  assert(entryX == panelX + 22 and entryY == panelY + 18, "the entries start 22 and 18 inside the panel")
  assertEqual(first.children[1].text, "Operating System", "The first entry's name")
  assertEqual(first.children[2].text, "Test OS", "The first entry's value")
  assertEqual(scene:getTitle(), loc("menu_system_info"), "The scene's title")
  assert(scene.showsMenuBackground, "System info shows the menu background")
  logger.trace("passed test testTheInformationIsAPanelUnderATopBarInTheColumn")
end

-- On a phone the panel takes the screen's width less 12 each side, a value too long for it is written smaller, and the save
-- folder's path keeps its size and wraps after its slashes
local function testOnAPhoneThePanelFitsTheScreenAndLongValuesFit()
  local scene = SystemInfoScene({entries = ENTRIES})
  layOutAt(scene, 390, 844)
  local panelX = scene.infoPanel:getScreenPos()
  assertEqual(panelX, 12, "The panel's left, 12 in from the screen's")
  assertEqual(scene.infoPanel.layoutRect.width, 390 - 24, "The panel's width")
  local barX = scene.page.topBar:getScreenPos()
  assertEqual(barX + scene.page.topBar.layoutRect.width, 390 - 12, "The top bar's right, 12 in from the screen's")
  local entryWidth = scene.infoPanel.layoutRect.width - 44
  for _, entry in ipairs(scene.entries) do
    local value = entry.children[2]
    assert(value.wraps or value.drawable:getWidth() <= entryWidth
           or value.shownFontSize == ui.Label.SMALLEST_FONT_SIZE,
           "the value " .. value.text .. " should fit the panel or be at the smallest size")
  end
  local path = scene.entries[3].children[2]
  assertEqual(path.shownFontSize, 17, "The save folder path's size")
  local brokenPath = path:breakShownText(path.layoutRect.width - path.paddingLeft - path.paddingRight)
  local lines = 0
  for line in (brokenPath .. "\n"):gmatch("(.-)\n") do
    lines = lines + 1
    assert(line:sub(-1) == "/" or brokenPath:sub(-#line) == line, "a line of the path ends after a slash: " .. line)
  end
  assert(lines > 1, "the save folder's path wraps on a phone")
  logger.trace("passed test testOnAPhoneThePanelFitsTheScreenAndLongValuesFit")
end

-- On a screen too short for the panel, as when the save folder's path wraps onto more lines, the panel scrolls inside the page
local function testAPanelTooTallForTheScreenScrolls()
  local scene = SystemInfoScene({entries = ENTRIES})
  layOutAt(scene, consts.CANVAS_WIDTH, 400)
  local _, panelTop = scene.infoPanel:getScreenPos()
  local _, mostScroll = scene.infoScroller:getMaxScroll()
  assert(mostScroll > 0, "the panel taller than the room under the top bar scrolls")
  scene.infoScroller:setScroll(0, -mostScroll)
  local _, scrolledTop = scene.infoScroller.children[1]:getScreenPos()
  assertEqual(scrolledTop, panelTop - mostScroll, "The panel's top scrolled to its end")
  logger.trace("passed test testAPanelTooTallForTheScreenScrolls")
end

-- Back, from the keys or the top bar's arrow, goes back to Settings
local function testBackFromTheKeysOrTheArrowLeaves()
  local scene = SystemInfoScene({entries = ENTRIES})
  local stack = GAME.navigationStack
  local pops = 0
  -- rawset so the language server doesn't take the fake's pop as a signature of the real one
  rawset(GAME, "navigationStack", {pop = function() pops = pops + 1 end})
  local ok, err = pcall(function()
    scene.page.topBar.backButton:onClick()
    TestInput.dispatchToScene(scene, UIKeyPress.BACK)
  end)
  rawset(GAME, "navigationStack", stack)
  assert(ok, err)
  assertEqual(pops, 2, "The times the arrow and the back key left")
  logger.trace("passed test testBackFromTheKeysOrTheArrowLeaves")
end

-- Characters, stages and panel sets each show how many are installed, how many are on and how many are shown in the selection
local function testEachModTypeCountsItsInstalledEnabledAndVisibleMods()
  local entries = SystemInfo.getEntries()
  local loaders = {Characters = CharacterLoader, Stages = StageLoader, ["Panel Sets"] = PanelLoader}
  for i, typeName in ipairs({"Characters", "Stages", "Panel Sets"}) do
    local entry = entries[7 + i]
    local ids, enabled, visible = loaders[typeName].tree:listModsByStatus()
    assertEqual(entry.name, typeName .. " [Total/Enabled/Visible]", "The name of entry " .. 7 + i)
    assertEqual(entry.value, #ids .. "/" .. tableUtils.length(enabled) .. "/" .. #visible, "The " .. typeName .. " counts")
  end
  logger.trace("passed test testEachModTypeCountsItsInstalledEnabledAndVisibleMods")
end

logger.info("running SystemInfoTests")
testTheInformationIsAPanelUnderATopBarInTheColumn()
testOnAPhoneThePanelFitsTheScreenAndLongValuesFit()
testAPanelTooTallForTheScreenScrolls()
testBackFromTheKeysOrTheArrowLeaves()
testEachModTypeCountsItsInstalledEnabledAndVisibleMods()
