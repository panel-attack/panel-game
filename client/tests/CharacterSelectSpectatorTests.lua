local CharacterSelectScene = require("client.src.scenes.CharacterSelectScene")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local inputManager = require("client.src.inputManager")
local ui = require("client.src.ui")
local logger = require("common.lib.logger")

-- A character select with only what a spectator's press reads, recording whether it left
local function spectatorScene()
  return setmetatable({
    uiRoot = ui.UiElement({}),
    battleRoom = {spectating = true},
    leave = function(self) self.left = true end,
  }, CharacterSelectScene)
end

local function testBackLeavesForASpectator()
  local scene = spectatorScene()
  inputManager.everyDevice.isDown[UIKeyPress.BACK.keyName] = 1
  local ok, err = pcall(CharacterSelectScene.handlePress, scene, InputSource.anyPlayer, 0)
  inputManager.everyDevice.isDown[UIKeyPress.BACK.keyName] = nil
  assert(ok, err)
  assert(scene.left, "Back leaves the room a spectator watches")
  logger.trace("passed test testBackLeavesForASpectator")
end

testBackLeavesForASpectator()
