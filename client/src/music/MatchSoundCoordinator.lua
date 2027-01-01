local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local consts = require("common.engine.consts")
local SoundController = require("client.src.music.SoundController")
local StackSoundRecorder = require("client.src.music.StackSoundRecorder")

local COUNTDOWN_END = consts.COUNTDOWN_START + consts.COUNTDOWN_LENGTH
local LAST_SECONDS = 15
local MUSIC_FADE_SECONDS = 3

-- Decides everything that is heard of a match, sounds and music, and plays it on the SoundController. The stacks only report
-- what happened on them.
---@class MatchSoundCoordinator
---@field match ClientMatch
---@field recorders StackSoundRecorder[]
---@field stackFrames StackSoundFrame[] what happened on the stacks since the last update, in order
---@field lastPopSoundByStack table<ClientStack, love.Source> the one the next pop or attack of the stack cuts off
---@field isOutByStack table<ClientStack, boolean> which stacks were out at the last update
---@field lastSecondsStart integer? the clock from which a match with a time limit counts down its last seconds
---@field stageTrack StageTrack? the music of the match, nil for none
---@field fadesMusicAtEnd boolean
---@field hasStartedMusic boolean
---@overload fun(match: ClientMatch): MatchSoundCoordinator
local MatchSoundCoordinator = class(
---@param self MatchSoundCoordinator
---@param match ClientMatch whose engine has started
function(self, match)
  self.match = match
  self.recorders = {}
  self.stackFrames = {}
  self.lastPopSoundByStack = {}
  self.isOutByStack = {}
  self.fadesMusicAtEnd = true
  self.hasStartedMusic = false

  for i, stack in ipairs(match.stacks) do
    self.recorders[i] = StackSoundRecorder(stack, self.stackFrames)
    stack:connectSignal("taunted", self, self.playTaunt)
  end

  local engine = match.engine
  if engine.timeLimit then
    self.lastSecondsStart = engine.timeLimit - LAST_SECONDS * 60
    if engine.doCountdown then
      self.lastSecondsStart = self.lastSecondsStart + COUNTDOWN_END
    end
  end

  match:connectSignal("pauseChanged", self, self.onPauseChanged)
  match:connectSignal("matchEnded", self, self.onMatchEnded)
end)

-- Sets the music of the match, which starts as the countdown ends
---@param stageTrack StageTrack? nil for none
---@param fadesAtEnd boolean if it fades out once the match ends, rather than play on
function MatchSoundCoordinator:setMusic(stageTrack, fadesAtEnd)
  self.stageTrack = stageTrack
  self.fadesMusicAtEnd = fadesAtEnd
end

---@return boolean
function MatchSoundCoordinator:isMusicPlaying()
  local stageTrack = self.stageTrack
  return stageTrack ~= nil and stageTrack:isPlaying()
end

-- Plays what is heard of the frames the match has just run
---@param previousClock integer the match's clock before them
function MatchSoundCoordinator:update(previousClock)
  for i, frame in ipairs(self.stackFrames) do
    self:playStackFrame(frame)
    self.stackFrames[i] = nil
  end
  for _ = 1, self:updateStacksOut() do
    SoundController:playSfx(themes[config.theme].sounds.game_over)
  end
  self:playCountdown(previousClock)
  self:playLastSeconds(previousClock)
  self:updateMusic()
end

-- Looks up which stacks are out, which a rollback and a rewind can take back
---@return integer newlyOutCount how many weren't at the last update
function MatchSoundCoordinator:updateStacksOut()
  local newlyOutCount = 0
  for _, stack in ipairs(self.match.stacks) do
    local isOut = stack.engine.game_over_clock > 0
    if isOut and not self.isOutByStack[stack] then
      newlyOutCount = newlyOutCount + 1
    end
    self.isOutByStack[stack] = isOut
  end
  return newlyOutCount
end

---@param frame StackSoundFrame
function MatchSoundCoordinator:playStackFrame(frame)
  local sounds = themes[config.theme].sounds
  if frame.hasSwapped then
    SoundController:playSfx(sounds.swap)
  end
  if frame.hasMovedCursor and not sounds.swap:isPlaying() then
    SoundController:playSfx(sounds.cur_move)
  end
  if frame.hasPanelLanded then
    SoundController:playSfx(sounds.land)
  end
  if frame.attack then
    self:playAttack(frame.stack, frame.attack)
  end
  if frame.hasMatchedGarbage then
    frame.stack.character:playGarbageMatchSfx()
  end
  if frame.endedChainSize then
    self:playFanfare(frame.endedChainSize)
  end
  if frame.garbageThud then
    self:playGarbageThud(frame)
  end
  if frame.popLevel then
    self:stopLastPop(frame.stack)
    local popSound = sounds.pops[frame.popLevel][frame.popIndex]
    SoundController:playSfx(popSound)
    self.lastPopSoundByStack[frame.stack] = popSound
  end
end

---@param stack ClientStack
function MatchSoundCoordinator:stopLastPop(stack)
  local popSound = self.lastPopSoundByStack[stack]
  if popSound then
    SoundController:stopSfx(popSound)
  end
