local DesignHelperScene = require("client.src.scenes.DesignHelperScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local logger = require("common.lib.logger")

local function testBackLeavesTheDesignHelper()
  local scene = DesignHelperScene({})
  local navigationStack = GAME.navigationStack
  local popped = false
  GAME.navigationStack = {pop = function() popped = true end}
  local ok, err = pcall(scene.uiRoot.dispatchPresses, scene.uiRoot, TestInput.sourcePressing(UIKeyPress.BACK), 0)
  GAME.navigationStack = navigationStack
  assert(ok, err)
  assert(popped, "Back leaves the design helper")
  logger.trace("passed test testBackLeavesTheDesignHelper")
end

testBackLeavesTheDesignHelper()
