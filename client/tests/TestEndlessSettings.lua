-- The Endless settings a test starts the local player with, and the check that they are still the ones saved
local TestEndlessSettings = {}

-- Runs the test for a local player made from a config with these Endless settings, and puts the player and config back
---@param endlessLevel integer? nil for Classic
---@param test fun()
function TestEndlessSettings.with(endlessLevel, test)
  local localPlayer = GAME.localPlayer
  local level, savedEndlessLevel, difficulty = config.level, config.endless_level, config.endless_difficulty
  config.level, config.endless_level, config.endless_difficulty = 5, endlessLevel, 2
  GAME:initializeLocalPlayer()
  test()
  GAME.localPlayer = localPlayer
  config.level, config.endless_level, config.endless_difficulty = level, savedEndlessLevel, difficulty
end

---@param endlessLevel integer?
---@param when string
function TestEndlessSettings.assertSaved(endlessLevel, when)
  assert(config.level == 5, "the saved level is 5 " .. when .. ", not " .. tostring(config.level))
  assert(config.endless_level == endlessLevel, "the saved Endless level is " .. tostring(endlessLevel) .. " " .. when
         .. ", not " .. tostring(config.endless_level))
  assert(config.endless_difficulty == 2, "the saved Endless difficulty is 2 " .. when .. ", not "
         .. tostring(config.endless_difficulty))
end

return TestEndlessSettings