end

-- Plays the character's sound of an attack, in place of the landing and popping sounds of its panels, which an attack engine has none of
---@param attacker ClientStack
---@param attack AttackSound
function MatchSoundCoordinator:playAttack(attacker, attack)
  if attacker.engine.TYPE == "Stack" then
    SoundController:stopSfx(themes[config.theme].sounds.land)
    self:stopLastPop(attacker)
  end
  attacker.character:playAttackSfx(attack)
end

---@param chainSize integer
function MatchSoundCoordinator:playFanfare(chainSize)
  local sounds = themes[config.theme].sounds
  if chainSize >= 6 then
    SoundController:playSfx(sounds.fanfare3)
  elseif chainSize >= 5 then
    SoundController:playSfx(sounds.fanfare2)
  elseif chainSize >= 4 then
    SoundController:playSfx(sounds.fanfare1)
  end
end

-- Plays the thud of landed garbage. One that shakes the stack more cuts off the thud before it, whose larger sound then goes on.
---@param frame StackSoundFrame
function MatchSoundCoordinator:playGarbageThud(frame)
  local thuds = themes[config.theme].sounds.garbage_thud
  local cutOffThud
  if frame.isShakeGrowing then
    for size, thud in ipairs(thuds) do
      if thud:isPlaying() then
        SoundController:stopSfx(thud)
        cutOffThud = size
      end
    end
  end
  SoundController:playSfx(thuds[math.max(frame.garbageThud, cutOffThud or 0)])
  if not cutOffThud then
    frame.stack.character:playGarbageLandSfx()
  end
end

---@param stack ClientStack
---@param direction string names up or down
---@param index integer
function MatchSoundCoordinator:playTaunt(stack, direction, index)
  stack.character:playTaunt(direction, index)
end

-- Returns if the match has just run past the frame
---@param previousClock integer
---@param frame integer
---@return boolean
function MatchSoundCoordinator:hasJustReached(previousClock, frame)
  return previousClock < frame and self.match.engine.clock >= frame
end

---@param previousClock integer
function MatchSoundCoordinator:playCountdown(previousClock)
  if self.match.engine.doCountdown then
    local sounds = themes[config.theme].sounds
    for frame = consts.COUNTDOWN_START, COUNTDOWN_END - 60, 60 do
      if self:hasJustReached(previousClock, frame) then
        SoundController:playSfx(sounds.countdown)
      end
    end
    if self:hasJustReached(previousClock, COUNTDOWN_END) then
      SoundController:playSfx(sounds.go)
    end
  end
end

---@param previousClock integer
function MatchSoundCoordinator:playLastSeconds(previousClock)
  local lastSecondsStart = self.lastSecondsStart
  if lastSecondsStart then
    for second = 0, LAST_SECONDS - 1 do
      if self:hasJustReached(previousClock, lastSecondsStart + second * 60 + 1) then
        SoundController:playSfx(themes[config.theme].sounds.countdown)
      end
    end
  end
end

-- Starts the music once the match has begun, and changes it between normal and danger. It waits while the game is silent, as it
-- is while a match catches up with its players.
function MatchSoundCoordinator:updateMusic()
  local match, stageTrack = self.match, self.stageTrack
  if not stageTrack or match.isPaused or GAME.muteSound then
    return
  end
  if not self.hasStartedMusic then
    local start = consts.COUNTDOWN_START
    if match.engine.doCountdown then
      start = COUNTDOWN_END
    end
    if match.engine.clock < start then
      return
    end
    SoundController:playMusic(stageTrack)
    self.hasStartedMusic = true
  end
  local isDangerPlaying = stageTrack.state == "danger"
  local shouldPlayDanger = self:shouldPlayDangerMusic()
  if isDangerPlaying ~= shouldPlayDanger then
    stageTrack:changeMusic(shouldPlayDanger)
  end
end

-- A match with a time limit has danger music in its last seconds only, any other one while a stack is in danger
---@return boolean
function MatchSoundCoordinator:shouldPlayDangerMusic()
  if self.lastSecondsStart then
    return self.match.engine.clock >= self.lastSecondsStart
  end
  return tableUtils.trueForAny(self.match.stacks, "danger_music")
end

---@param match ClientMatch
function MatchSoundCoordinator:onPauseChanged(match)
  if self.hasStartedMusic then
    if match.isPaused then
      SoundController:pauseMusic()
    else
      SoundController:playMusic(self.stageTrack)
    end
  end
end

-- Plays the win sound of a random player of the winning team, if a team won, and fades out the music
---@param match ClientMatch
function MatchSoundCoordinator:onMatchEnded(match)
  local winningTeam = match:getWinningTeam()
  if winningTeam then
    match:getStackOfPlayer(tableUtils.getRandomElement(winningTeam)).character:playWinSfx()
  end
  if self.stageTrack and self.fadesMusicAtEnd then
    SoundController:fadeOutActiveTrack(MUSIC_FADE_SECONDS)
  end
  self.hasStartedMusic = false
end

return MatchSoundCoordinator
