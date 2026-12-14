local ModManagementScene = require("client.src.scenes.ModManagementScene")
local TestScreen = require("client.tests.TestScreen")
local ModFolderTree = require("client.src.mods.ModFolderTree")
local ModSettings = require("client.src.mods.ModSettings")
local ModLoader = require("client.src.mods.ModLoader")
local InputSource = require("client.src.input.InputSource")
local input = require("client.src.inputManager")
local NavigationStack = require("client.src.NavigationStack")
local touchHandler = require("client.src.ui.touchHandler")
local Localization = require("client.src.localization")

local function testOneModUsesTheSingularText()
  local key = ModManagementScene.getModCountLocalizationKey(1)
  assert(key == "mod_manage_mod_count_one", "expected the singular key, got " .. key)
end

local function testSeveralModsUseThePluralText()
  local key = ModManagementScene.getModCountLocalizationKey(2)
  assert(key == "mod_manage_mod_count", "expected the plural key, got " .. key)
end

local function testTabNamesAreCapitalized()
  local expected = {"Characters", "Stages", "Panel Sets"}
  for i, tab in ipairs(ModManagementScene.TABS) do
    assert(loc(tab.title) == expected[i], "expected " .. expected[i] .. ", got " .. loc(tab.title))
  end
end

-- Every tab's name fits its tab in every language
local function testTheTabNamesFitInEveryLanguage()
  local languageCode = Localization:getCurrentLanguageCode()
  local failures = {}
  for _, code in ipairs(Localization:get_list_codes()) do
    GAME:setLanguage(code)
    local ok, err = pcall(function()
      TestScreen.layOutScene(ModManagementScene())
    end)
    if not ok then
      failures[#failures + 1] = code .. ": " .. tostring(err)
    end
  end
  GAME:setLanguage(languageCode)
  assert(#failures == 0, table.concat(failures, "\n"))
end

-- A mod inside a hidden folder is offered off and hidden, never shown, and the hidden folder itself all three
local function testARowIsOfferedOnlyTheStatusesItsFolderAllows()
  local mods = {
    {id = "brock", path = "characters/Pack/Brock", isVisible = true, subIds = {}},
    {id = "chocola", path = "characters/chocola", isVisible = true, subIds = {}},
  }
  local tree = ModFolderTree.fromMods(mods, "characters", ModSettings("modManagementTests"))
  tree.settings:setStatus("characters", "Pack", "hidden")

  local inside = table.concat(ModManagementScene.getAllowedStatuses(tree, tree:getNodeByKey("Pack/Brock")), ",")
  local folder = table.concat(ModManagementScene.getAllowedStatuses(tree, tree:getNodeByKey("Pack")), ",")

  assert(inside == "off,hidden", "a mod in a hidden folder is offered " .. inside)
  assert(folder == "off,hidden,shown", "a folder at the top level is offered " .. folder)
end

-- Every row's status group offers what its folder allows, with its status picked
local function testEveryRowsGroupOffersTheStatusesItsFolderAllows()
  local scene = ModManagementScene()
  local tree = scene.tab.loader.tree
  for i, row in ipairs(scene.rows) do
    local group = scene.rowItems[i].statusGroup
    local offered = table.concat(group.values, ",")
    local allowed = table.concat(ModManagementScene.getAllowedStatuses(tree, row.node), ",")
    assert(offered == allowed, "row " .. i .. " offers " .. offered .. ", its folder allows " .. allowed)
    assert(group.value == tree:getEffectiveStatus(row.node), "row " .. i .. " has " .. tostring(group.value) .. " picked")
  end
end

-- Dispatches one frame to the scene in which a key of every device is down
---@param scene table
---@param keyName string
local function pressKey(scene, keyName)
  input.everyDevice.isDown[keyName] = 1
  scene:dispatchPresses(1 / 60)
  input.everyDevice.isDown[keyName] = nil
end

-- Runs the test with ModLoader's saving calls recording what they were asked instead of changing any mod's settings
---@param test fun(calls: table[])
local function withRecordedModChanges(test)
  local setStatus, move = ModLoader.setModStatusAndRefresh, ModLoader.moveModInDisplayOrder
  local calls = {}
  ModLoader.setModStatusAndRefresh = function(loader, node, status)
    calls[#calls + 1] = {name = "status", node = node, value = status}
    return false
  end
  ModLoader.moveModInDisplayOrder = function(loader, node, offset)
    calls[#calls + 1] = {name = "move", node = node, value = offset}
    return false
  end
  local ok, err = pcall(test, calls)
  ModLoader.setModStatusAndRefresh, ModLoader.moveModInDisplayOrder = setStatus, move
  if not ok then
    error(err, 0)
  end
end

-- Returns the index of the first row of a mod that can move down within its folder
---@param scene ModManagementScene
---@return integer
local function firstMovableModRow(scene)
  for i, row in ipairs(scene.rows) do
    if row.node.mod and not row.linkedFrom and row.position < row.siblingCount then
      return i
    end
  end
  error("the Characters tab has no mod that can move down")
end

-- Returns the index of the first folder's row, wherever the save folder's own mods put it
---@param scene ModManagementScene
---@return integer
local function firstFolderRow(scene)
  for i, rowItem in ipairs(scene.rowItems) do
    if rowItem.chevron then
      return i
    end
  end
  error("the Characters tab has no folder")
end

-- Returns the index of the first row that has a status before the one picked
---@param scene ModManagementScene
---@return integer
local function firstRowWithALowerStatus(scene)
  for i, rowItem in ipairs(scene.rowItems) do
    if rowItem.statusGroup and rowItem.statusGroup.selectedIndex > 1 then
      return i
    end
  end
  error("every row of the Characters tab has its lowest status picked")
end

local function testLeftOnARowAsksForTheStatusBeforeIts()
  withRecordedModChanges(function(calls)
    local scene = ModManagementScene()
    local index = firstRowWithALowerStatus(scene)
    scene.rowsMenu:setSelectedIndex(index)
    local row = scene.rows[index]
    local group = scene.rowItems[index].statusGroup
    local before = group.values[group.selectedIndex - 1]

    pressKey(scene, "Left")

    assert(#calls == 1 and calls[1].name == "status", "left asked for " .. #calls .. " changes")
    assert(calls[1].node == row.node and calls[1].value == before, "left asked for " .. tostring(calls[1].value))
  end)
end

local function testSwap1OpensAndClosesAFolder()
  local scene = ModManagementScene()
  local index = firstFolderRow(scene)
  scene.rowsMenu:setSelectedIndex(index)
  local folder = scene.rows[index]
  local rowCount = #scene.rows

  pressKey(scene, "Swap1")

  assert(scene.collapsedKeys[scene.tab][folder.node.key], "Swap 1 didn't close the folder")
  assert(#scene.rows < rowCount, "the closed folder still shows its rows")
  assert(scene.rowsMenu.selectedIndex == index, "the selection left the folder's row")

  pressKey(scene, "Swap1")

  assert(#scene.rows == rowCount, "Swap 1 didn't open the folder again")
end

local function testTauntUpPicksARowUpToMoveWithinItsFolderAndDropsIt()
  withRecordedModChanges(function(calls)
    local scene = ModManagementScene()
    local index = firstMovableModRow(scene)
    local node = scene.rows[index].node
    scene.rowsMenu:setSelectedIndex(index)

    pressKey(scene, "TauntUp")

    assert(scene.movingNode == node, "Taunt Up didn't pick the row up")
    assert(scene.rowItems[index].isMoving and scene.rowsMenu.selectedIndex == index, "the selected row isn't the one moving")
    for i, item in ipairs(scene.rowItems) do
      assert(item.statusGroup == nil, "row " .. i .. " offers its statuses while a row moves")
    end

    pressKey(scene, "Down")

    assert(#calls == 1 and calls[1].name == "move", "down asked for " .. #calls .. " changes")
    assert(calls[1].node == node and calls[1].value == 1, "down asked to move by " .. tostring(calls[1].value))
    assert(scene.rowsMenu.selectedIndex == index, "down moved the selection instead of the row")

    pressKey(scene, "Up")

    assert(#calls == 2 and calls[2].name == "move", "up asked for " .. #calls - 1 .. " changes")
    assert(calls[2].node == node and calls[2].value == -1, "up asked to move by " .. tostring(calls[2].value))

    pressKey(scene, "TauntUp")

    assert(scene.movingNode == nil, "Taunt Up didn't drop the row")
    assert(scene.rowItems[index].statusGroup ~= nil, "the dropped row doesn't offer its statuses")
  end)
end

-- Dragging a row by its grip past the middles of two rows of its folder moves it two places
local function testDraggingARowByItsGripMovesItPastTheRowsItPassed()
  withRecordedModChanges(function(calls)
    local scene = ModManagementScene()
    TestScreen.layOutScene(scene)
    local index = firstMovableModRow(scene)
    local row = scene.rows[index]
    assert(row.siblingCount - row.position >= 2, "the row has fewer than two rows below it in its folder")
    local item = scene.rowItems[index]
    local rowStep = scene.rowItems[index + 1].layoutRect.y - item.layoutRect.y

    item.grip:onTouch(0, 100)
    item.grip:onDrag(0, 100 + rowStep)
    item.grip:onRelease(0, 100 + 2.5 * rowStep)

    assert(#calls == 1 and calls[1].name == "move", "the drop asked for " .. #calls .. " changes")
    assert(calls[1].node == row.node and calls[1].value == 2, "the drop asked to move by " .. tostring(calls[1].value))
  end)
end

local function testUpFromTheFirstRowReachesTheTabsWhereRightSwitchesTab()
  local scene = ModManagementScene()

  pressKey(scene, "Up")

  assert(scene.isTabsFocused and scene.tabGroup:hasFocus(InputSource.anyPlayer), "up from the first row didn't reach the tabs")
  assert(scene.tabsItem.isSelected and not scene.rowItems[1].isSelected, "the selection didn't move to the tabs")

  pressKey(scene, "Right")

  assert(scene.tab == ModManagementScene.TABS[2], "right on the tabs didn't open the second tab")
  assert(scene.isTabsFocused, "switching tab left the tabs")

  pressKey(scene, "Down")

  assert(not scene.isTabsFocused and scene.rowItems[1].isSelected, "down from the tabs didn't return to the rows")
end

-- Returns a scene whose leaving is recorded instead of popping the navigation stack
---@return ModManagementScene scene
---@return {count: integer} leaves
local function sceneRecordingLeaves()
  local scene = ModManagementScene()
  local leaves = {count = 0}
  scene.leave = function()
    leaves.count = leaves.count + 1
  end
  return scene, leaves
end

local function testTheBackRowIsLastAndLeaves()
  local scene, leaves = sceneRecordingLeaves()
  local items = scene.rowsMenu.menuItems
  scene.rowsMenu:setSelectedIndex(#items)
  assert(loc(items[#items].title.text) == loc("back"), "the last row isn't back")

  pressKey(scene, "Swap1")

  assert(leaves.count == 1, "Swap 1 on the back row didn't leave")
end

local function testSwap2LeavesFromAnyRow()
  local scene, leaves = sceneRecordingLeaves()

  pressKey(scene, "Swap2")

  assert(leaves.count == 1, "Swap 2 didn't leave")
end

-- Runs the test with the Characters tab showing a tree of the mods instead of the loaded characters
---@param mods table[]
---@param test fun()
local function withCharacterTree(mods, test)
  local loader = ModManagementScene.TABS[1].loader
  local loadedTree = loader.tree
  loader.tree = ModFolderTree.fromMods(mods, "characters", ModSettings("modManagementTreeTests"))
  local ok, err = pcall(test)
  loader.tree = loadedTree
  if not ok then
    error(err, 0)
  end
end

local ICON = love.graphics.newImage(love.image.newImageData(2, 2))

-- Returns a character for a tree, with an icon for its row
---@param id string
---@param path string
---@param subIds string[]?
---@return table
local function aCharacter(id, path, subIds)
  return {id = id, name = id, path = path, isVisible = true, subIds = subIds or {}, images = {icon = ICON}}
end

-- Returns the index of the mod's own row and of the row listing it under a bundle in another folder
---@param scene ModManagementScene
---@param key string
---@return integer? ownIndex
---@return integer? linkedIndex
local function rowsOf(scene, key)
  local ownIndex, linkedIndex
  for i, row in ipairs(scene.rows) do
    if row.node.key == key then
      if row.linkedFrom then
        linkedIndex = i
      else
        ownIndex = i
      end
    end
  end
  return ownIndex, linkedIndex
end

-- A sub mod picked up to move is moved in its own folder; its row under the bundle stays put and takes no presses
local function testOnlyTheOwnRowOfAModListedUnderABundleIsPickedUp()
  withCharacterTree({aCharacter("duo", "characters/Bundles/Duo", {"solo"}), aCharacter("solo", "characters/Others/Solo")}, function()
    local scene = ModManagementScene()
    local ownIndex, linkedIndex = rowsOf(scene, "Others/Solo")
    assert(ownIndex and linkedIndex, "Solo isn't listed both in its folder and under Duo")

    scene:toggleMoving(scene.rows[ownIndex])

    assert(scene.rowItems[ownIndex].isMoving, "Solo's own row isn't picked up")
    assert(not scene.rowItems[linkedIndex].isMoving, "Solo's row under Duo is drawn picked up too")
    assert(not scene.rowItems[linkedIndex].isEnabled, "Solo's row under Duo takes presses while its own row is picked up")
  end)
end

-- A sub mod at the top of the save folder is listed under its bundle without a note naming no folder
local function testATopLevelSubModUnderABundleNamesNoEmptyFolder()
  withCharacterTree({aCharacter("duo", "characters/Bundles/Duo", {"solo"}), aCharacter("solo", "characters/Solo")}, function()
    local scene = ModManagementScene()
    local _, linkedIndex = rowsOf(scene, "Solo")
    assert(linkedIndex, "Solo isn't listed under Duo")
    local note = scene.rowItems[linkedIndex].note

    assert(note == nil, "Solo's row under Duo notes the folder \"" .. tostring(note and note.text) .. "\"")
  end)
end

local function testTheWheelMovesNoSelectionWhileARowIsPickedUp()
  withRecordedModChanges(function()
    local scene = ModManagementScene()
    local index = firstMovableModRow(scene)
    scene.rowsMenu:setSelectedIndex(index)
    pressKey(scene, "TauntUp")

    scene.rowsMenu:onScroll(0, -1)

    assert(scene.movingNode ~= nil, "the wheel dropped the row")
    assert(scene.rowsMenu.selectedIndex == index, "the wheel moved the selection off the row picked up to " .. scene.rowsMenu.selectedIndex)
  end)
end

local function testTheWheelOverTheRowsGivesThemThePressesFromTheTabs()
  local scene = ModManagementScene()
  pressKey(scene, "Up")

  scene.rowsMenu:onScroll(0, -1)

  assert(not scene.isTabsFocused and scene.rowsMenu.selectedIndex == 2, "the wheel didn't select the second row for the rows' presses")
  assert(not scene.tabsItem.isSelected, "the tabs stay selected beside the row the wheel selected")
end

-- Runs the test with a new mod management scene on screen, on a fresh navigation stack
---@param test fun(scene: ModManagementScene)
local function withSceneOnScreen(test)
  local originalNavigationStack = GAME.navigationStack
  GAME.navigationStack = NavigationStack({})
  local ok, err = pcall(function()
    local scene = ModManagementScene()
    GAME.navigationStack:push(scene)
    GAME.navigationStack:updateSelf(1 / 60)
    test(scene)
  end)
  GAME.navigationStack = originalNavigationStack
  if not ok then
    error(err, 0)
  end
end

-- Runs the test with a new mod management scene on screen and the menu sounds counted instead of played
---@param test fun(scene: ModManagementScene, soundCount: fun(): integer)
local function whileCountingMenuSounds(test)
  local theme = GAME.theme
  local originals = {theme.playValidationSfx, theme.playMoveSfx, theme.playCancelSfx}
  local count = 0
  local function countSound()
    count = count + 1
  end
  theme.playValidationSfx, theme.playMoveSfx, theme.playCancelSfx = countSound, countSound, countSound
  local ok, err = pcall(withSceneOnScreen, function(scene)
    test(scene, function() return count end)
  end)
  theme.playValidationSfx, theme.playMoveSfx, theme.playCancelSfx = originals[1], originals[2], originals[3]
  if not ok then
    error(err, 0)
  end
end

local function testAStatusChangeAndATabChangePlayOneSoundEach()
  withRecordedModChanges(function()
    whileCountingMenuSounds(function(scene, soundCount)
      local before = soundCount()

      pressKey(scene, "Left")
      assert(soundCount() - before == 1, "a refused status change played " .. soundCount() - before .. " sounds")

      pressKey(scene, "Up")
      before = soundCount()
      pressKey(scene, "Right")
      assert(soundCount() - before == 1, "a tab change played " .. soundCount() - before .. " sounds")
    end)
  end)
end

-- A drag up a list longer than fits scrolls it, and changes nothing on the row it started on
local function testADragAlongALongListScrollsItAndChangesNoRow()
  local mods = {}
  for i = 1, 16 do
    mods[i] = aCharacter("mod" .. i, string.format("characters/Pack/Mod%02d", i))
  end
  withCharacterTree(mods, function()
    withRecordedModChanges(function(calls)
      local scene = ModManagementScene()
      GAME.uiRoot:addChild(scene.uiRoot)
      scene.uiRoot:setVisibility(true)
      local ok, err = pcall(function()
        GAME.uiRoot:layOut()
        local menu = scene.rowsMenu
        assert(select(2, menu:getMaxScroll()) > 0, "the list of 16 mods fits without scrolling")
        local x, y = scene.rowItems[6].title:getScreenPos()
        x, y = x + 4, y + 4

        touchHandler:touch(x, y)
        for step = 1, 5 do
          touchHandler:drag(x, y - 20 * step)
        end
        touchHandler:release(x, y - 100)

        assert(menu.scrollY < 0, "the drag didn't scroll the list")
        assert(#calls == 0, "the drag asked for " .. #calls .. " changes")
        assert(scene.movingNode == nil, "the drag picked a row up")
      end)
      touchHandler:release(0, 0)
      scene.uiRoot:detach()
      if not ok then
        error(err, 0)
      end
    end)
  end)
end

-- The details beside the list show the selected mod, and nothing while Back or Open Save Directory is selected
local function testTheDetailsShowNothingWhileARowAfterTheModsIsSelected()
  local scene = ModManagementScene()
  local items = scene.rowsMenu.menuItems
  local firstMod = firstMovableModRow(scene)

  scene.rowsMenu:setSelectedIndex(#items)
  assert(not scene.details.isVisible, "the details show " .. scene.detailsName.text .. " while Back is selected")

  scene.rowsMenu:setSelectedIndex(firstMod)
  assert(scene.details.isVisible, "the details stay hidden once a mod is selected")
end

testOneModUsesTheSingularText()
testSeveralModsUseThePluralText()
testTabNamesAreCapitalized()
testARowIsOfferedOnlyTheStatusesItsFolderAllows()
testEveryRowsGroupOffersTheStatusesItsFolderAllows()
testLeftOnARowAsksForTheStatusBeforeIts()
testSwap1OpensAndClosesAFolder()
testTauntUpPicksARowUpToMoveWithinItsFolderAndDropsIt()
testDraggingARowByItsGripMovesItPastTheRowsItPassed()
testUpFromTheFirstRowReachesTheTabsWhereRightSwitchesTab()
testTheBackRowIsLastAndLeaves()
testSwap2LeavesFromAnyRow()
testOnlyTheOwnRowOfAModListedUnderABundleIsPickedUp()
testATopLevelSubModUnderABundleNamesNoEmptyFolder()
testTheWheelMovesNoSelectionWhileARowIsPickedUp()
testTheWheelOverTheRowsGivesThemThePressesFromTheTabs()
testAStatusChangeAndATabChangePlayOneSoundEach()
testADragAlongALongListScrollsItAndChangesNoRow()
testTheDetailsShowNothingWhileARowAfterTheModsIsSelected()
testTheTabNamesFitInEveryLanguage()
