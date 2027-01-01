local StackSoundRecorder = require("client.src.music.StackSoundRecorder")
local AttackEngine = require("common.engine.AttackEngine")
local GarbageQueue = require("common.engine.GarbageQueue")
local Signal = require("common.lib.signal")
local consts = require("common.engine.consts")

-- Runs attack patterns for frameCount frames and returns the attack sound recorded on each frame, keyed by the frame
---@param attackPatterns table[]
---@param frameCount integer
---@param isQueueLimited boolean? if the patterns queue garbage only up to a limit
---@param lastRollbackFrame integer? the frame the stack had run to before a rollback took it back to the start
---@return table<integer, AttackSound>
local function attackSoundsByFrame(attackPatterns, frameCount, isQueueLimited, lastRollbackFrame)
  local outgoingGarbage = GarbageQueue()
  local attackSettings = {
    countdownAdjusted = true, delayBeforeRepeat = 1000, disableQueueLimit = not isQueueLimited, attackPatterns = attackPatterns
  }
  local engine = {
    TYPE = "SimulatedStack",
    attackEngine = AttackEngine(attackSettings, outgoingGarbage),
    outgoingGarbage = outgoingGarbage,
    clock = 0,
    lastRollbackFrame = lastRollbackFrame or -1,
  }
  Signal.turnIntoEmitter(engine)
  engine:createSignal("finishedRun")
  local frames, attackSounds = {}, {}
  ---@diagnostic disable-next-line: missing-fields
  local recorder = StackSoundRecorder({engine = engine}, frames)

  for frame = 0, frameCount do
    engine.attackEngine:run()
    engine.clock = frame + 1
    engine:emitSignal("finishedRun")
    local recordedFrame = table.remove(frames)
    attackSounds[frame] = recordedFrame and recordedFrame.attack
  end
  assert(not recorder.frame, "a frame that ran is handed over")
  return attackSounds
end

local function combo(width, startTime)
  return {width = width, height = 1, startTime = startTime, chain = false, metal = false}
end

---@param sound {type: integer, size: integer}?
---@param typeName string
---@param size integer
local function assertSound(sound, typeName, size)
  assert(sound, "no attack sound played")
  assert(sound.type == consts.ATTACK_TYPE[typeName] and sound.size == size,
         "expected " .. typeName .. " " .. size .. " but played type " .. sound.type .. " size " .. sound.size)
end

local function aComboPlaysItsComboSound()
  assertSound(attackSoundsByFrame({combo(3, 5)}, 5)[5], "combo", 4)
end

local function aComboOverSevenPlaysItsComboSound()
  assertSound(attackSoundsByFrame({combo(3, 5), combo(4, 5)}, 5)[5], "combo", 8)
end

local function eachChainLinkPlaysItsChainSound()
  local sounds = attackSoundsByFrame({{chain = {5, 10}, chainEndTime = 20}}, 20)
  assertSound(sounds[5], "chain", 2)
  assertSound(sounds[10], "chain", 3)
end

local function aComboOnAChainLinkPlaysTheChainSound()
  assertSound(attackSoundsByFrame({{chain = {5, 10}, chainEndTime = 20}, combo(3, 10)}, 20)[10], "chain", 3)
end

local function aShockPlaysTheShockSoundOverItsCombo()
  local metal = {width = 6, height = 1, startTime = 5, chain = false, metal = true}
  assertSound(attackSoundsByFrame({metal, combo(3, 5)}, 5)[5], "shock", 3)
end

local function aComboUnderAQueueLimitIsSilent()
  assert(not attackSoundsByFrame({combo(3, 5)}, 5, true)[5], "a combo storm would buzz")
end

local function aRollbackDoesNotRepeatASound()
  assert(not attackSoundsByFrame({combo(3, 5)}, 5, false, 10)[5], "the combo was heard before the rollback")
  assertSound(attackSoundsByFrame({combo(3, 5)}, 5, false, 5)[5], "combo", 4)
end

aComboPlaysItsComboSound()
aComboOverSevenPlaysItsComboSound()
eachChainLinkPlaysItsChainSound()
aComboOnAChainLinkPlaysTheChainSound()
aShockPlaysTheShockSoundOverItsCombo()
aComboUnderAQueueLimitIsSilent()
aRollbackDoesNotRepeatASound()
