local Music = require("client.src.music.Music")

local MUSIC_PATH = "client/assets/default_data/characters/Madam Q"
local MUSIC_NAME = "normal_music"
local START_FILE = MUSIC_PATH .. "/normal_music_start.ogg"
local MAIN_FILE = MUSIC_PATH .. "/normal_music.ogg"

-- Returns the samples of each piece the file decodes to, in order
---@param filePath string
---@return string[]
local function decodeFile(filePath)
  local decoder = love.sound.newDecoder(filePath, Music.buffersize)
  local chunks = {}
  local chunk = decoder:decode()
  while chunk do
    chunks[#chunks + 1] = chunk:getString()
    chunk = decoder:decode()
  end
  return chunks
end

---@param music Music
---@param expectedChunks string[]
---@param firstIndex integer the expected chunk the music should decode next
---@param what string
local function assertDecodes(music, expectedChunks, firstIndex, what)
  for i = firstIndex, #expectedChunks do
    assert(music:decodeNextChunk():getString() == expectedChunks[i], what .. " differs at piece " .. i .. " of " .. #expectedChunks)
  end
end

-- An intro can be minutes long, so loading music decodes none of it and playing decodes it piece by piece
local function testLoadingMusicDecodesNoIntro()
  local decodedByteCount = 0
  local originalNewDecoder = love.sound.newDecoder
  love.sound.newDecoder = function(filePath, bufferSize)
    local decoder = originalNewDecoder(filePath, bufferSize)
    return setmetatable({}, {__index = function(_, methodName)
      return function(_, ...)
        local result = decoder[methodName](decoder, ...)
        if methodName == "decode" and result then
          decodedByteCount = decodedByteCount + result:getSize()
        end
        return result
      end
    end})
  end
  Music.load(MUSIC_PATH, MUSIC_NAME)
  love.sound.newDecoder = originalNewDecoder

  assert(decodedByteCount == 0, "loading the music decoded " .. decodedByteCount .. " bytes of it into memory")
end

testLoadingMusicDecodesNoIntro()

local function testIntroPlaysOnceBeforeTheMainMusicLoops()
  local music = assert(Music.load(MUSIC_PATH, MUSIC_NAME))
  local mainChunks = decodeFile(MAIN_FILE)

  assertDecodes(music, decodeFile(START_FILE), 1, "the intro")
  assertDecodes(music, mainChunks, 1, "the main music")
  assertDecodes(music, mainChunks, 1, "the main music's second time")
end

testIntroPlaysOnceBeforeTheMainMusicLoops()

-- Pausing keeps the place in the intro, and stopping goes back to its beginning
local function testPausingAndStoppingDuringTheIntro()
  local music = assert(Music.load(MUSIC_PATH, MUSIC_NAME))
  local startChunks = decodeFile(START_FILE)

  for i = 1, 5 do
    music:decodeNextChunk()
  end
  music:pause()
  assertDecodes(music, startChunks, 6, "the intro after pausing")

  music:stop()
  assertDecodes(music, startChunks, 1, "the intro after stopping")
end

testPausingAndStoppingDuringTheIntro()

local function testAnIntroWithoutSoundIsInvalid()
  local path = "musicWithEmptyIntro"
  local oneSecond = 44100
  local soundData = love.sound.newSoundData(4 * oneSecond, 44100, 16, 1)
  local header = "RIFF%sWAVEfmt " .. love.data.pack("string", "<I4I2I2I4I4I2I2", 16, 1, 1, 44100, 88200, 2, 16) .. "data%s"
  local function createWav(samples)
    return header:format(love.data.pack("string", "<I4", 36 + #samples), love.data.pack("string", "<I4", #samples)) .. samples
  end
  love.filesystem.createDirectory(path)
  love.filesystem.write(path .. "/normal_music.wav", createWav(soundData:getString()))
  love.filesystem.write(path .. "/normal_music_start.wav", createWav(""))
  local isValid, reason = Music.validate(path, "normal_music")
  love.filesystem.remove(path .. "/normal_music.wav")
  love.filesystem.remove(path .. "/normal_music_start.wav")
  love.filesystem.remove(path)

  assert(not isValid, "music with an intro that has no sound in it is valid")
  assert(reason and reason:find("no sound", 1, true), "the intro is invalid for another reason: " .. tostring(reason))
end

testAnIntroWithoutSoundIsInvalid()
