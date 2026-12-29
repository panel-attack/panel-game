local ModManagementScene = require("client.src.scenes.ModManagementScene")
local ModFolderTree = require("client.src.mods.ModFolderTree")
local ModSettings = require("client.src.mods.ModSettings")
local ModLoader = require("client.src.mods.ModLoader")
local InputSource = require("client.src.input.InputSource")
local NavigationStack = require("client.src.NavigationStack")
local touchHandler = require("client.src.ui.touchHandler")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local consts = require("common.engine.consts")
local system = require("client.src.system")
local TestScreen = require("client.tests.TestScreen")
local NotificationCenter = require("client.src.ui.NotificationCenter")
local getNode = require("client.tests.ModFolderTreeUtils").getNode

local assertEqual = TestUtils.assertEqual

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

-- A mod inside a hidden folder is offered off and hidden, never shown, and the hidden folder itself all three
local function testARowIsOfferedOnlyTheStatusesItsFolderAllows()
  local mods = {
    {id = "brock", path = "characters/Pack/Brock", isVisible = true, subIds = {}},
    {id = "chocola", path = "characters/chocola", isVisible = true, subIds = {}},
  }
  local tree = ModFolderTree.fromMods(mods, "characters", ModSettings("modManagementTests"))
  tree.settings:setStatus("characters", "Pack", "hidden")

  local inside = table.concat(ModManagementScene.getAllowedStatuses(tree, getNode(tree, "Pack/Brock")), ",")
  local folder = table.concat(ModManagementScene.getAllowedStatuses(tree, getNode(tree, "Pack")), ",")

  assert(inside == "off,hidden", "a mod in a hidden folder is offered " .. inside)
  assert(folder == "off,hidden,shown", "a folder at the top level is offered " .. folder)
end

-- Every row's status picker offers what its folder allows, with its status picked
local function testEveryRowsPickerOffersTheStatusesItsFolderAllows()
  local scene = ModManagementScene()
  local tree = scene.tab.loader.tree
  for i, row in ipairs(scene.rows) do
    local picker = scene.rowItems[i].statusPicker
    assert(picker)
    local offered = table.concat(picker.values, ",")
    local allowed = table.concat(ModManagementScene.getAllowedStatuses(tree, row.node), ",")
    assert(offered == allowed, "row " .. i .. " offers " .. offered .. ", its folder allows " .. allowed)
    assert(picker.value == tree:getEffectiveStatus(row.node), "row " .. i .. " has " .. tostring(picker.value) .. " picked")
  end
end

-- Dispatches one frame to the scene in which a key of every device is down
---@param scene table
---@param keyName string
local function pressKey(scene, keyName)
  TestInput.dispatchToScene(scene, UIKeyPress(keyName))
end

-- Moves the presses from the tabs the scene opens on to its rows, as down does, and selects the row at the index
---@param scene ModManagementScene
---@param index integer
local function selectRow(scene, index)
  pressKey(scene, "Down")
  scene.rowsMenu:setSelectedIndex(index)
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
    local statusPicker = rowItem.statusPicker
    if statusPicker and statusPicker.selectedIndex > 1 then
      return i
    end
  end
  error("every row of the Characters tab has its lowest status picked")
end

