local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local tableUtils = require("common.lib.tableUtils")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local InputSource = require("client.src.input.InputSource")

local MUSIC_FILES = {normal_music = true, normal_music_start = true, danger_music = true, danger_music_start = true}
local SOUND_FORMATS = {mp3 = true, ogg = true, wav = true, it = true, flac = true}
local MUSIC_TYPE_CHOICES = {
  {value = "normal_music", text = "Normal", translate = false},
  {value = "danger_music", text = "Danger", translate = false},
}
local BACKGROUND_MUSIC_CHOICES = {
  {value = "", text = "op_off"},
  {value = "character", text = "character"},
  {value = "stage", text = "stage"},
}

-- Plays the music of the type from the character's or stage's stage track, loading it first when needed, or stops the music when
-- it has none
---@param source "character"|"stage"
---@param id string
---@param musicType "normal_music"|"danger_music"
local function playMusic(source, id, musicType)
  local musicSource
  if source == "character" then
    if not characters[id].fullyLoaded and not characters[id].musics[musicType] then
      characters[id]:sound_init(true, false)
    end
    musicSource = characters[id]
  elseif source == "stage" then
    if not stages[id].fullyLoaded and not stages[id].musics[musicType] then
      stages[id]:sound_init(true, false)
    end
    musicSource = stages[id]
  end

  if musicSource.stageTrack then
    musicSource.stageTrack:changeMusic(musicType == "danger_music")
    SoundController:playMusic(musicSource.stageTrack)
  else
    SoundController:stopMusic()
  end
end

-- Returns the choices of the mods in use in the player's order, each named by its display name, leaving out the random mod,
-- which has no music of its own
---@param ids string[] every mod's id in the player's order
---@param modsInUse table<string, {id: string, display_name: string}>
---@param randomId string
---@return SettingChoice[]
local function getModChoices(ids, modsInUse, randomId)
  local choices = {}
  for _, id in ipairs(ids) do
    local mod = modsInUse[id]
    if mod and id ~= randomId then
      choices[#choices + 1] = {value = id, text = mod.display_name, translate = false}
    end
  end
  return choices
end

-- Hears a character's or stage's music and a character's sounds: rows picking the character, the stage, the music's type, whose
-- music plays in the background and the character's sound, then a row playing that sound, under a top bar naming it under the
-- menus it was opened from. The menu's music stops while it is open, and back stops every sound and leaves.
---@class SoundTestScene : Scene
---@field characterId string the character whose music and sounds are heard
---@field stageId string the stage whose music is heard
---@field musicType "normal_music"|"danger_music"
---@field backgroundMusic ""|"character"|"stage" whose music plays, nobody's when ""
---@field sfxChoices SettingChoice[] the character's sounds, which the sound row offers, refilled in place for another character
---@field sfx string? the file of the character's sound the sound row is on, nil for a character without sounds
---@field sfxRow MenuRow the row picking one of the character's sounds, whose picker is refilled for another character
---@field page MenuPage
---@overload fun(sceneParams: table?): SoundTestScene
local SoundTestScene = class(
  ---@param self SoundTestScene
  function(self, sceneParams)
    self:load()
  end,
  Scene
)

SoundTestScene.name = "SoundTestScene"

-- Returns the files of the character's sounds, leaving out its music
---@param characterId string
---@return string[]
function SoundTestScene.getCharacterSfxFiles(characterId)
  local characterFiles = love.filesystem.getDirectoryItems(characters[characterId].path)
  return tableUtils.filter(characterFiles, function(fileName)
    return not MUSIC_FILES[string.match(fileName, "(.*)[.]")] and SOUND_FORMATS[string.match(fileName, "[.](.*)")]
  end)
end

-- Fills the choices with the character's sounds in place, each named by its file without the extension
---@param choices SettingChoice[]
---@param characterId string
local function fillSfxChoices(choices, characterId)
  for i = #choices, 1, -1 do
    choices[i] = nil
  end
  for i, file in ipairs(SoundTestScene.getCharacterSfxFiles(characterId)) do
    choices[i] = {value = file, text = string.match(file, "(.*)[.]"), translate = false}
  end
end

function SoundTestScene:load()
  local characterChoices = getModChoices(characterIds, characters, consts.RANDOM_CHARACTER_SPECIAL_VALUE)
  local stageChoices = getModChoices(stageIds, stages, consts.RANDOM_STAGE_SPECIAL_VALUE)
  self.characterId = characterChoices[1].value
  self.stageId = stageChoices[1].value
  self.musicType = "normal_music"
  self.backgroundMusic = ""
  self.sfxChoices = {}
  fillSfxChoices(self.sfxChoices, self.characterId)
  self.sfx = self.sfxChoices[1] and self.sfxChoices[1].value

  local backgroundRow = ui.SettingRows.createButtonGroupRow("Background", BACKGROUND_MUSIC_CHOICES, function()
    return self.backgroundMusic
  end, function(value)
    self.backgroundMusic = value
    self:playBackgroundMusic()
  end)
  backgroundRow.translate = false
  self.sfxRow = ui.SettingRows.createPickerRow("op_music_sfx", self.sfxChoices, function()
    return self.sfx
  end, function(value)
    self.sfx = value
  end)

  self.page = ui.MenuPage({title = "mm_music_test", textSizes = ui.MenuItem.TEXT_SIZES, rows = {
    ui.SettingRows.createPickerRow("character", characterChoices, function()
      return self.characterId
    end, function(value)
      self:pickCharacter(value)
    end),
    ui.SettingRows.createPickerRow("stage", stageChoices, function()
      return self.stageId
    end, function(value)
      self.stageId = value
      if self.backgroundMusic == "stage" then
        self:playBackgroundMusic()
      end
    end),
    ui.SettingRows.createButtonGroupRow("op_music_type", MUSIC_TYPE_CHOICES, function()
      return self.musicType
    end, function(value)
      self.musicType = value
      if self.backgroundMusic ~= "" then
        self:playBackgroundMusic()
      end
    end),
    backgroundRow,
    self.sfxRow,
    {title = "op_music_play", createItem = function(options)
      ---@cast options ButtonMenuItemOptions
      options.onClick = function()
        self:playSfx()
      end
      return ui.ButtonMenuItem(options)
    end},
  }, onBack = function()
    self:leave()
  end})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)

  self:setMenuBackground()

  SoundController:stopMusic()
