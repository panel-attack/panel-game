local tableUtils = require("common.lib.tableUtils")
local logger = require("common.lib.logger")
local system = require("client.src.system")

-- Seconds between checks for a change to the system's default audio output.
local PLAYBACK_DEVICE_CHECK_INTERVAL = 1

local function stopIfPlaying(audioSource)
  if audioSource:isPlaying() then
    audioSource:stop()
  end
end

-- global soundcontroller that controls music playback 
SoundController = {
  -- the active Music or StageTrack
  activeTrack = nil
}

-- applies the sfx volume setting to the passed sfx which can be a table of sources or a source itself
function SoundController:applySfxVolume(sfx)
  if (type(sfx) == "userdata" and sfx:typeOf("Source")) or sfx.TYPE == "SfxGroup" then
    sfx:setVolume(config.SFX_volume / 100)
  elseif type(sfx) == "table" then
    for _, v in pairs(sfx) do
      SoundController:applySfxVolume(v)
    end
  end
end

-- applies the music volume setting to the passed music which can be a table of sources or a source itself
function SoundController:applyMusicVolume(music)
  if type(music) == "table" then
    for _, v in pairs(music) do
      SoundController:applyMusicVolume(v)
    end
  elseif type(music) == "userdata" and music:typeOf("Source") then
    music:setVolume(config.music_volume / 100)
  end
end

-- Sets the volumes based on the current player configuration settings
function SoundController:applyConfigVolumes()
  GAME.muteSound = (config.master_volume == 0 or (config.SFX_volume == 0 and config.music_volume == 0))

  love.audio.setVolume(config.master_volume / 100)
  themes[config.theme]:applyConfigVolume()
  for _, character in pairs(characters) do
    character:applyConfigVolume()
  end
  for _, stage in pairs(stages) do
    stage:applyConfigVolume()
  end
end

function SoundController:setMasterVolume(volume)
  config.master_volume = volume
  GAME.muteSound = (config.master_volume == 0 or (config.SFX_volume == 0 and config.music_volume == 0))
  love.audio.setVolume(volume / 100)
end

-- stops all sources in a table of integer indexed sources or a sfx object from playing
function SoundController:stopSfx(sfx)

  -- If the sound object has stop and is playing functions we can use them to stop it.
  -- This could be a love Source object or a SfxGroup
  if sfx.stop and sfx.isPlaying then
    stopIfPlaying(sfx)
  elseif type(sfx) == "table" then
    for _, s in ipairs(sfx) do
      stopIfPlaying(s)
    end
  end
end

-- stops all on-going SFX in the SFX table and then randomly picks one to play
-- if the sfxTable is empty, the fallback sound is played instead
-- fallback can be another sfxTable or a single sound
function SoundController:playRandomSfx(sfxTable, fallback)
  if not GAME.muteSound then
    if sfxTable and #sfxTable > 0 then
      local sfx = tableUtils.getRandomElement(sfxTable)
      self:playSfx(sfx)
    elseif fallback then
      if type(fallback) == "table" then
        self:playRandomSfx(fallback)
      elseif type(fallback) == "userdata" and fallback:typeOf("Source") then
        self:playSfx(fallback)
      end
    end
  end
end

function SoundController:playSfx(sfx)
  if not GAME.muteSound then
    if sfx then
      stopIfPlaying(sfx)
      sfx:play()
    end
  end
end

-- fades out the active music over the next `fadeOutDuration` seconds
function SoundController:fadeOutActiveTrack(fadeOutDuration)
  assert(fadeOutDuration > 0, "fade out duration must be greater than 0")
  if self.activeTrack then
    self.fadeOutDuration = fadeOutDuration
    self.fadeOutStartTime = love.timer.getTime()
    self.fadeOutStartVolume = self.activeTrack:getVolume()
  end
end

function SoundController:updateFadeOut()
  if self.fadeOutStartTime and not GAME.muteSound then
    local time = love.timer.getTime()
    local percentage = (time - self.fadeOutStartTime) / self.fadeOutDuration
    if percentage >= 1 then
      self.fadeOutStartTime = nil
      self.fadeOutDuration = nil
      self.fadeOutStartVolume = nil
      self.activeTrack:stop()
      self.activeTrack:setVolume(config.music_volume / 100)
    else
      self.activeTrack:setVolume(self.fadeOutStartVolume * (1 - percentage))
    end
  end
end

function SoundController:cancelFadeOut()
  if self.activeTrack then
    self.activeTrack:setVolume(config.music_volume / 100)
  end
  self.fadeOutStartTime = nil
  self.fadeOutDuration = nil
  self.fadeOutStartVolume = nil
end

-- starts playing the music, resetting its volume to config.music_volume and stops the currently playing track if any
function SoundController:playMusic(music)
  if not GAME.muteSound and music then
    self:cancelFadeOut()
    if self.activeTrack then
      if music ~= self.activeTrack then
        self.activeTrack:stop()
        self.activeTrack = music
        self.activeTrack:setVolume(config.music_volume / 100)
        self.activeTrack:play()
      elseif not music:isPlaying() then
        self.activeTrack:play()
      end
    else
      self.activeTrack = music
      self.activeTrack:setVolume(config.music_volume / 100)
      self.activeTrack:play()
    end
  end
end

-- stops the currently playing track
function SoundController:stopMusic()
  if self.activeTrack then
    self:cancelFadeOut()
    self.activeTrack:stop()
  end
end

-- pauses the currently playing track
function SoundController:pauseMusic()
  if self.activeTrack then
    self.activeTrack:pause()
  end
end

---Switches to the system's default audio output if it changed, without recreating sources or restarting music.
---A listed device that fails to open is skipped for the next one, up to the device already playing.
---Linux follows output changes natively, so leave its audio routing unchanged.
function SoundController:followDefaultPlaybackDevice()
  if love.system.getOS() == "Linux" or not system.meetsLoveVersionRequirement(12, 0) then
    return
  end

  -- LÖVE lists the system default playback device first.
  local currentDevice = love.audio.getPlaybackDevice()
  local devices = love.audio.getPlaybackDevices()
  if not devices then
    return
  end
  for _, device in ipairs(devices) do
    if device == currentDevice then
      return
    end
    local success, message = love.audio.setPlaybackDevice(device)
    if success then
      logger.info("Switched audio output to " .. device)
      return
    end
    logger.warn("Failed to switch audio output to " .. device .. ": " .. tostring(message))
  end
end

---Follows the default audio output once per second outside of matches.
function SoundController:updatePlaybackDevice()
  -- Enumerating devices takes 1-5ms, too much for a match frame; regaining window focus still checks mid-match.
  if GAME:hasOngoingMatch() then
    return
  end

  -- Failed switches retry on the next check.
  local time = love.timer.getTime()
  if self.nextPlaybackDeviceCheck and time < self.nextPlaybackDeviceCheck then
    return
  end
  self.nextPlaybackDeviceCheck = time + PLAYBACK_DEVICE_CHECK_INTERVAL

  self:followDefaultPlaybackDevice()
end

function SoundController:update()
  self:updatePlaybackDevice()
  if self.activeTrack then
    self.activeTrack:update()
    self:updateFadeOut()
  end
end

return SoundController