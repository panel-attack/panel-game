local GameBaseScene = require("client.src.scenes.GameBaseScene")
local ClientMatch = require("client.src.ClientMatch")
local InputSource = require("client.src.input.InputSource")
local consts = require("common.engine.consts")
local util = require("common.lib.util")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local prof = require("common.lib.zoneProfiler")
local DebugSettings = require("client.src.debug.DebugSettings")
local UIKeyPress = require("client.src.input.UIKeyPress")
local PauseScreen = require("client.src.scenes.components.PauseScreen")

-- Plays a replay back at a chosen speed, forward or backward, and a frame at a time while paused
---@class ReplayGameScene : GameBaseScene
---@field frameAdvance boolean whether the paused replay moves by a frame on the next update
---@field playbackSpeeds number[] the speeds to pick from, in frames per update; negative ones rewind
---@field playbackSpeedIndex integer the index of the current speed in playbackSpeeds
---@field musicSource {stageTrack: StageTrack}? TODO: nothing sets it, so pausing doesn't pause the music, see https://github.com/panel-attack/panel-game/issues/919
local ReplayGameScene = class(
  function (self, sceneParams)
    self.frameAdvance = false
    self.playbackSpeeds = {-1, 0, 0.5, 1, 2, 3, 4, 8, 16}
    self.playbackSpeedIndex = 4
    self.saveReplay = false
    self:load()
  end,
  GameBaseScene
)

ReplayGameScene.name = "ReplayGameScene"

-- Returns a scene playing the replay, its match started and able to be paused
---@param replay ReplayV3
---@return ReplayGameScene
function ReplayGameScene.createFromReplay(replay)
  local match = ClientMatch.createFromReplay(replay)
  match.renderDuringPause = true
  match.supportsPause = true
  match:start()
  return ReplayGameScene({match = match})
end

-- A paused replay stays visible behind the heading, with no menu as presses of its own resume and leave it
function ReplayGameScene:createPauseScreen()
  self:addPauseScreen(PauseScreen({showsMatch = true}))
end

function ReplayGameScene:togglePause()
  self.match:togglePause()
  self:playValidationSfx()
  local musicSource = self.musicSource
  if musicSource then
    if self.match.isPaused then
      SoundController:pauseMusic()
    else
      SoundController:playMusic(musicSource.stageTrack)
    end
  end
end

function ReplayGameScene:update(dt)
  if self.match.ended then
    self:runGameOver()
  else
    self:runGame()
  end
end

local tick = 0
function ReplayGameScene:runGame()
  tick = tick + 1
  local playbackSpeed = self.playbackSpeeds[self.playbackSpeedIndex]

  if not self.match.isPaused then
    if playbackSpeed >= 1 then
      for i = 1, playbackSpeed do
        self.match:run()
      end
    elseif playbackSpeed < 0 then
      self:rewindToFrame(self.match.engine.clock + playbackSpeed)
    elseif playbackSpeed < 1 then
      local inverse = math.round(1 / playbackSpeed, 0)
      if tick % inverse == 0 then
        self.match:run()
      end
    end
  else
    if self.frameAdvance then
      self.match:togglePause()
      if playbackSpeed > 0 then
        self.match:run()
      elseif playbackSpeed < 0 then
        self:rewindToFrame(self.match.engine.clock - 1)
      end
      self.frameAdvance = false
      self.match:togglePause()
    end
  end

end

-- Rewinds the replay to the frame, taking back the wins credited at its end when it rewinds from there
---@param frame integer
function ReplayGameScene:rewindToFrame(frame)
  local winningTeam = self.match.ended and self.match:getWinningTeam()
  self.match:rewindToFrame(frame)
  if winningTeam and not self.match.ended then
    for _, winner in ipairs(winningTeam) do
      winner:setWinCount(winner.wins - 1)
    end
  end
end

-- Select advances a paused replay by a frame, left and right change the playback speed, start pauses and resumes, and a
-- back pauses and then leaves
---@param inputSource InputSource
---@param dt number
---@return boolean
function ReplayGameScene:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.REPLAY_ADVANCE_FRAME) then
    self.frameAdvance = true
  elseif inputSource:isPressedOrRepeating(UIKeyPress.REPLAY_FASTER) then
    self.playbackSpeedIndex = util.bound(1, self.playbackSpeedIndex + 1, #self.playbackSpeeds)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.REPLAY_SLOWER) then
    self.playbackSpeedIndex = util.bound(1, self.playbackSpeedIndex - 1, #self.playbackSpeeds)
  elseif inputSource:isPressed(UIKeyPress.BACK) then
    if self.match.isPaused then
      self:playCancelSfx()
      self.match:abort()
      GAME.navigationStack:pop()
    else
      self:togglePause()
    end
  elseif inputSource:isPressed(UIKeyPress.PAUSE) then
    self:togglePause()
  else
    return false
  end
  return true
end

-- A replay has presses of its own, which the hint bar doesn't name yet, see https://github.com/panel-attack/panel-game/issues/5
---@return HintAction[]
function ReplayGameScene:getHintActions()
  return {}
end

-- the replay keeps playing past its end, so it can be rewound from there
ReplayGameScene.runGameOver = ReplayGameScene.runGame

function ReplayGameScene:customDraw()
  local textPos = themes[config.theme].gameover_text_Pos
  local playbackText = self.playbackSpeeds[self.playbackSpeedIndex] .. "x"
  GraphicsUtil.printf(playbackText, textPos[0], textPos[1], consts.CANVAS_WIDTH, "center", nil, 1, 10)
end

function ReplayGameScene:drawHUD()
  for i, stack in ipairs(self.match.stacks) do
    if config.show_ingame_infos then
      stack:drawScore()
      stack:drawSpeed()
      prof.push("Stack:drawMultibar")
      stack:drawMultibar()
      prof.pop("Stack:drawMultibar")
    end

    if stack.player then
      stack:drawPlayerName()
      stack:drawWinCount()
      stack:drawRating()
    end

    stack:drawLevel()
    if stack.analytic and not DebugSettings.showStackDebugInfo() then
      prof.push("Stack:drawAnalyticData")
      stack:drawAnalyticData()
      prof.pop("Stack:drawAnalyticData")
    end
  end
end

-- A replay has no battle room to credit its winners, so it credits them itself, showing the win count after the match
---@param match ClientMatch
function ReplayGameScene:genericOnMatchEnded(match)
  GameBaseScene.genericOnMatchEnded(self, match)

  match:playWinSfx()
  for _, winner in ipairs(match:getWinningTeam() or {}) do
    winner:incrementWinCount()
  end
end

return ReplayGameScene