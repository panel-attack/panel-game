local Theme = require("client.src.mods.Theme")
local SetUserIdMenuScene = require("client.src.scenes.SetUserIdMenuScene")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local NavigationStack = require("client.src.NavigationStack")
local inputFieldManager = require("client.src.ui.inputFieldManager")
local save = require("client.src.save")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local ui = require("client.src.ui")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

local serverIp = "setUserIdMenuTests"

-- Runs the test with the user id menu opened from the main menu's Settings > Profile, on a navigation stack of its own
---@param test fun(menu: SetUserIdMenuScene, mainMenu: MainMenuScene)
local function withUserIdMenu(test)
  local navigationStack = GAME.navigationStack
  local selectedInputField = inputFieldManager.selectedInputField
  GAME.navigationStack = NavigationStack({})
  local ok, err = pcall(function()
    local mainMenu = MainMenuScene()
    GAME.navigationStack:push(mainMenu)
    GAME.navigationStack:updateSelf(1 / 60)
    SceneRecorder.openRowTitled(GAME.navigationStack, "menu_settings")
    SceneRecorder.openRowTitled(GAME.navigationStack, "menu_profile")
    local menu = SetUserIdMenuScene({serverIp = serverIp})
    GAME.navigationStack:push(menu)
    GAME.navigationStack:updateSelf(1 / 60)
    test(menu, mainMenu)
  end)
  GAME.navigationStack = navigationStack
  inputFieldManager.selectedInputField = selectedInputField
  love.keyboard.setTextInput(false)
  love.filesystem.remove("servers/" .. serverIp .. "/user_id.txt")
  love.filesystem.remove("servers/" .. serverIp)
  assert(ok, err)
end

local function testConfirmingAnIdReturnsToProfileListingItsServer()
  withUserIdMenu(function(menu, mainMenu)
    menu.idInputField.value = "12345"

    menu:confirmId()
    GAME.navigationStack:updateSelf(1 / 60)

    assert(save.read_user_id_file(serverIp) == "12345", "the id is saved")
    local profile = GAME.navigationStack:getActiveScene() --[[@as MenuScene]]
    assert(profile:getOwner() == mainMenu and profile.options.title == "menu_profile", "the main menu's Profile is shown again")
    local listsTheServer = false
    for _, item in ipairs(profile.page.menu.menuItems) do
      if item.subtitle ~= nil and item.subtitle.text == serverIp then
        listsTheServer = true
      end
    end
    assert(listsTheServer, "Profile lists the server with an id now")
    assert(inputFieldManager.selectedInputField == nil, "the id field no longer takes typed text")
  end)
  logger.trace("passed test testConfirmingAnIdReturnsToProfileListingItsServer")
end

local function testConfirmingNoIdLeavesWithoutTakingTypedText()
  withUserIdMenu(function(menu, mainMenu)
    menu.idInputField.value = ""

    menu:confirmId()
    GAME.navigationStack:updateSelf(1 / 60)

    assert(save.read_user_id_file(serverIp) == nil, "no id is saved")
    local profile = GAME.navigationStack:getActiveScene() --[[@as MenuScene]]
    assert(profile:getOwner() == mainMenu and profile.options.title == "menu_profile", "the main menu's Profile is shown again")
    assert(inputFieldManager.selectedInputField == nil, "the id field no longer takes typed text")
  end)
  logger.trace("passed test testConfirmingNoIdLeavesWithoutTakingTypedText")
end


