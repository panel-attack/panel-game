local class = require("common.lib.class")
local SoundController = require("client.src.music.SoundController")

-- Runs a test with the theme's music replaced by stand-in tracks that record when each starts and stops, and the music on
local TrackRecorder = {}

-- A stand-in for a theme's or a stage's track that writes what it is told to a list of events instead of playing
---@class RecordingTrack : StageTrack
---@field name string
---@field events string[] what the track was told, such as "start <name>", in the order it happened
---@field isStarted boolean
---@field state string "danger" or "normal"
---@overload fun(name: string, events: string[]): RecordingTrack
local RecordingTrack = class(
---@param self RecordingTrack
---@param name string
---@param events string[]
function(self, name, events)
  self.name = name
  self.events = events
  self.isStarted = false
  self.state = "normal"
end)

function RecordingTrack:play()
  if not self.isStarted then
    self.events[#self.events + 1] = "start " .. self.name
    self.isStarted = true
  end
end

function RecordingTrack:pause()
  if self.isStarted then
    self.events[#self.events + 1] = "pause " .. self.name
    self.isStarted = false
  end
end

function RecordingTrack:stop()
  if self.isStarted then
    self.events[#self.events + 1] = "stop " .. self.name
    self.isStarted = false
  end
end

---@return boolean
function RecordingTrack:isPlaying()
  return self.isStarted
end

function RecordingTrack:setVolume(volume)
end

---@return number
function RecordingTrack:getVolume()
  return 1
end

---@param useDangerMusic boolean
function RecordingTrack:changeMusic(useDangerMusic)
  self.state = "normal"
  if useDangerMusic then
    self.state = "danger"
  end
  self.events[#self.events + 1] = self.state .. " " .. self.name
end

---@class TrackRecording
---@field events string[] every start and stop of a track, in order: "start main", "stop main"

-- Runs the test with the theme's tracks replaced by stand-ins for the labels, the music unmuted and menu music on, and puts the
-- theme's tracks, the playing track and the settings back however it ends
---@param labels MusicLabel[] the labels the theme has a track for during the test
---@param testFunction fun(recording: TrackRecording)
function TrackRecorder.run(labels, testFunction)
  local theme = GAME.theme
  local musics, activeTrack, muteSound, enableMenuMusic = theme.musics, SoundController.activeTrack, GAME.muteSound,
      config.enableMenuMusic
  local recording = {events = {}}
  local standIns = {}
  for _, label in ipairs(labels) do
    standIns[label] = RecordingTrack(label, recording.events)
  end
  theme.musics = standIns
  SoundController.activeTrack = nil
  GAME.muteSound = false
  config.enableMenuMusic = true

  local ok, err = pcall(testFunction, recording)

  theme.musics = musics
  SoundController.activeTrack = activeTrack
  GAME.muteSound = muteSound
  config.enableMenuMusic = enableMenuMusic
  if not ok then
    error(err, 0)
  end
end

-- Returns a stand-in for a stage's track, recording to the recording's events
---@param recording TrackRecording
---@param name string
---@return RecordingTrack
function TrackRecorder.createTrack(recording, name)
  return RecordingTrack(name, recording.events)
end

-- Returns the name of the track playing, or nil when none plays
---@return string?
function TrackRecorder.playingTrack()
  local track = SoundController.activeTrack
  if track and track:isPlaying() then
    return track.name
  end
end

return TrackRecorder
