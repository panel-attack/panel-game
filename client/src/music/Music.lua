local class = require("common.lib.class")
local musicThread = love.thread.newThread("client/src/music/PlayMusicThread.lua")
local FileUtils = require("client.src.FileUtils")
local logger = require("common.lib.logger")

local function playSource(source)
  if musicThread:isRunning() then
    musicThread:wait()
  end
  musicThread:start(source)
end

local BUFFER_SIZE = 4096
local BUFFER_COUNT = 32

---@class Music
---@operator call:Music
---@field package mainDecoder love.Decoder
---@field package startDecoder love.Decoder? start source of the music
---@field package hasDecodedStart boolean if the start has been decoded to its end since the music last started from the beginning
---@field package paused boolean? if the music is currently playing (false), paused (true) or stopped (nil)
---@field package queueableSource love.Source
---@field path string?
---@field mainFilename string?
---@field startFilename string?

-- construct a music object with a looping `main` music and an optional `start` played as the intro
-- the music is streamed via a queueable source 
---@class Music
---@overload fun(main: love.Decoder, start: love.Decoder?): Music
local Music = class(
---@param music Music
---@param mainDecoder love.Decoder
---@param startDecoder love.Decoder?
function(music, mainDecoder, startDecoder)
  music.mainDecoder = mainDecoder
  music.startDecoder = startDecoder
  music.hasDecodedStart = false
  -- with the default buffer count of 8, in some scenarios the music would end prematurely due to Music:update not being called frequently enough
  music.queueableSource = love.audio.newQueueableSource(mainDecoder:getSampleRate(), mainDecoder:getBitDepth(), mainDecoder:getChannelCount(), BUFFER_COUNT)
end)

Music.TYPE = "Music"
Music.buffersize = BUFFER_SIZE

-- Decodes the next piece of the music: the start once, then the main music over and over
---@return love.SoundData
function Music:decodeNextChunk()
  local startDecoder = self.startDecoder
  if startDecoder and not self.hasDecodedStart then
    local startChunk = startDecoder:decode()
    if startChunk then
      return startChunk
    end
    self.hasDecodedStart = true
  end

  local chunk = self.mainDecoder:decode()
  if not chunk then
    self.mainDecoder:seek(0)
    chunk = self.mainDecoder:decode()
  end
  return chunk
end

function Music:buffer()
  local freeBufferCount = self.queueableSource:getFreeBufferCount()
  for i = 1, freeBufferCount do
    self.queueableSource:queue(self:decodeNextChunk())
  end
end

-- starts playing the music if it was not already playing
function Music:play()
  self:buffer()

  logger.debug("playing " .. (self.path or "Unknown") .. "/" .. (self.mainFilename or "Unknown"))

  playSource(self.queueableSource)
  self.paused = false
end

---@return boolean? # if the music is currently playing
function Music:isPlaying()
  return self.paused == false
end

-- stops the music and resets it (whether it was playing or not)
function Music:stop()
  logger.debug("stopped " .. (self.path or "Unknown") .. "/" .. (self.mainFilename or "Unknown"))
  self.paused = nil
  self.queueableSource:stop()
  self.mainDecoder:seek(0)
  local startDecoder = self.startDecoder
  if startDecoder then
    startDecoder:seek(0)
    self.hasDecodedStart = false
  end
end

-- pauses the music
function Music:pause()
  self.paused = true
  self.queueableSource:pause()
end

---@return boolean # if the music is currently paused
function Music:isPaused()
  return self.paused
end

---@param volume number sets the volume of the source to a specific number
function Music:setVolume(volume)
  self.queueableSource:setVolume(volume)
end

---@return number volume
function Music:getVolume()
  return self.queueableSource:getVolume()
end

function Music:update()
  if self.paused == false then
    self:buffer()
    -- on very long frames it could happen that the music runs out of buffers and stopped due to that even though we never intended to stop the music
    if not self.queueableSource:isPlaying() and not musicThread:isRunning() then
      -- in that case, resume playing rather than starting over
      logger.debug("Resumed music play after interrupt")
      playSource(self.queueableSource)
    end
  end
end

---@param path string
---@param name string
---@return Music?
function Music.load(path, name)
  local startDecoder
  local startName = FileUtils.getSoundFileName(name .. "_start", path)
  local mainName = FileUtils.getSoundFileName(name, path)

  if not mainName then
    return
  end

  if startName then
    startDecoder = love.sound.newDecoder(path .. "/" .. startName, BUFFER_SIZE)
  end

  local mainDecoder = love.sound.newDecoder(path .. "/" .. mainName, BUFFER_SIZE)

  if startDecoder then
    if mainDecoder:getSampleRate() ~= startDecoder:getSampleRate() or mainDecoder:getBitDepth() ~= startDecoder:getBitDepth() or mainDecoder:getChannelCount() ~= startDecoder:getChannelCount() then
      error("Failed to load music " .. name .. " for " .. path .. ":\n"
      .. "Sample rate, bit depth or channel count are different between " .. startName .. " and " .. mainName)
    end
  end

  local duration = mainDecoder:getDuration()
  if duration > 0 and duration < 3 then
    error("Failed to load music " .. mainName .. " for " .. path .. ":\n"
    .. "The looping portion of music has to be at least 3 seconds long")
  end

  local m = Music(mainDecoder, startDecoder)
  m.path = path
  m.mainFilename = mainName
  m.startFilename = startName
  return m
end

function Music.validate(path, name)
  local mainName = FileUtils.getSoundFileName(name, path)

  if mainName then
    local mainDecoder = Music.tryGetDecoder(path .. "/" .. mainName, BUFFER_SIZE)

    if not mainDecoder then
      return false, name .. " music at " .. path .. " failed to validate:\n"
      .. "Could not decode file"
    end

    local duration = mainDecoder:getDuration()
    if duration > 0 and duration < 3 then
      return false , name .. " music at " .. path .. " failed to validate:\n"
      .. "The looping portion of music has to be at least 3 seconds long"
    end

    local startName = FileUtils.getSoundFileName(name .. "_start", path)
    if startName then
      local startDecoder = Music.tryGetDecoder(path .. "/" .. startName, BUFFER_SIZE)
      if not startDecoder then
        return false, name .. " music at " .. path .. " failed to validate:\n"
        .. "Could not decode file"
      end

      if mainDecoder:getSampleRate() ~= startDecoder:getSampleRate() then
        return false, name .. " music at " .. path .. " failed to validate: The sample rate has to be identical between start and main music file."
      end
      if mainDecoder:getBitDepth() ~= startDecoder:getBitDepth() then
        return false, name .. " music at " .. path .. " failed to validate: The bit depth has to be identical between start and main music file."
      end
      if mainDecoder:getChannelCount() ~= startDecoder:getChannelCount() then
        return false, name .. " music at " .. path .. " failed to validate: The channel count has to be identical between start and main music file."
      end
      if not startDecoder:decode() then
        return false, name .. " music at " .. path .. " failed to validate: The start music file has no sound in it."
      end

      startDecoder:release()
    end

    mainDecoder:release()
  end

  return true
end

---@param path string
---@param bufferSize integer
---@return love.Decoder?
function Music.tryGetDecoder(path, bufferSize)
  local success, decoder = pcall(love.sound.newDecoder, path, bufferSize)
  if success then
    return decoder
  end
end

return Music