-- Runs the test on a new menu with the saving of the ID, the sounds and the navigation stack stubbed
---@param testFunction fun(menu: SetUserIdMenuScene, recording: SceneRecording, written: string[])
local function withMenu(testFunction)
  local writeUserIdFile = save.write_user_id_file
  local written = {}
  save.write_user_id_file = function(userId, serverIpWritten)
    assert(serverIpWritten == serverIp, "the ID is saved for " .. tostring(serverIpWritten))
    written[#written + 1] = userId
  end
  local ok, err = pcall(SceneRecorder.run, function(recording)
    local menu = SceneRecorder.show(SetUserIdMenuScene({serverIp = serverIp}))
    local testOk, testErr = pcall(testFunction, menu, recording, written)
    menu.idInputField:stopEditing()
    assert(testOk, testErr)
  end)
  save.write_user_id_file = writeUserIdFile
  assert(ok, err)
end

-- The first row names the server and holds the field, typed into at once, over Go!
local function testTheFieldIsTheFirstRowAndIsTypedIntoAtOnce()
  withMenu(function(menu)
    local items = menu.page.menu.menuItems
    local fieldRow = items[1] --[[@as FieldMenuItem]]
    assert(fieldRow.TYPE == "FieldMenuItem" and fieldRow.field == menu.idInputField, "the first row holds the field")
    assertEqual(fieldRow.title.text, serverIp, "The field row's title")
    assertEqual(menu.idInputField.filter, ui.InputField.Filter.NUMERIC, "The characters the field takes")
    assertEqual(menu.idInputField.value, save.read_user_id_file(serverIp) or "", "The field's value at first")
    assert(menu.idInputField.isEditing, "the field is typed into straight away")
    assertEqual(items[2].title.text, "go_", "The second row's title")
  end)
  logger.trace("passed test testTheFieldIsTheFirstRowAndIsTypedIntoAtOnce")
end

-- The card over the rows asks for the ID and warns what it is, under a top bar with a back arrow
local function testTheCardAsksForTheIdAndWarns()
  withMenu(function(menu)
    local page = menu.page
    assert(page.card == menu.card, "the page shows the card")
    assertEqual(menu.prompt.text, "online_id_prompt", "The card's heading, translated")
    assertEqual(menu.warning.text, "online_id_warning", "The card's warning, translated")
    local warning = loc("online_id_warning")
    assert(warning:find("Do not share it with anyone.", 1, true), "the card warns about sharing the ID")
    assert(warning:find("\n\n", 1, true), "the warning is in paragraphs")
    assert(warning:find("connect to this server.", 1, true), "the warning is about connecting to the server at all")
    assertEqual(menu.warning.fontName, Theme.FONT_NAMES.STRONG, "The warning's font, the strong one rather than capitals")
    assertEqual(page.topBar.heading.text, loc("menu_edit_online_id"), "The top bar's heading")
    assert(page.topBar.backButton.isVisible, "the top bar has a back arrow")
    assert(menu.showsMenuBackground, "the user id menu shows the menu background")
  end)
  logger.trace("passed test testTheCardAsksForTheIdAndWarns")
end

local function testGoSavesADigitOnlyIdAndLeaves()
  withMenu(function(menu, recording, written)
    menu.idInputField.value = "12345"
    menu.page.menu.menuItems[2]:activate(TestInput.playerSource())
    assertEqual(written[1], "12345", "The ID saved")
    assertEqual(recording.pops, 1, "The times Go left")
    assertEqual(table.concat(recording.sounds, ","), "validation", "The sounds Go played")
    assert(not menu.idInputField.isEditing, "typing stops")
  end)
  logger.trace("passed test testGoSavesADigitOnlyIdAndLeaves")
end

local function testAnIdWithOtherCharactersIsRefused()
  withMenu(function(menu, recording, written)
    menu.idInputField.value = "12a45"
    menu.idInputField:confirm()
    assert(#written == 0 and recording.pops == 0, "the ID is not saved and the menu stays")
    assertEqual(table.concat(recording.sounds, ","), "cancel", "The sounds the refusal played")
  end)
  logger.trace("passed test testAnIdWithOtherCharactersIsRefused")
end

local function testEscapeAndTheBackArrowLeaveWithoutSaving()
  withMenu(function(menu, recording, written)
    menu.idInputField:cancel()
    assert(recording.pops == 1 and #recording.sounds == 0, "escape leaves without a sound")
    assert(not menu.idInputField.isEditing, "typing stops")
    menu.page.topBar.backButton.onClick()
    assert(recording.pops == 2 and #written == 0, "the back arrow leaves without saving")
  end)
  logger.trace("passed test testEscapeAndTheBackArrowLeaveWithoutSaving")
end

-- Typing takes the keys the menu moves with, x and z among them, so the menu only takes presses while nothing is typed
local function testTheMenuTakesPressesOnlyWhileNothingIsTyped()
  withMenu(function(menu, recording)
    TestInput.dispatchToScene(menu, UIKeyPress.BACK)
    assertEqual(recording.pops, 0, "The times back left while typing")
    menu.idInputField:stopEditing()
    TestInput.dispatchToScene(menu, UIKeyPress.BACK)
    assertEqual(recording.pops, 1, "The times back left while not typing")
  end)
  logger.trace("passed test testTheMenuTakesPressesOnlyWhileNothingIsTyped")
end

logger.info("running SetUserIdMenuTests")
testConfirmingAnIdReturnsToProfileListingItsServer()
testConfirmingNoIdLeavesWithoutTakingTypedText()
testTheFieldIsTheFirstRowAndIsTypedIntoAtOnce()
testTheCardAsksForTheIdAndWarns()
testGoSavesADigitOnlyIdAndLeaves()
testAnIdWithOtherCharactersIsRefused()
testEscapeAndTheBackArrowLeaveWithoutSaving()
testTheMenuTakesPressesOnlyWhileNothingIsTyped()
