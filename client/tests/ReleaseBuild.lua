-- Runs tests as a player's build, with DEBUG_ENABLED off, in a test run that is a debug build
local ReleaseBuild = {}

-- Runs the test with DEBUG_ENABLED off, putting it back however the test ends
---@param test fun()
function ReleaseBuild.run(test)
  local isDebugEnabled = DEBUG_ENABLED
  DEBUG_ENABLED = false
  local success, err = pcall(test)
  DEBUG_ENABLED = isDebugEnabled
  if not success then
    error(err, 0)
  end
end

return ReleaseBuild
