local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")

-- A group of SFX that belong together
-- Only 1 SFX in the group may play at the same time
-- playing another SFX from the group will interrupt other ongoing SFX
---@class SfxGroup
---@field fileGroup FileGroup
---@field fileNames string[]
---@field sources table<integer, love.Source> the opened files by their index in fileNames
---@field volumeMultiplier number
---@field volume number
---@field lastPlaying love.Source
---@overload fun(fileGroup: FileGroup, volumeMultiplier: number?, opensOnPlay: boolean?): SfxGroup
local SfxGroup = class(
---@param fileGroup FileGroup
---@param volumeMultiplier number?
---@param opensOnPlay boolean? opens each file the first time it is played instead of all of them now
function(self, fileGroup, volumeMultiplier, opensOnPlay)
  self.fileGroup = fileGroup
  self.volumeMultiplier = volumeMultiplier or 1
  self.volume = 1

  -- fileGroup.indexedFiles may have gaps; this may be relevant to a SfxGroupGroup but not for a SfxGroup, just use all files
  self.fileNames = tableUtils.toContinuouslyIndexedTable(fileGroup.indexedFiles)
  self.sources = {}
  if not opensOnPlay then
    for i = 1, #self.fileNames do
      self:openSource(i)
    end
  end
end)

SfxGroup.TYPE = "SfxGroup"

---@param index integer
function SfxGroup:openSource(index)
  local source = love.audio.newSource(self.fileGroup.path .. "/" .. self.fileNames[index], "static")
  source:setVolume(self.volume * self.volumeMultiplier)
  self.sources[index] = source
end

function SfxGroup:setVolume(volume)
  self.volume = volume
  for _, source in pairs(self.sources) do
    source:setVolume(volume * self.volumeMultiplier)
  end
end

---@param index integer? optionally specify an exact index you want to play if possible
function SfxGroup:play(index)
  self:stop()

  if not index or not self.fileNames[index] then
    index = math.random(#self.fileNames)
  end
  if not self.sources[index] then
    self:openSource(index)
  end

  self.lastPlaying = self.sources[index]
  self.lastPlaying:play()
end

function SfxGroup:isPlaying()
  if not self.lastPlaying then
    return false
  else
    local playing = self.lastPlaying:isPlaying()
    return playing
  end
end

function SfxGroup:stop()
  if self:isPlaying() then
    self.lastPlaying:stop()
  end
  self.lastPlaying = nil
end

function SfxGroup:clone()
---@diagnostic disable-next-line: param-type-mismatch
  local clone = setmetatable({}, SfxGroup)
  clone.fileGroup = self.fileGroup
  clone.volumeMultiplier = self.volumeMultiplier
  clone.volume = self.volume
  clone.fileNames = self.fileNames
  clone.sources = {}
  for i, source in pairs(self.sources) do
    clone.sources[i] = source:clone()
  end

  return clone
end

return SfxGroup