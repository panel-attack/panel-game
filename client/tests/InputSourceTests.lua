local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local Player = require("client.src.Player")
local Scene = require("client.src.scenes.Scene")
local UIElement = require("client.src.ui.UIElement")
local inputManager = require("client.src.inputManager")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")
local TestInput = require("client.tests.TestInput")

-- Runs test with only the given keys bound and in the given state, putting the real bindings and keys back afterwards
---@param bindings table<string, string>[] per input configuration, the key each key name is bound to
---@param keys {down: string[]?, held: table<string, number>?} keys that went down this frame and seconds held for held keys
---@param test fun()
local function withKeys(bindings, keys, test)
  local originalKeys = inputManager.mappedKeys
  local originalBindings = {}
  for i, configuration in ipairs(inputManager.inputConfigurations) do
    originalBindings[i] = {}
    for _, keyName in ipairs(consts.KEY_NAMES) do
      originalBindings[i][keyName] = configuration[keyName]
      configuration[keyName] = bindings[i] and bindings[i][keyName]
    end
  end
  inputManager.mappedKeys = {isDown = {}, isPressed = keys.held or {}, isUp = {}}
  for _, key in ipairs(keys.down or {}) do
    inputManager.mappedKeys.isDown[key] = 1
  end
  inputManager:updateKeyMaps()

  local ok, err = pcall(test)

  for i, configuration in ipairs(inputManager.inputConfigurations) do
    for _, keyName in ipairs(consts.KEY_NAMES) do
      configuration[keyName] = originalBindings[i][keyName]
    end
  end
  inputManager.mappedKeys = originalKeys
  inputManager:updateKeyMaps()
  assert(ok, err)
end

local function testPlayerSourceReadsClaimedDevice()
  local player = TestInput.playerWithDevice()

  assert(player.inputSource:getDevice() == player.inputConfiguration, "a player's source should read the player's claimed device")
  logger.trace("passed test testPlayerSourceReadsClaimedDevice")
end

local function testPlayerSourceKeepsIdentityAcrossDeviceSwap()
  local player = TestInput.playerWithDevice()
  local source = player.inputSource
  local secondDevice = TestInput.device()
  player.inputConfiguration = secondDevice

  assert(player.inputSource == source, "swapping devices should not replace the player's source")
  assert(source:getDevice() == secondDevice, "the source should read the newly claimed device")
  logger.trace("passed test testPlayerSourceKeepsIdentityAcrossDeviceSwap")
end

local function testPlayerSourceWithoutDeviceAsserts()
  local player = Player("p1", -1, true)

  assert(not pcall(player.inputSource.isPressed, player.inputSource, UIKeyPress.SELECT), "a player's source without a claimed device should assert")
  logger.trace("passed test testPlayerSourceWithoutDeviceAsserts")
end

local function testEachPressReadsItsKeyOfThePlayersDevice()
  local keyNames = {
    SELECT = "Swap1", BACK = "Swap2", UP = "Up", DOWN = "Down", LEFT = "Left", RIGHT = "Right",
    PREVIOUS_PAGE = "Raise1", NEXT_PAGE = "Raise2", SCROLL_PAGE_UP = "Left", SCROLL_PAGE_DOWN = "Right",
    PAUSE = "Start", RESET_PUZZLE = "TauntUp", SHOW_PUZZLE_HELP = "TauntDown",
    REPLAY_ADVANCE_FRAME = "Swap1", REPLAY_FASTER = "Right", REPLAY_SLOWER = "Left",
  }
  for name, keyName in pairs(keyNames) do
    local press = UIKeyPress[name]
    local player = TestInput.playerWithDevice()
    assert(not player.inputSource:isPressed(press), name .. " should not be pressed while no key is down")
    assert(player.inputConfiguration).isDown[keyName] = true
    assert(player.inputSource:isPressed(press), name .. " should be pressed on the frame " .. keyName .. " goes down")
  end
  logger.trace("passed test testEachPressReadsItsKeyOfThePlayersDevice")
end

local function testReadingSomethingThatIsNoPressAsserts()
  local player = TestInput.playerWithDevice()

  assert(not pcall(player.inputSource.isPressed, player.inputSource, "select"), "a press name is no press")
  assert(not pcall(player.inputSource.isPressed, player.inputSource, nil), "a misspelled press should assert")
  logger.trace("passed test testReadingSomethingThatIsNoPressAsserts")
end

