local JitSetup = require("common.lib.JitSetup")

-- LÖVE 12's own settings, which JitSetup raises
local LOVE_MAX_TRACES = 2000
local LOVE_MAX_MACHINE_CODE_KB = 16384
local LOVE_AREA_KB = 128
-- LuaJIT clamps an area to the branch range of the target, which is +-128MB on arm64
local ARM64_MAX_AREA_KB = 2 ^ (27 - 10) - 64

---A stand-in for the jit module that records what was asked of it.
---@param isOn boolean what status() reports
---@param arch string what jit.arch says
---@param os string what jit.os says
---@return table jit
---@return table<string, integer> options the options handed to opt.start, by name
local function fakeJit(isOn, arch, os)
  local options = {}
  local jit = {arch = arch, os = os, flushes = 0}
  jit.status = function()
    return isOn
  end
  jit.flush = function()
    jit.flushes = jit.flushes + 1
  end
  jit.opt = {
    start = function(...)
      for _, option in ipairs({...}) do
        local name, value = string.match(option, "^(%w+)=(%d+)$")
        assert(name, "an option is name=number: " .. option)
        options[name] = tonumber(value)
      end
    end,
  }

  return jit, options
end

---Checks the limits every platform gets, whatever its areas.
---@param options table<string, integer> the options JitSetup set, by name
local function assertSharedLimits(options)
  assert(options.maxtrace > LOVE_MAX_TRACES, "the 10 minute replay fills LÖVE's trace slots")
  assert(options.maxmcode > LOVE_MAX_MACHINE_CODE_KB, "machine code has more room than LÖVE gives it")
  assert(options.hotexit >= 100, "a side path is compiled once it is common, not the tenth time it is taken")
  assert(options.hotloop >= 200, "and a loop once it is hot, not warm")
  assert(options.maxside <= 50, "a root trace's rare branches stay in the interpreter")
end

local function testMacArm64MachineCodeGoesInOneArea()
  local jit, options = fakeJit(true, "arm64", "OSX")

  JitSetup.apply(jit)

  assertSharedLimits(options)
  assert(options.sizemcode == options.maxmcode, "all the machine code lives in one area")
  assert(options.sizemcode <= ARM64_MAX_AREA_KB, "and LuaJIT would not cut the area down")
  assert(jit.flushes == 1, "the areas LÖVE's boot compiled into are dropped so the next one is the large one")
end

local function testOtherArm64MachineCodeGoesInAFewLargerAreas()
  local jit, options = fakeJit(true, "arm64", "Linux")

  JitSetup.apply(jit)

  assertSharedLimits(options)
  assert(options.sizemcode > LOVE_AREA_KB, "fewer areas to place than LÖVE's")
  assert(options.sizemcode < options.maxmcode, "less code made executable again after each trace than in one area")
  assert(jit.flushes == 1, "the areas LÖVE's boot compiled into are dropped so the next one is the larger size")
end

local function testX64KeepsLoveMachineCodeAreas()
  local jit, options = fakeJit(true, "x64", "Windows")

  JitSetup.apply(jit)

  assertSharedLimits(options)
  assert(options.sizemcode == nil, "x64 reaches any area, so LÖVE's small ones stay")
  assert(jit.flushes == 0, "nothing compiled so far needs a new area")
end

local function testNothingChangesWithTheJitOff()
  local jit, options = fakeJit(false, "arm64", "OSX")

  JitSetup.apply(jit)

  assert(next(options) == nil)
  assert(jit.flushes == 0)
end

testMacArm64MachineCodeGoesInOneArea()
testOtherArm64MachineCodeGoesInAFewLargerAreas()
testX64KeepsLoveMachineCodeAreas()
testNothingChangesWithTheJitOff()