-- Left and right on a mod's row change nothing: the status picker is how a status changes
local function testLeftAndRightOnAModsRowChangeNoStatus()
  withRecordedModChanges(function(calls)
    local scene = ModManagementScene()
    local index = firstMovableModRow(scene)
    selectRow(scene, index)
    local rowCount = #scene.rows

    pressKey(scene, "Left")
    pressKey(scene, "Right")

    assertEqual(#calls, 0, "The changes left and right asked for")
    assertEqual(#scene.rows, rowCount, "The rows after left and right")
  end)
end

-- Swap 1 on a mod's row opens its status picker; picking another status with it asks for that status, and Swap 2 closes it
-- without asking for any
local function testSwap1OnAModsRowOpensItsStatusPicker()
  withRecordedModChanges(function(calls)
    local scene = ModManagementScene()
    local index = firstMovableModRow(scene)
    local row = scene.rows[index]
    selectRow(scene, index)
    local picker = scene.rowItems[index].statusPicker

    pressKey(scene, "Swap1")
    assert(picker)
    assert(picker.isOpen, "Swap 1 on a mod's row didn't open its status picker")
    assertEqual(picker.popup.parent, scene.uiRoot, "The element the status list is put on")

    pressKey(scene, "Swap2")
    assert(picker)
    assert(not picker.isOpen, "Swap 2 didn't close the status picker")
    assertEqual(#calls, 0, "The changes asked for after Swap 2")

    pressKey(scene, "Swap1")
    assert(picker)
    pressKey(scene, picker.selectedIndex > 1 and "Up" or "Down")
    local highlighted = picker.values[picker.popup.list.highlightedIndex]
    pressKey(scene, "Swap1")

    assert(#calls == 1 and calls[1].name == "status", "the pick asked for " .. #calls .. " changes")
    assert(calls[1].node == row.node and calls[1].value == highlighted, "the pick asked for " .. tostring(calls[1].value))
    assert(not assert(scene.rowItems[index].statusPicker).isOpen, "the rebuilt row's picker is open")
  end)
end

-- Swap 1 on a folder's row opens its status picker and leaves the folder open
local function testSwap1OnAFoldersRowOpensItsStatusPicker()
  withRecordedModChanges(function(calls)
    local scene = ModManagementScene()
    local index = firstFolderRow(scene)
    selectRow(scene, index)
    local folder = scene.rows[index]

    pressKey(scene, "Swap1")

    assert(assert(scene.rowItems[index].statusPicker).isOpen, "Swap 1 on a folder's row didn't open its status picker")
    assert(not scene.collapsedKeys[scene.tab][folder.node.key], "Swap 1 closed the folder")
    assertEqual(#calls, 0, "The changes Swap 1 asked for")
  end)
end

-- Left closes a folder and right opens it, each only once, and neither changes its status
local function testLeftClosesAFolderAndRightOpensIt()
  withRecordedModChanges(function(calls)
    local scene = ModManagementScene()
    local index = firstFolderRow(scene)
    selectRow(scene, index)
    local folder = scene.rows[index]
    local rowCount = #scene.rows

    pressKey(scene, "Left")
    pressKey(scene, "Left")

    assert(scene.collapsedKeys[scene.tab][folder.node.key], "left didn't close the folder")
    assert(#scene.rows < rowCount, "the closed folder still shows its rows")
    assertEqual(scene.rowsMenu.selectedIndex, index, "The row selected after left")

    pressKey(scene, "Right")
    pressKey(scene, "Right")

    assertEqual(#scene.rows, rowCount, "The rows after right")
    assertEqual(#calls, 0, "The changes left and right asked for")
  end)
end

local function testTauntUpPicksARowUpToMoveWithinItsFolderAndDropsIt()
  withRecordedModChanges(function(calls)
    local scene = ModManagementScene()
    local index = firstMovableModRow(scene)
    local node = scene.rows[index].node
    selectRow(scene, index)

    pressKey(scene, "TauntUp")

    assert(scene.movingNode == node, "Taunt Up didn't pick the row up")
    assert(scene.rowItems[index].isMoving and scene.rowsMenu.selectedIndex == index, "the selected row isn't the one moving")
    for i, item in ipairs(scene.rowItems) do
      assert(item.statusPicker == nil, "row " .. i .. " offers its statuses while a row moves")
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
    assert(scene.rowItems[index].statusPicker ~= nil, "the dropped row doesn't offer its statuses")
  end)
end

-- Dragging a row by its grip past the middles of two rows of its folder moves it two places
local function testDraggingARowByItsGripMovesItPastTheRowsItPassed()
  withRecordedModChanges(function(calls)
    local scene = TestScreen.layOutScene(ModManagementScene())
    local index = firstMovableModRow(scene)
    local row = scene.rows[index]
    assert(row.siblingCount - row.position >= 2, "the row has fewer than two rows below it in its folder")
    local item = scene.rowItems[index]
    local rowStep = scene.rowItems[index + 1].layoutRect.y - item.layoutRect.y

    assert(item.grip):onTouch(0, 100)
    assert(item.grip):onDrag(0, 100 + rowStep)
    assert(item.grip):onRelease(0, 100 + 2.5 * rowStep)

    assert(#calls == 1 and calls[1].name == "move", "the drop asked for " .. #calls .. " changes")
    assert(calls[1].node == row.node and calls[1].value == 2, "the drop asked to move by " .. tostring(calls[1].value))
  end)
end

-- The screen opens with its tabs selected, where right switches tab; down reaches the rows and up from the first row the tabs
local function testItOpensOnTheTabsWhereRightSwitchesTab()
  local scene = ModManagementScene()

  assert(scene.isTabsFocused and scene.tabGroup:hasFocus(InputSource.anyPlayer), "the screen didn't open on the tabs")
  assert(scene.tabsItem.isSelected and not scene.rowItems[1].isSelected, "the selection isn't on the tabs")

  pressKey(scene, "Right")

  assert(scene.tab == ModManagementScene.TABS[2], "right on the tabs didn't open the second tab")
  assert(scene.isTabsFocused, "switching tab left the tabs")

  pressKey(scene, "Down")

  assert(not scene.isTabsFocused and scene.rowItems[1].isSelected, "down from the tabs didn't reach the rows")

  pressKey(scene, "Up")

  assert(scene.isTabsFocused and scene.tabsItem.isSelected, "up from the first row didn't return to the tabs")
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

-- The top bar's arrow and Swap 2 leave, so the rows end with Open Save Directory where the system can open it, with no Back row
local function testTheRowsEndWithoutABackRow()
  local scene = ModManagementScene()
  local items = scene.rowsMenu.menuItems
  for _, item in ipairs(items) do
    assert(not (item.title and item.title.text == "back"), "a row is Back")
  end
  if system.supportsSaveDirectoryOpen() then
    assert(items[#items].title.text == "op_openSaveDir", "the last row isn't Open Save Directory")
  end
end

-- The Built-in folder's card names it once, over how many mods it holds, rather than over where it came from as a mod's does
local function testTheBuiltinFoldersCardShowsItsModCount()
  local scene = ModManagementScene()
  for i, row in ipairs(scene.rows) do
    if row.node.key == ModFolderTree.BUILTIN then
      selectRow(scene, i)
      assert(scene.detailsOrigin.text == ModManagementScene.getModCountLocalizationKey(row.modCount),
             "the Built-in folder's card shows " .. scene.detailsOrigin.text .. " under its name")
      return
    end
  end
  error("no Built-in folder row")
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

-- Returns the names a row's status picker offers, joined by commas
---@param item ModMenuItem
---@return string
local function pickerNames(item)
  local names = {}
  for i, choice in ipairs(assert(item.statusPicker).choiceTexts) do
    names[i] = choice.text
  end
  return table.concat(names, ", ")
end

-- A mod in a bundle names its statuses by what they do for the bundle, on its own row and under the bundle; the bundle names
-- its own as every other mod does
local function testAModInABundleNamesItsStatusesByTheBundle()
  withCharacterTree({aCharacter("duo", "characters/Bundles/Duo", {"solo"}), aCharacter("solo", "characters/Others/Solo")}, function()
    local scene = ModManagementScene()
    local ownIndex, linkedIndex = rowsOf(scene, "Others/Solo")
    local bundleIndex = rowsOf(scene, "Bundles/Duo")
    local bundleNames = "mod_manage_off, mod_manage_in_bundle, mod_manage_also_shown"

    assertEqual(pickerNames(scene.rowItems[ownIndex]), bundleNames, "The statuses Solo's own row offers")
    assertEqual(pickerNames(scene.rowItems[linkedIndex]), bundleNames, "The statuses Solo's row under Duo offers")
    assertEqual(pickerNames(scene.rowItems[bundleIndex]), "mod_manage_off, mod_manage_hidden, mod_manage_shown",
                "The statuses Duo's row offers")

    scene:toggleMoving(scene.rows[ownIndex])

    assertEqual(assert(scene.rowItems[linkedIndex].statusLabel).text, "mod_manage_also_shown", "Solo's status under Duo while it moves")
  end)
end

-- Returns the texts of the notifications the function showed, on a notification center of its own
---@param showing fun()
---@return string
local function notificationsShownBy(showing)
  local gameCenter = GAME.notificationCenter
  GAME.notificationCenter = NotificationCenter({})
  showing()
  local texts = {}
  for i, notification in ipairs(GAME.notificationCenter.notifications) do
    texts[i] = notification.label.text
  end
  GAME.notificationCenter = gameCenter
  return table.concat(texts, ", ")
end

-- Hiding the last shown mod is refused, and a notification says why
local function testHidingTheLastShownModSaysOneMustStayShown()
  withCharacterTree({aCharacter("solo", "characters/Solo")}, function()
    local scene = ModManagementScene()
    local row = scene.rows[rowsOf(scene, "Solo")]

    local shown = notificationsShownBy(function()
      scene:setStatus(row, "hidden")
    end)

    assertEqual(shown, "notification_mods_last_shown", "The notifications shown")
    assertEqual(scene.tab.loader.tree:getEffectiveStatus(row.node), "shown", "Solo's status")
  end)
end

-- Turning off the last mod a bundle plays is refused, and a notification says why
local function testTurningOffABundlesLastModSaysTheBundleNeedsOne()
  withCharacterTree({aCharacter("duo", "characters/Bundles/Duo", {"solo"}), aCharacter("solo", "characters/Others/Solo"),
                     aCharacter("other", "characters/Other")}, function()
    local scene = ModManagementScene()
    local row = scene.rows[rowsOf(scene, "Others/Solo")]

    local shown = notificationsShownBy(function()
      scene:setStatus(row, "off")
    end)

    assertEqual(shown, "notification_mods_bundle_needs_one", "The notifications shown")
    assertEqual(scene.tab.loader.tree:getEffectiveStatus(row.node), "shown", "Solo's status")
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
    selectRow(scene, index)
    pressKey(scene, "TauntUp")

    scene.rowsMenu:onScroll(0, -1)

    assert(scene.movingNode ~= nil, "the wheel dropped the row")
    assert(scene.rowsMenu.selectedIndex == index, "the wheel moved the selection off the row picked up to " .. scene.rowsMenu.selectedIndex)
  end)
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

      scene:setStatus(scene.rows[1], "off")
      assert(soundCount() - before == 1, "a refused status change played " .. soundCount() - before .. " sounds")

      before = soundCount()
      pressKey(scene, "Right")
      assert(soundCount() - before == 1, "a tab change played " .. soundCount() - before .. " sounds")
    end)
  end)
end

-- Runs the test with a new mod management scene's elements in the game's ui tree, where touches reach them, laid out, taking
-- them away and letting go of the touch afterwards
---@param test fun(scene: ModManagementScene)
local function withSceneOnRoot(test)
  local scene = ModManagementScene()
  GAME.uiRoot:addChild(scene.uiRoot)
  scene.uiRoot:setVisibility(true)
  GAME.uiRoot:layOut()
  local ok, err = pcall(test, scene)
  touchHandler:release(0, 0)
  scene.uiRoot:detach()
  if not ok then
    error(err, 0)
  end
end

-- Taps the point
---@param x number
---@param y number
local function tap(x, y)
  touchHandler:touch(x, y)
  touchHandler:release(x, y)
end

local function testTheWheelOverTheRowsGivesThemThePressesFromTheTabs()
  withSceneOnRoot(function(scene)
    pressKey(scene, "Up")
    local firstRow = scene.rowsMenu.menuItems[1]
    local x, y = firstRow:getScreenPos()

    touchHandler:scroll(x + firstRow.layoutRect.width / 2, y + firstRow.layoutRect.height / 2, 0, -1)

    assert(not scene.isTabsFocused and scene.rowsMenu.selectedIndex == 2, "the wheel didn't select the second row for the rows' presses")
    assert(not scene.tabsItem.isSelected, "the tabs stay selected beside the row the wheel selected")
  end)
end

-- A touch on a row's grip column, above the grip drawn there but inside the row, picks the row up, and dragging it past the
-- middles of two rows of its folder moves it two places
local function testATouchAboveTheGripInItsRowDragsTheRow()
  withRecordedModChanges(function(calls)
    withSceneOnRoot(function(scene)
      local index = firstMovableModRow(scene)
      local row = scene.rows[index]
      assert(row.siblingCount - row.position >= 2, "the row has fewer than two rows below it in its folder")
      local item = scene.rowItems[index]
      local rowStep = scene.rowItems[index + 1].layoutRect.y - item.layoutRect.y
      local grip = assert(item.grip)
      local gripX = grip:getScreenPos()
      local _, rowY = item:getScreenPos()
      local x, y = gripX + grip.layoutRect.width / 2, rowY + 2

      touchHandler:touch(x, y)
      assert(item:isBeingMoved(), "the touch above the grip didn't pick the row up")
      touchHandler:drag(x, y + rowStep)
      touchHandler:release(x, y + 2.5 * rowStep)

      assert(#calls == 1 and calls[1].name == "move", "the drop asked for " .. #calls .. " changes")
      assert(calls[1].node == row.node and calls[1].value == 2, "the drop asked to move by " .. tostring(calls[1].value))
    end)
  end)
end

-- A tap on a mod's row beside its status picker opens the picker, as a select on the row does
local function testATapOnAModsRowBesideItsPickerOpensIt()
  withRecordedModChanges(function(calls)
    withSceneOnRoot(function(scene)
      local item = scene.rowItems[firstMovableModRow(scene)]
      local titleX, titleY = item.title:getScreenPos()

      tap(titleX + 2, titleY + 2)

      assert(assert(item.statusPicker).isOpen, "the tap on the mod's name didn't open its status picker")
      assertEqual(#calls, 0, "The changes the tap asked for")
    end)
  end)
end

-- A tap on a folder's chevron closes the folder
local function testATapOnAFoldersChevronClosesIt()
  withSceneOnRoot(function(scene)
    local index = firstFolderRow(scene)
    selectRow(scene, index)
    GAME.uiRoot:layOut()
    local folder = scene.rows[index]
    local chevron = assert(scene.rowItems[index].chevron)
    local x, y = chevron:getScreenPos()

    tap(x + chevron.layoutRect.width / 2, y + chevron.layoutRect.height / 2)

    assert(scene.collapsedKeys[scene.tab][folder.node.key], "the tap on the chevron didn't close the folder")
  end)
end

-- A tap on a folder's row beside its chevron opens its status picker and leaves the folder open
local function testATapOnAFoldersRowBesideItsChevronOpensItsPicker()
  withSceneOnRoot(function(scene)
    local index = firstFolderRow(scene)
    local folder = scene.rows[index]
    local item = scene.rowItems[index]
    local titleX, titleY = item.title:getScreenPos()

    tap(titleX + 2, titleY + 2)

    assert(assert(item.statusPicker).isOpen, "the tap on the folder's name didn't open its status picker")
    assert(not scene.collapsedKeys[scene.tab][folder.node.key], "the tap on the folder's name closed it")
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
      withSceneOnRoot(function(scene)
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
    end)
  end)
end

-- The details beside the list show the selected mod, and nothing while Open Save Directory, after the mods, is selected
local function testTheDetailsShowNothingWhileARowAfterTheModsIsSelected()
  local scene = ModManagementScene()
  local items = scene.rowsMenu.menuItems
  local firstMod = firstMovableModRow(scene)

  selectRow(scene, #items)
  assert(not scene.details.isVisible, "the details show " .. scene.detailsName.text .. " while a row after the mods is selected")

  selectRow(scene, firstMod)
  assert(scene.details.isVisible, "the details stay hidden once a mod is selected")
end

-- Returns the scene laid out on a screen of the size
---@param width number
---@param height number
---@return ModManagementScene
local function layOutAt(width, height)
  local scene = ModManagementScene()
  TestScreen.put(scene.uiRoot, width, height)
  scene:layOut()
  return scene
end

-- Runs the test with the Characters tab showing a folder of mods whose names fit a row at their size, whatever the save
-- folder holds
---@param test fun()
local function withShortNamedMods(test)
  local mods = {}
  for i = 1, 4 do
    mods[i] = aCharacter("Mod" .. i, "characters/Pack/Mod" .. i)
  end
  mods[#mods + 1] = aCharacter("Solo", "characters/Solo")
  withCharacterTree(mods, test)
end

-- Asserts the parts of the scene are one column of the width at the left, top to bottom: the top bar, the tabs, the selected
-- mod's card and the rows, each row as wide as the column
---@param scene ModManagementScene
---@param columnX number
---@param columnWidth number
local function assertOneColumn(scene, columnX, columnWidth)
  local bottom = 0
  local parts = {topBar = scene.page.topBar, tabsItem = scene.tabsItem, details = scene.details, rowsMenu = scene.rowsMenu}
  for _, name in ipairs({"topBar", "tabsItem", "details", "rowsMenu"}) do
    local part = parts[name]
    assert(part, "the scene has no " .. name)
    local x, y = part:getScreenPos()
    assertEqual(x, columnX, "The left of the " .. name)
    assertEqual(part.layoutRect.width, columnWidth, "The width of the " .. name)
    assert(y >= bottom, "the " .. name .. " starts above the part before it ends")
    bottom = y + part.layoutRect.height
  end
  for _, item in ipairs(scene.rowsMenu.menuItems) do
    assertEqual(item.layoutRect.width, columnWidth, "The width of a row")
  end
end

-- On a phone the top bar, the tabs, the selected mod's card and the rows take the screen's width less 12 each side, the tabs
-- as wide as each other and every row's name inside its row
local function testOnAPhoneThePartsAreOneColumnInsideTheScreen()
  local scene = layOutAt(390, 844)

  assertOneColumn(scene, 12, 366)
  local tabs = scene.tabGroup.buttons
  for i = 2, #tabs do
    assert(math.abs(tabs[i].layoutRect.width - tabs[1].layoutRect.width) <= 2, "the tabs should be as wide as each other")
  end
  for _, item in ipairs(scene.rowItems) do
    local itemX = item:getScreenPos()
    local titleX = item.title:getScreenPos()
    assert(titleX + item.title.drawable:getWidth() <= itemX + item.layoutRect.width,
           "the name " .. item.title.text .. " runs out of its row")
    local statusPicker = assert(item.statusPicker)
    local pickerX = statusPicker:getScreenPos()
    assert(pickerX + statusPicker.layoutRect.width <= itemX + item.layoutRect.width,
           "the status of " .. item.title.text .. " runs out of its row")
    assertEqual(statusPicker.label.shownFontSize, 16, "The size of the status of " .. item.title.text)
  end
end

-- On a screen of the canvas's shape the column is 720 wide in the middle, room for every row's name and statuses at their size
local function testAtTheCanvasSizeTheColumnIs720Wide()
  local scene = layOutAt(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)

  assertOneColumn(scene, (consts.CANVAS_WIDTH - 720) / 2, 720)
  for _, item in ipairs(scene.rowItems) do
    assertEqual(item.title.shownFontSize, 18, "The size of the name " .. item.title.text)
    assertEqual(assert(item.statusPicker).label.shownFontSize, 16, "The size of the status of " .. item.title.text)
  end
end

-- A folder's card has no image, its name starting at the card's left, and is as high as a mod's, so the rows stay put
local function testAFoldersCardHasNoImageAndIsAsHighAsAMods()
  local scene = layOutAt(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  assert(scene.rows[1].node.mod == nil, "the first row is a folder")

  local cardX = scene.details:getScreenPos()
  local nameX = scene.detailsName:getScreenPos()
  assertEqual(nameX, cardX + 22, "The left of a folder's name, the card's padding")
  local folderCardHeight = scene.details.layoutRect.height

  selectRow(scene, firstMovableModRow(scene))
  scene:layOut()
  assert(scene.imageBox.isVisible, "a mod's card shows its image")
  assertEqual(scene.details.layoutRect.height, folderCardHeight, "The height of a mod's card")
end

-- Mod management names itself Mods, and its top bar's back arrow leaves
local function testTheTopBarsBackArrowLeaves()
  local scene = ModManagementScene()
  local leaves = 0
  scene.leave = function()
    leaves = leaves + 1
  end
  assertEqual(scene:getTitle(), loc("menu_mods"), "The scene's title")

  scene.page.topBar.backButton:onClick()

  assertEqual(leaves, 1, "The times the back arrow left")
end

testOneModUsesTheSingularText()
testSeveralModsUseThePluralText()
testTabNamesAreCapitalized()
testARowIsOfferedOnlyTheStatusesItsFolderAllows()
testEveryRowsPickerOffersTheStatusesItsFolderAllows()
testLeftAndRightOnAModsRowChangeNoStatus()
testLeftClosesAFolderAndRightOpensIt()
testSwap1OnAFoldersRowOpensItsStatusPicker()
testSwap1OnAModsRowOpensItsStatusPicker()
testTauntUpPicksARowUpToMoveWithinItsFolderAndDropsIt()
testDraggingARowByItsGripMovesItPastTheRowsItPassed()
testItOpensOnTheTabsWhereRightSwitchesTab()
testTheRowsEndWithoutABackRow()
testTheBuiltinFoldersCardShowsItsModCount()
testSwap2LeavesFromAnyRow()
testOnlyTheOwnRowOfAModListedUnderABundleIsPickedUp()
testATopLevelSubModUnderABundleNamesNoEmptyFolder()
testAModInABundleNamesItsStatusesByTheBundle()
testHidingTheLastShownModSaysOneMustStayShown()
testTurningOffABundlesLastModSaysTheBundleNeedsOne()
testTheWheelMovesNoSelectionWhileARowIsPickedUp()
testTheWheelOverTheRowsGivesThemThePressesFromTheTabs()
testAStatusChangeAndATabChangePlayOneSoundEach()
testADragAlongALongListScrollsItAndChangesNoRow()
testATouchAboveTheGripInItsRowDragsTheRow()
testATapOnAModsRowBesideItsPickerOpensIt()
testATapOnAFoldersChevronClosesIt()
testATapOnAFoldersRowBesideItsChevronOpensItsPicker()
testTheDetailsShowNothingWhileARowAfterTheModsIsSelected()
withShortNamedMods(testOnAPhoneThePartsAreOneColumnInsideTheScreen)
withShortNamedMods(testAtTheCanvasSizeTheColumnIs720Wide)
testTheTopBarsBackArrowLeaves()
withShortNamedMods(testAFoldersCardHasNoImageAndIsAsHighAsAMods)
