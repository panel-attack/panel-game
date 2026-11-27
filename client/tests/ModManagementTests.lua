local ModManagement = require("client.src.scenes.ModManagement")
local consts = require("common.engine.consts")
local GridCursor = require("client.src.ui.GridCursor")
local InputSource = require("client.src.input.InputSource")
local input = require("client.src.inputManager")

local function testOneModUsesTheSingularText()
  local key = ModManagement.getModCountLocalizationKey(1)
  assert(key == "mod_manage_mod_count_one", "expected the singular key, got " .. key)
end

local function testSeveralModsUseThePluralText()
  local key = ModManagement.getModCountLocalizationKey(2)
  assert(key == "mod_manage_mod_count", "expected the plural key, got " .. key)
end

-- Returns the horizontal center of the element on screen
---@param element UiElement
---@return number
local function screenCenterX(element)
  local x = element:getScreenPos()
  return x + element.layoutRect.width / 2
end

-- Fails unless the element is centered on the screen within a point: layout positions are even points, so an element of
-- odd or fractional width, such as text, sits up to a point off
---@param element UiElement
---@param name string
local function assertCenteredOnScreen(element, name)
  local centerX = screenCenterX(element)
  assert(math.abs(centerX - consts.CANVAS_WIDTH / 2) <= 1, name .. " is centered at " .. centerX .. ", not " .. consts.CANVAS_WIDTH / 2)
end

local function testTitleReadsModManagement()
  local title = loc(ModManagement().titleLabel.text)
  assert(title == "Mod Management", "expected Mod Management, got " .. title)
end

local function testTabNamesAreCapitalized()
  local expected = {"Characters", "Stages", "Panel Sets"}
  for i, tab in ipairs(ModManagement.TABS) do
    assert(loc(tab.title) == expected[i], "expected " .. expected[i] .. ", got " .. loc(tab.title))
  end
end

local function testTopLevelMenuIsCentered()
  local scene = ModManagement()
  scene.uiRoot:layOut()
  assertCenteredOnScreen(scene.menu, "the menu")
  assertCenteredOnScreen(scene.titleLabel, "the title")
end

local function testOpenTabReplacesTheMenuWithACenteredTab()
  local scene = ModManagement()
  scene:openTab(ModManagement.TABS[1])
  scene.uiRoot:layOut()

  assert(not scene.menu.isVisible, "the menu is hidden while a tab is open, since the centered tab would cover it")
  assertCenteredOnScreen(scene.panel, "the tab")
  assert(loc(scene.titleLabel.text) == "Characters", "the title names the open tab")

  scene:closeTab()
  assert(scene.menu.isVisible, "the menu is back once the tab closes")
  assert(loc(scene.titleLabel.text) == "Mod Management", "the title is back once the tab closes")
end

-- Dispatches one frame to the scene in which a key of every device is down
---@param scene table
---@param keyName string
local function pressKey(scene, keyName)
  input.everyDevice.isDown[keyName] = 1
  scene:dispatchPresses(1 / 60)
  input.everyDevice.isDown[keyName] = nil
end

---@param scene table
---@return boolean
local function backButtonHasTheFocus(scene)
  return scene.backButton:hasFocus(InputSource.anyPlayer)
end

-- Returns a scene with the Characters tab open and the cursor on its last row
local function sceneOnLastRow()
  local scene = ModManagement()
  scene:openTab(ModManagement.TABS[1])
  local grid = scene.cursor.target
  scene.cursor:updatePosition(ModManagement.findNearestSelectableColumn(grid, grid.gridHeight, 1), grid.gridHeight)
  return scene
end

local function testOpenTabShowsACenteredBackButtonBelowTheList()
  local scene = ModManagement()
  scene:openTab(ModManagement.TABS[1])
  scene.uiRoot:layOut()

  local button = scene.backButton
  local _, buttonY = button:getScreenPos()
  local _, listY = scene.scrollContainer:getScreenPos()
  assert(button.parent ~= nil and button.isVisible, "the back button is on screen while a tab is open")
  assertCenteredOnScreen(button, "the back button")
  assert(buttonY >= listY + scene.scrollContainer.layoutRect.height, "the back button overlaps the list")
  assert(buttonY + button.layoutRect.height <= consts.CANVAS_HEIGHT, "the back button runs off the bottom of the screen")
end

local function testClickingTheBackButtonReturnsToTheMenu()
  local scene = ModManagement()
  scene:openTab(ModManagement.TABS[1])

  scene.backButton:onClick()

  assert(scene.tab == nil and scene.menu.isVisible, "clicking back returns to the menu")
end

local function testDownFromTheLastRowFocusesTheBackButton()
  local scene = sceneOnLastRow()

  scene.cursor:move(GridCursor.directions.down)

  assert(backButtonHasTheFocus(scene), "down from the last row moves to the back button")
  assert(not scene.cursor.isVisible, "the row cursor is hidden while the back button has the focus")
end

-- Down from the lowest button of a column reaches the back button, even when the last row has nothing in that column
local function testDownFromTheLowestButtonOfEveryColumnFocusesTheBackButton()
  local probe = ModManagement()
  probe:openTab(ModManagement.TABS[1])
  local grid = probe.cursor.target
  local checkedLowerThanLastRow = false
  for x = 1, grid.gridWidth do
    local lowestY
    for y = 1, grid.gridHeight do
      if grid:getElementAt(y, x):isSelectable() then
        lowestY = y
      end
    end
    if lowestY then
      local scene = ModManagement()
      scene:openTab(ModManagement.TABS[1])
      scene.cursor:updatePosition(x, lowestY)

      scene.cursor:move(GridCursor.directions.down)

      assert(backButtonHasTheFocus(scene), "down from row " .. lowestY .. " of column " .. x .. " stayed on the rows, at row "
        .. scene.cursor.selectedGridPos.y)
      checkedLowerThanLastRow = checkedLowerThanLastRow or lowestY < grid.gridHeight
    end
  end
  assert(checkedLowerThanLastRow, "no column ends above the last row, so the test checked nothing new")
end

local function testConfirmingTheFocusedBackButtonReturnsToTheMenu()
  local scene = sceneOnLastRow()
  scene.cursor:move(GridCursor.directions.down)

  pressKey(scene, "Swap1")

  assert(scene.tab == nil and scene.menu.isVisible, "confirming back returns to the menu")
end

local function testUpFromTheBackButtonReturnsToTheLastRow()
  local scene = sceneOnLastRow()
  local lastRow = scene.cursor.target.gridHeight
  scene.cursor:move(GridCursor.directions.down)

  pressKey(scene, "Up")

  assert(scene.uiRoot.focusedChild[InputSource.anyPlayer] == scene.cursor and scene.cursor.isVisible,
    "up gives the focus back to the rows")
  assert(scene.cursor.selectedGridPos.y == lastRow, "the cursor is back on the last row")
end

testOneModUsesTheSingularText()
testSeveralModsUseThePluralText()
testTitleReadsModManagement()
testTabNamesAreCapitalized()
testTopLevelMenuIsCentered()
testOpenTabReplacesTheMenuWithACenteredTab()
testOpenTabShowsACenteredBackButtonBelowTheList()
testClickingTheBackButtonReturnsToTheMenu()
testDownFromTheLastRowFocusesTheBackButton()
testDownFromTheLowestButtonOfEveryColumnFocusesTheBackButton()
testConfirmingTheFocusedBackButtonReturnsToTheMenu()
testUpFromTheBackButtonReturnsToTheLastRow()