end

-- Hears the character: lists its sounds in the sound row, on the first, and plays its music when the background is the character's
---@param characterId string
function SoundTestScene:pickCharacter(characterId)
  self.characterId = characterId
  fillSfxChoices(self.sfxChoices, characterId)
  self.sfx = self.sfxChoices[1] and self.sfxChoices[1].value
  local names, values = ui.SettingRows.splitChoices(self.sfxChoices)
  local sfxItem = self.page:findItem(self.sfxRow) --[[@as PopupPickerMenuItem]]
  sfxItem.picker:setChoices(names, values, 1)
  if self.backgroundMusic == "character" then
    self:playBackgroundMusic()
  end
end

-- Plays the picked type of music of the character or stage the background is set to, or stops the music when it is off
function SoundTestScene:playBackgroundMusic()
  if self.backgroundMusic == "character" then
    playMusic("character", self.characterId, self.musicType)
  elseif self.backgroundMusic == "stage" then
    playMusic("stage", self.stageId, self.musicType)
  else
    SoundController:stopMusic()
  end
end

-- Plays the sound the sound row is on, when the character has any
function SoundTestScene:playSfx()
  if self.sfx then
    love.audio.play(love.audio.newSource(characters[self.characterId].path .. "/" .. self.sfx, "static"))
  end
end

---@return string
function SoundTestScene:getTitle()
  return loc("mm_music_test")
end

-- Stops the music and every sound and leaves
function SoundTestScene:leave()
  SoundController:stopMusic()
  love.audio.stop()
  GAME.navigationStack:pop()
end

return SoundTestScene