local function testStartDoesNotSelect()
  local player = TestInput.playerWithDevice()
  assert(player.inputConfiguration).isDown.Start = true

  assert(not player.inputSource:isPressed(UIKeyPress.SELECT), "start should not select")
  withKeys({{Start = "return"}}, {down = {"return"}}, function()
    assert(not InputSource.anyPlayer:isPressed(UIKeyPress.SELECT), "a key bound to start should not select for the any-player source")
    assert(InputSource.anyPlayer:isPressed(UIKeyPress.PAUSE), "a key bound to start should pause")
  end)
  logger.trace("passed test testStartDoesNotSelect")
end

local function testPlayerSourceDoesNotReadOtherDevicesOrFallbackKeys()
  local player = TestInput.playerWithDevice()

  withKeys({{Swap1 = "j"}}, {down = {"j", "return"}}, function()
    assert(not player.inputSource:isPressed(UIKeyPress.SELECT), "a player's source should read only the player's device")
  end)
  logger.trace("passed test testPlayerSourceDoesNotReadOtherDevicesOrFallbackKeys")
end

local function testAnyPlayerReadsEveryDeviceClaimedOrNot()
  assert(InputSource.anyPlayer.player == nil, "the any-player source belongs to no player")
  withKeys({{Swap1 = "j"}, {Swap2 = "k"}}, {down = {"j", "k"}}, function()
    inputManager.inputConfigurations[1].claimed = true
    inputManager:updateKeyMaps()
    local selects, backs = InputSource.anyPlayer:isPressed(UIKeyPress.SELECT), InputSource.anyPlayer:isPressed(UIKeyPress.BACK)
    inputManager.inputConfigurations[1].claimed = false
    assert(selects, "the any-player source should read a device a player has claimed")
    assert(backs, "the any-player source should read a device no player has claimed")
  end)
  logger.trace("passed test testAnyPlayerReadsEveryDeviceClaimedOrNot")
end

local function testFallbackKeyPressesOnlyWhileNoConfigurationBindsIt()
  withKeys({}, {down = {"escape"}}, function()
    assert(InputSource.anyPlayer:isPressed(UIKeyPress.BACK), "escape should go back while no configuration binds it")
  end)
  withKeys({{}, {Raise1 = "escape"}}, {down = {"escape"}}, function()
    assert(not InputSource.anyPlayer:isPressed(UIKeyPress.BACK), "escape should not go back once any configuration binds it")
    assert(InputSource.anyPlayer:isPressed(UIKeyPress.PREVIOUS_PAGE), "escape should press what it is bound to")
  end)
  local fallbackKeys = {
    SELECT = {"return", "kpenter", "z"}, BACK = {"escape", "x", "backspace"},
    UP = {"up"}, DOWN = {"down"}, LEFT = {"left"}, RIGHT = {"right"},
  }
  for name, keys in pairs(fallbackKeys) do
    for _, key in ipairs(keys) do
      withKeys({}, {down = {key}}, function()
        assert(InputSource.anyPlayer:isPressed(UIKeyPress[name]), key .. " should press " .. name .. " while unbound")
      end)
    end
  end
  logger.trace("passed test testFallbackKeyPressesOnlyWhileNoConfigurationBindsIt")
end

local function testOnlyPressedOrRepeatingRepeatsWhileHeld()
  -- held past the key delay, on a frame a repeat falls on whatever the frame time is
  local held = {j = 100, w = 100}
  withKeys({{Swap1 = "j", Up = "w"}}, {held = held}, function()
    local upRepeats, selectRepeats = false, false
    for _ = 1, 20 do
      held.j, held.w = held.j + 0.01, held.w + 0.01
      inputManager:updateKeyMaps()
      upRepeats = upRepeats or InputSource.anyPlayer:isPressedOrRepeating(UIKeyPress.UP)
      selectRepeats = selectRepeats or InputSource.anyPlayer:isPressedOrRepeating(UIKeyPress.SELECT)
      assert(not InputSource.anyPlayer:isPressed(UIKeyPress.UP), "a held direction should not press again")
      assert(not InputSource.anyPlayer:isPressed(UIKeyPress.SELECT), "a held select should not press again")
    end
    assert(InputSource.anyPlayer:isHeld(UIKeyPress.SELECT) and InputSource.anyPlayer:isHeld(UIKeyPress.UP),
      "both presses should read as held")
    assert(upRepeats == selectRepeats, "isPressedOrRepeating should repeat every press the same way")
  end)
  logger.trace("passed test testOnlyPressedOrRepeatingRepeatsWhileHeld")
end

