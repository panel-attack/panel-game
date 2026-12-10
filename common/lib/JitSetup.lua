---LuaJIT's compiler limits for Panel Attack, applied at startup on top of LÖVE's.
---@class JitSetup
local JitSetup = {}

-- When the trace slots or the machine code fill, LuaJIT throws every trace away and compiles them again, so both get
-- far more room than LÖVE's 2000 slots and 16MB. Only paths that stay hot are compiled: compiling every path taken a
-- few times cost the computer players more than interpreting the rare ones.
JitSetup.OPTIONS = {"maxtrace=50000", "maxmcode=65536", "hotexit=200", "hotloop=500", "maxside=20"}
-- LÖVE places machine code in 128KB areas. On arm64 each area has to land within branch range of the others; when the
-- system maps one elsewhere, LuaJIT throws every trace away and compiles them again, over and over.
-- macOS rarely places a second area in range, so there one area holds all of it.
JitSetup.MAC_ARM64_OPTIONS = {"sizemcode=65536"}
-- Android places them, but makes every page of the current area executable again after each trace, at a cost that
-- grows with the area, so there the areas are only large enough that few have to be placed.
JitSetup.ARM64_OPTIONS = {"sizemcode=2048"}
-- x64 reaches any area, so LÖVE's small ones stay.

---Applies the limits to a JIT that is on, and leaves one that is off alone, as LÖVE 11 leaves it on arm.
---@param jitModule table LuaJIT's jit module
function JitSetup.apply(jitModule)
  if not jitModule.status() then
    return
  end

  jitModule.opt.start(unpack(JitSetup.OPTIONS))
  if jitModule.arch == "arm64" then
    jitModule.opt.start(unpack(jitModule.os == "OSX" and JitSetup.MAC_ARM64_OPTIONS or JitSetup.ARM64_OPTIONS))
    -- an area only takes the new size when it is made, so the small ones LÖVE's boot compiled into are dropped
    jitModule.flush()
  end
end

return JitSetup
