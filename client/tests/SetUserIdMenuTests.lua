local SetUserIdMenu = require("client.src.scenes.SetUserIdMenu")
local OptionsMenu = require("client.src.scenes.OptionsMenu")
local NavigationStack = require("client.src.NavigationStack")
local inputFieldManager = require("client.src.ui.inputFieldManager")
local save = require("client.src.save")
local logger = require("common.lib.logger")

local serverIp = "setUserIdMenuTests"

-- Runs the test with the user id menu opened from the options menu's user id screen, on a navigation stack of its own
---@param test fun(menu: SetUserIdMenu, options: OptionsMenu)
local function withUserIdMenu(test)
  local navigationStack = GAME.navigationStack
  local selectedInputField = inputFieldManager.selectedInputField
  GAME.navigationStack = NavigationStack({})
  local ok, err = pcall(function()
    local options = OptionsMenu({})
    GAME.navigationStack:push(options)
    GAME.navigationStack:updateSelf(1 / 60)
    options:switchToScreen("modifyUserIdMenu")
    local menu = SetUserIdMenu({serverIp = serverIp})
    GAME.navigationStack:push(menu)
    GAME.navigationStack:updateSelf(1 / 60)
    test(menu, options)
  end)
  GAME.navigationStack = navigationStack
  inputFieldManager.selectedInputField = selectedInputField
  love.keyboard.setTextInput(false)
  love.filesystem.remove("servers/" .. serverIp .. "/user_id.txt")
  love.filesystem.remove("servers/" .. serverIp)
  assert(ok, err)
end

local function testConfirmingAnIdReturnsToTheUserIdScreen()
  withUserIdMenu(function(menu, options)
    menu.idInputField.value = "12345"

    menu:confirmId()
    GAME.navigationStack:updateSelf(1 / 60)

    assert(save.read_user_id_file(serverIp) == "12345", "the id is saved")
    assert(GAME.navigationStack:getActiveScene() == options, "the options menu is shown again")
    assert(options.activeMenuName == "modifyUserIdMenu", "the options menu shows its user id screen, not " .. options.activeMenuName)
    assert(inputFieldManager.selectedInputField == nil, "the id field no longer takes typed text")
  end)
  logger.trace("passed test testConfirmingAnIdReturnsToTheUserIdScreen")
end

local function testConfirmingNoIdLeavesWithoutTakingTypedText()
  withUserIdMenu(function(menu, options)
    menu.idInputField.value = ""

    menu:confirmId()
    GAME.navigationStack:updateSelf(1 / 60)

    assert(save.read_user_id_file(serverIp) == nil, "no id is saved")
    assert(GAME.navigationStack:getActiveScene() == options, "the options menu is shown again")
    assert(inputFieldManager.selectedInputField == nil, "the id field no longer takes typed text")
  end)
  logger.trace("passed test testConfirmingNoIdLeavesWithoutTakingTypedText")
end

logger.info("running SetUserIdMenuTests")
testConfirmingAnIdReturnsToTheUserIdScreen()
testConfirmingNoIdLeavesWithoutTakingTypedText()
