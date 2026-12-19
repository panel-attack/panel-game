local GameBaseScene = require("client.src.scenes.GameBaseScene")
local inputManager = require("client.src.inputManager")
local logger = require("common.lib.logger")

-- Returns a game scene whose match ended the seconds ago, ready to be continued from, and a function that tells whether
-- it went on to its next scene
---@param shownFor number seconds since the game over screen appeared
---@param holdToContinue boolean? true when two local players have to hold instead of press
---@return GameBaseScene
---@return fun(): boolean continued
local function gameOverShownFor(shownFor, holdToContinue)
  local continued = false
  local game = GameBaseScene({match = {ended = true, run = function() end}})
  game.minDisplayTime = 1
  game.maxDisplayTime = -1
  game.holdToContinue = holdToContinue or false
  game.gameOverStartTime = love.timer.getTime() - shownFor
  game.startNextScene = function() continued = true end
  return game, function() return continued end
end

-- Runs a frame of the game over screen while the key of the key table is pressed, or held for the seconds
---@param game GameBaseScene
---@param keys {isDown: table, isPressed: table} the keyboard's keys or the mouse's buttons
---@param key string|integer
---@param heldFor number? seconds the key has been held, nil when it only started this frame
local function pressFor(game, keys, key, heldFor)
  if heldFor then
    keys.isPressed[key] = heldFor
  else
    keys.isDown[key] = 1
  end
  local ok, err = pcall(game.runGameOver, game)
  keys.isDown[key] = nil
  keys.isPressed[key] = nil
  inputManager.ignoredKeys[key] = nil
  assert(ok, err)
end

local function testAnyKeyContinuesOnceShownForASecond()
  local game, continued = gameOverShownFor(1.1)
  pressFor(game, inputManager.mappedKeys, "q")
  assert(continued(), "any key goes on after a second")
  logger.trace("passed test testAnyKeyContinuesOnceShownForASecond")
end

local function testAnyKeyStaysInTheFirstSecond()
  local game, continued = gameOverShownFor(0.5)
  pressFor(game, inputManager.mappedKeys, "q")
  assert(not continued(), "the game over screen stays for a second")
  logger.trace("passed test testAnyKeyStaysInTheFirstSecond")
end

local function testAClickContinuesOnceShownForASecond()
  local game, continued = gameOverShownFor(1.1)
  pressFor(game, inputManager.mouse, 1)
  assert(continued(), "a click goes on after a second")
  logger.trace("passed test testAClickContinuesOnceShownForASecond")
end

local function testAPressDoesNotContinueWhenHoldingIsNeeded()
  local game, continued = gameOverShownFor(1.1, true)
  pressFor(game, inputManager.mappedKeys, "q")
  pressFor(game, inputManager.mouse, 1)
  assert(not continued(), "with two local players a press or a click does not go on")
  logger.trace("passed test testAPressDoesNotContinueWhenHoldingIsNeeded")
end

local function testHoldingAKeyHalfASecondContinues()
  local game, continued = gameOverShownFor(1.1, true)
  pressFor(game, inputManager.mappedKeys, "q", 0.3)
  assert(not continued(), "a key held for 0.3 seconds is not enough")
  pressFor(game, inputManager.mappedKeys, "q", 0.6)
  assert(continued(), "a key held for half a second goes on")
  logger.trace("passed test testHoldingAKeyHalfASecondContinues")
end

local function testAKeyHeldFromBeforeTheGameOverDoesNotCount()
  local game, continued = gameOverShownFor(1.1, true)
  pressFor(game, inputManager.mappedKeys, "q", 1.2)
  assert(not continued(), "a key held since before the game over does not count")
  logger.trace("passed test testAKeyHeldFromBeforeTheGameOverDoesNotCount")
end

local function testHoldingTheMouseHalfASecondContinues()
  local game, continued = gameOverShownFor(1.1, true)
  pressFor(game, inputManager.mouse, 1, 0.25)
  assert(not continued(), "a mouse button held 0.25 seconds is not enough")
  pressFor(game, inputManager.mouse, 1, 0.5)
  assert(continued(), "a mouse button held for half a second goes on")
  logger.trace("passed test testHoldingTheMouseHalfASecondContinues")
end

testAnyKeyContinuesOnceShownForASecond()
testAnyKeyStaysInTheFirstSecond()
testAClickContinuesOnceShownForASecond()
testAPressDoesNotContinueWhenHoldingIsNeeded()
testHoldingAKeyHalfASecondContinues()
testAKeyHeldFromBeforeTheGameOverDoesNotCount()
testHoldingTheMouseHalfASecondContinues()
