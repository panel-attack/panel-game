local Character = require("client.src.mods.Character")

-- Boot preloads every installed character, so preloading one opens none of its sounds
local function testPreloadingACharacterOpensNoSounds()
  local character = Character("client/assets/default_data/characters/Magellan", "Magellan")
  local openedPaths = {}
  local originalNewSource = love.audio.newSource
  love.audio.newSource = function(path, sourceType)
    openedPaths[#openedPaths + 1] = path
    return originalNewSource(path, sourceType)
  end
  character:preload()
  love.audio.newSource = originalNewSource

  assert(#openedPaths == 0, "preloading opened " .. #openedPaths .. " sounds: " .. table.concat(openedPaths, ", "))
end

testPreloadingACharacterOpensNoSounds()

-- Picking a character plays one of its own selection sounds at the player's volume, the first time and after
local function testPickingACharacterPlaysItsSelectionSound()
  local character = Character("client/assets/default_data/characters/Magellan", "Magellan")
  character.sfx_volume = 0.5
  local originalVolume = config.SFX_volume
  config.SFX_volume = 40
  character:preload()

  for _ = 1, 2 do
    character:playSelectionSfx()
    local selectionSfx = assert(character.sounds.selection, "no selection sound was opened")
    local playedSource = assert(selectionSfx.lastPlaying, "the selection sound was not played")
    local volume = playedSource:getVolume()
    assert(math.abs(volume - 0.2) < 0.001, "the selection sound plays at volume " .. volume .. " instead of 0.2")
  end

  character.sounds.selection:stop()
  config.SFX_volume = originalVolume
end

testPickingACharacterPlaysItsSelectionSound()

-- The sound is opened only when it is played, so a broken one has to be reported with the other broken mods at boot
local function testACharacterWithABrokenSelectionSoundIsInvalid()
  local path = "characterWithBrokenSelectionSound"
  love.filesystem.createDirectory(path)
  love.filesystem.write(path .. "/selection.ogg", "not a sound")
  local isValid, reason = Character(path, "brokenSelectionSound"):validate()
  love.filesystem.remove(path .. "/selection.ogg")
  love.filesystem.remove(path)

  assert(not isValid, "a character with a selection sound that can't be decoded is valid")
  assert(reason and reason:find("selection.ogg", 1, true), "the reason doesn't name the broken file: " .. tostring(reason))
end

testACharacterWithABrokenSelectionSoundIsInvalid()
