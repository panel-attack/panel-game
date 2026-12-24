local SetNameMenuScene = require("client.src.scenes.SetNameMenuScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local utf8 = require("common.lib.utf8Additions")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

-- Runs the test on a new menu without touching the saved name, the sounds or the navigation stack
---@param sceneParams table?
---@param testFunction fun(menu: SetNameMenuScene, recording: SceneRecording)
local function withMenu(sceneParams, testFunction)
  local originalName = config.name
  local originalLocalPlayerName = GAME.localPlayer.name
  local ok, err = pcall(SceneRecorder.run, function(recording)
    local menu = SceneRecorder.show(SetNameMenuScene(sceneParams))
    local testOk, testErr = pcall(testFunction, menu, recording)
    menu.nameField:stopEditing()
    assert(testOk, testErr)
  end)
  config.name = originalName
  GAME.localPlayer.name = originalLocalPlayerName
  assert(ok, err)
end

---@param menu SetNameMenuScene
---@param index integer
---@return MenuItem
local function rowOf(menu, index)
  return menu.menuRows.menu.menuItems[index]
end

local function testConfirmWithoutCallbackReturnsToPreviousScene()
  withMenu(nil, function(menu, recording)
    menu.nameField.value = "tester"
    menu:confirmName()
    assertEqual(config.name, "tester", "The name saved")
    assertEqual(GAME.localPlayer.name, "tester", "The local player's name")
    assertEqual(recording.configWrites, 1, "The times the config was written")
    assertEqual(recording.pops, 1, "The times confirming without onNameSet left")
  end)
  logger.trace("passed test testConfirmWithoutCallbackReturnsToPreviousScene")
end

local function testConfirmWithCallbackContinuesInsteadOfReturning()
  local callbackCount = 0
  withMenu({onNameSet = function()
    callbackCount = callbackCount + 1
  end}, function(menu, recording)
    menu.nameField.value = "tester"
    menu:confirmName()
    assertEqual(config.name, "tester", "The name saved")
    assertEqual(callbackCount, 1, "The times onNameSet was called")
    assertEqual(recording.pops, 0, "The times confirming with onNameSet left")
  end)
  logger.trace("passed test testConfirmWithCallbackContinuesInsteadOfReturning")
end

local function testBlankNameDoesNotContinue()
  local callbackCount = 0
  withMenu({onNameSet = function()
    callbackCount = callbackCount + 1
  end}, function(menu, recording)
    menu.nameField.value = ""
    menu:confirmName()
    assertEqual(callbackCount, 0, "The times a blank name continued")
    assertEqual(recording.pops, 0, "The times a blank name left")
    assertEqual(#recording.sounds, 0, "The sounds a blank name played")
  end)
  logger.trace("passed test testBlankNameDoesNotContinue")
end

-- names the server would refuse are caught before they are saved, not only blank ones
local function testNameTheServerRefusesIsNotSaved()
  local callbackCount = 0
  withMenu({onNameSet = function()
    callbackCount = callbackCount + 1
  end}, function(menu, recording)
    config.name = "before"
    menu.nameField.value = "anonymous"
    menu:confirmName()
    assertEqual(config.name, "before", "The name kept")
    assertEqual(callbackCount, 0, "The times a refused name continued")
    assertEqual(recording.pops, 0, "The times a refused name left")
  end)
  logger.trace("passed test testNameTheServerRefusesIsNotSaved")
end

-- The first row holds the field, typed into at once with the cursor after the name, and counts the name's length under its
-- title; Set name is under it
local function testTheFieldIsTheFirstRowWithItsLengthAndIsTypedIntoAtOnce()
  withMenu(nil, function(menu)
    local fieldRow = rowOf(menu, 1)
    assert(fieldRow.TYPE == "FieldMenuItem" and fieldRow.field == menu.nameField, "the first row holds the field")
    assertEqual(assert(fieldRow.title, "the field row has a title").text, "menu_name", "The field row's title")
    assertEqual(menu.nameField.value, config.name, "The field's value at first")
    assertEqual(menu.nameField.charLimit, NAME_LENGTH_LIMIT, "The field's limit")
    assert(menu.nameField.isEditing, "the field is typed into straight away")
    assertEqual(menu.nameField.offset, utf8.len(menu.nameField.value), "The characters before the cursor at first")
    menu.nameField.value = "abc"
    menu.uiRoot:update(0)
    assertEqual(assert(fieldRow.subtitle).text, "(3/" .. NAME_LENGTH_LIMIT .. ")", "The length shown")
    assertEqual(assert(rowOf(menu, 2).title).text, "mm_set_name", "The second row's title")
  end)
  logger.trace("passed test testTheFieldIsTheFirstRowWithItsLengthAndIsTypedIntoAtOnce")
end

-- The top bar names the menu, with a back arrow, whether it was opened from Profile or before going online
local function testTheTopBarNamesTheMenuWithABackArrow()
  for _, sceneParams in ipairs({{}, {onNameSet = function() end}}) do
    withMenu(sceneParams, function(menu)
      local topBar = menu.page.topBar
      assertEqual(topBar.heading.text, loc("menu_name"), "The top bar's heading")
      assert(topBar.backButton.isVisible, "the top bar has a back arrow")
      assert(menu.showsMenuBackground, "the name menu shows the menu background")
    end)
  end
  logger.trace("passed test testTheTopBarNamesTheMenuWithABackArrow")
end

local function testTheSetNameRowSavesTheNameWithTheValidationSound()
  withMenu(nil, function(menu, recording)
    menu.nameField.value = "tester"
    rowOf(menu, 2):activate(TestInput.playerSource())
    assert(config.name == "tester" and recording.pops == 1, "the row saves the name and leaves")
    assertEqual(table.concat(recording.sounds, ","), "validation", "The sounds Set name played")
  end)
  logger.trace("passed test testTheSetNameRowSavesTheNameWithTheValidationSound")
end

-- The card says why a name is refused, as the line over the field did, and the set name row is set back while it can't be used
local function testARefusedNameShowsWhyAndSetsBackTheSetNameRow()
  withMenu(nil, function(menu, recording)
    menu.nameField.value = ""
    menu:updateSelf(0)
    assertEqual(menu.status.shownText, loc("username_blank_warning"), "The card's text for a blank name")
    assert(rowOf(menu, 2).isSetBack, "the set name row is set back")
    rowOf(menu, 2):activate(TestInput.playerSource())
    assert(recording.pops == 0 and #recording.sounds == 0, "the set back row does nothing")

    menu.nameField.value = "anonymous"
    menu:updateSelf(0)
    assertEqual(menu.status.shownText, 'Username cannot be "anonymous"', "The card's text for a name the server refuses")

    menu.nameField.value = "tester"
    menu:updateSelf(0)
    assertEqual(menu.status.shownText, loc("menu_name_sub"), "The card's text for a valid name")
    assert(not rowOf(menu, 2).isSetBack, "the set name row can be used again")
  end)
  logger.trace("passed test testARefusedNameShowsWhyAndSetsBackTheSetNameRow")
end

local function testEscapeAndTheBackArrowLeaveWithTheCancelSound()
  withMenu(nil, function(menu, recording)
    menu.nameField:cancel()
    assertEqual(recording.pops, 1, "The times escape left")
    assertEqual(table.concat(recording.sounds, ","), "cancel", "The sounds escape played")
    assert(not menu.nameField.isEditing, "typing stops")
    menu.page.topBar.backButton.onClick()
    assertEqual(recording.pops, 2, "The times the back arrow left")
    assertEqual(table.concat(recording.sounds, ","), "cancel,cancel", "The sounds escape and the back arrow played")
  end)
  logger.trace("passed test testEscapeAndTheBackArrowLeaveWithTheCancelSound")
end

-- Typing takes the keys the menu moves with, x and z among them, so the menu only takes presses while nothing is typed
local function testTheMenuTakesPressesOnlyWhileNothingIsTyped()
  withMenu(nil, function(menu, recording)
    TestInput.dispatchToScene(menu, UIKeyPress.BACK)
    assertEqual(recording.pops, 0, "The times back left while typing")
    menu.nameField:stopEditing()
    TestInput.dispatchToScene(menu, UIKeyPress.BACK)
    assertEqual(recording.pops, 1, "The times back left while not typing")
  end)
  logger.trace("passed test testTheMenuTakesPressesOnlyWhileNothingIsTyped")
end

logger.info("running SetNameMenuTests")
testConfirmWithoutCallbackReturnsToPreviousScene()
testConfirmWithCallbackContinuesInsteadOfReturning()
testBlankNameDoesNotContinue()
testNameTheServerRefusesIsNotSaved()
testTheFieldIsTheFirstRowWithItsLengthAndIsTypedIntoAtOnce()
testTheTopBarNamesTheMenuWithABackArrow()
testTheSetNameRowSavesTheNameWithTheValidationSound()
testARefusedNameShowsWhyAndSetsBackTheSetNameRow()
testEscapeAndTheBackArrowLeaveWithTheCancelSound()
testTheMenuTakesPressesOnlyWhileNothingIsTyped()