local function testIsAnyPressedLeavesOutModifierKeys()
  withKeys({}, {}, function()
    assert(not InputSource.anyPlayer:isAnyPressed(), "no key down should be no press")
  end)
  withKeys({}, {down = {"lctrl", "rshift", "lgui", "ralt"}}, function()
    assert(not InputSource.anyPlayer:isAnyPressed(), "modifier keys should not count as any key")
  end)
  withKeys({}, {down = {"q"}}, function()
    assert(InputSource.anyPlayer:isAnyPressed(), "a key no configuration binds should count as any key")
  end)
  logger.trace("passed test testIsAnyPressedLeavesOutModifierKeys")
end

local function testLongestHeldKeysSecondsCountsHoldsStartedWithinTheSeconds()
  withKeys({}, {held = {q = 0.5, w = 0.8, e = 3, lctrl = 0.9}}, function()
    assert(InputSource.anyPlayer:longestHeldKeysSeconds(1) == 0.8, "the longest hold that started within the second should be returned")
    assert(InputSource.anyPlayer:longestHeldKeysSeconds(0.1) == 0, "holds started earlier than the seconds should not count")
  end)
  logger.trace("passed test testLongestHeldKeysSecondsCountsHoldsStartedWithinTheSeconds")
end

-- changing the input device in character select releases every player's device from one player's press
local function testASceneSkipsASourceWhoseDeviceAnEarlierPressReleased()
  local first, second = TestInput.playerWithDevice(), TestInput.playerWithDevice()
  local scene = Scene({})
  scene.getInputSources = function()
    return {first.inputSource, second.inputSource}
  end
  local element = UIElement({})
  element.handlePress = function()
    second.inputConfiguration = nil
    return true
  end
  scene.uiRoot:focusChild(element, first.inputSource)
  assert(second.inputSource:shouldDispatchInputs(), "a player with a claimed device should have one to read")

  scene:dispatchPresses(1 / 60)

  assert(not second.inputSource:shouldDispatchInputs(), "a player without a claimed device should have none to read")
  assert(InputSource.anyPlayer:shouldDispatchInputs(), "the any-player source always has devices to read")
end

-- Holding Up and Start opens a bug report, which would move the menu's selection along
local function testUpDoesNothingWhileStartIsHeldUntilLetGo()
  local up = UIKeyPress.UP
  withKeys({{Up = "i", Start = "p"}}, {}, function()
    inputManager:keyPressed("i")
    inputManager:update(1 / 60)
    assert(InputSource.anyPlayer:isPressed(up), "Up alone should press")

    inputManager:keyPressed("p")
    inputManager:update(1 / 60)
    assert(InputSource.anyPlayer:isPressed(UIKeyPress.PAUSE), "Start should still press")
    assert(not InputSource.anyPlayer:isHeld(up), "Up should not be held while Start is")

    inputManager:keyReleased("p")
    inputManager:update(1 / 60)
    assert(not InputSource.anyPlayer:isHeld(up), "Up should stay ignored after Start is let go")

    inputManager:keyReleased("i")
    inputManager:update(1 / 60)
    inputManager:update(1 / 60)
    inputManager:keyPressed("i")
    inputManager:update(1 / 60)
    assert(InputSource.anyPlayer:isPressed(up), "Up should press again once it was let go")
    inputManager:keyReleased("i")
    inputManager:update(1 / 60)
    inputManager:update(1 / 60)

    inputManager:keyPressed("p")
    inputManager:update(1 / 60)
    inputManager:update(1 / 60)
    inputManager:keyPressed("i")
    inputManager:update(1 / 60)
    assert(not InputSource.anyPlayer:isPressed(up), "Up pressed after Start should not press")
    inputManager:keyReleased("i")
    inputManager:keyReleased("p")
    inputManager:update(1 / 60)
    inputManager:update(1 / 60)
  end)
end

testUpDoesNothingWhileStartIsHeldUntilLetGo()
testASceneSkipsASourceWhoseDeviceAnEarlierPressReleased()
testPlayerSourceReadsClaimedDevice()
testPlayerSourceKeepsIdentityAcrossDeviceSwap()
testPlayerSourceWithoutDeviceAsserts()
testEachPressReadsItsKeyOfThePlayersDevice()
testReadingSomethingThatIsNoPressAsserts()
testStartDoesNotSelect()
testPlayerSourceDoesNotReadOtherDevicesOrFallbackKeys()
testAnyPlayerReadsEveryDeviceClaimedOrNot()
testFallbackKeyPressesOnlyWhileNoConfigurationBindsIt()
testOnlyPressedOrRepeatingRepeatsWhileHeld()
testIsAnyPressedLeavesOutModifierKeys()
testLongestHeldKeysSecondsCountsHoldsStartedWithinTheSeconds()
