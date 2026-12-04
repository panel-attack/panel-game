local ChallengeModeRecapScene = require("client.src.scenes.ChallengeModeRecapScene")
local InputSource = require("client.src.input.InputSource")
local inputManager = require("client.src.inputManager")
local logger = require("common.lib.logger")

-- Returns a recap shown for the seconds, of a challenge with nothing a press reads
---@param seconds number
---@return ChallengeModeRecapScene
local function recapShownFor(seconds)
  local recap = ChallengeModeRecapScene({challengeMode = {}})
  recap.recapStartTime = love.timer.getTime() - seconds
  return recap
end

-- Returns whether the recap left for the main menu while the action ran
---@param action function
---@return boolean
local function leftWhile(action)
  local navigationStack = GAME.navigationStack
  local left = false
  GAME.navigationStack = {popToTop = function(_, _transition, _callback) left = true end}
  local ok, err = pcall(action)
  GAME.navigationStack = navigationStack
  assert(ok, err)
  return left
end

-- Returns whether the recap, shown for the seconds, left for the main menu on a key no action uses
---@param seconds number
---@return boolean
local function leavesOnAnyKeyAfter(seconds)
  local recap = recapShownFor(seconds)
  return leftWhile(function()
    inputManager.mappedKeys.isDown.q = 1
    local ok, err = pcall(recap.uiRoot.dispatchPresses, recap.uiRoot, InputSource.anyPlayer, 0)
    inputManager.mappedKeys.isDown.q = nil
    inputManager.ignoredKeys.q = nil
    assert(ok, err)
  end)
end

local function testAnyKeyLeavesOnceShownForTwoSeconds()
  assert(leavesOnAnyKeyAfter(2.1), "any key leaves after two seconds")
  logger.trace("passed test testAnyKeyLeavesOnceShownForTwoSeconds")
end

local function testAnyKeyStaysInTheFirstTwoSeconds()
  assert(not leavesOnAnyKeyAfter(1), "the recap stays for two seconds")
  logger.trace("passed test testAnyKeyStaysInTheFirstTwoSeconds")
end

local function testAClickLeavesOnceShownForTwoSeconds()
  local recap = recapShownFor(2.1)
  assert(leftWhile(function()
    inputManager.mouse.isDown[1] = 1
    local ok, err = pcall(recap.updateSelf, recap, 0)
    inputManager.mouse.isDown[1] = nil
    assert(ok, err)
  end), "a click leaves after two seconds")
  logger.trace("passed test testAClickLeavesOnceShownForTwoSeconds")
end

testAnyKeyLeavesOnceShownForTwoSeconds()
testAnyKeyStaysInTheFirstTwoSeconds()
testAClickLeavesOnceShownForTwoSeconds()
