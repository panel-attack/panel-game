local DebugSettings = require("client.src.debug.DebugSettings")
local prof = require("common.lib.zoneProfiler")
local logger = require("common.lib.logger")

-- Changing a profiler setting, as the debug menu does, reaches the profiler at once rather than on the next start
local function testChangingAProfilerSettingAppliesItAtOnce()
  local wasProfiling, threshold = DebugSettings.getProfileFrameTimes(), DebugSettings.getProfileThreshold()
  local wasJitOn = jit.status()

  DebugSettings.set("profileThreshold", 20)
  DebugSettings.set("profileFrameTimes", true)
  local isEnabledWhenOn, durationWhenOn = prof.enabled, prof.minimumDuration
  DebugSettings.set("profileThreshold", 30)
  local durationAfterChange = prof.minimumDuration
  DebugSettings.set("profileFrameTimes", false)
  local isEnabledWhenOff, isJitOnWhenOff = prof.enabled, jit.status()

  DebugSettings.set("profileThreshold", threshold)
  DebugSettings.set("profileFrameTimes", wasProfiling)

  assert(isEnabledWhenOn, "turning the setting on should start the profiler")
  assert(durationWhenOn == 0.02, "the profiler should discard frames under 20 ms, not " .. durationWhenOn .. " s")
  assert(durationAfterChange == 0.03, "the profiler should discard frames under 30 ms, not " .. durationAfterChange .. " s")
  assert(not isEnabledWhenOff, "turning the setting off should stop the profiler")
  assert(isJitOnWhenOff == wasJitOn, "stopping the profiler should put the JIT back as it was")
  logger.trace("passed test testChangingAProfilerSettingAppliesItAtOnce")
end

testChangingAProfilerSettingAppliesItAtOnce()
