local Player = require("client.src.Player")
local GameModes = require("common.data.GameModes")
local BattleRoom = require("client.src.BattleRoom")
local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local CharacterSelect2pScene = require("client.src.scenes.CharacterSelect2pScene")
local Character = require("client.src.mods.Character")

-- Runs test on a fresh navigation stack with the theme's menu sounds counted instead of played,
-- putting both back afterwards even if it fails
---@param test fun(menuSoundCount: fun(): integer)
local function whileCountingMenuSounds(test)
  local theme = GAME.theme
  local originals = {theme.playValidationSfx, theme.playMoveSfx, theme.playCancelSfx}
  local originalNavigationStack = GAME.navigationStack
  local count = 0
  local function countSound()
    count = count + 1
  end
  theme.playValidationSfx = countSound
  theme.playMoveSfx = countSound
  theme.playCancelSfx = countSound
  GAME.navigationStack = NavigationStack({})

  local ok, err = pcall(test, function() return count end)

  theme.playValidationSfx, theme.playMoveSfx, theme.playCancelSfx = originals[1], originals[2], originals[3]
  GAME.navigationStack = originalNavigationStack
  assert(ok, err)
end

-- Changes a remote player's ranked choice and level the way the server's menu state and match start messages do
---@param player Player
local function changeSettingsFromNetwork(player)
  player:updateSettings({wantsRanked = not player.settings.wantsRanked})
  player:setLevel(player.settings.level == 10 and 9 or 10)
end

local function testCharacterSelectPlaysSoundsOnlyWhileShown()
  local room = BattleRoom(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), nil, true)
  room.spectating = true
  room:addPlayer(Player("Player1", -1, false))
  room:addPlayer(Player("Player2", -2, false))

  whileCountingMenuSounds(function(menuSoundCount)
    GAME.navigationStack:push(CharacterSelect2pScene({battleRoom = room}))
    GAME.navigationStack:updateSelf(1 / 60)
    -- the game scene goes on top of character select for the match and the time between matches
    ---@class CharacterSelectSoundTestScene : Scene
    local gameScene = Scene({})
    gameScene.name = "Game"
    GAME.navigationStack:push(gameScene)
    GAME.navigationStack:updateSelf(1 / 60)

    changeSettingsFromNetwork(room.players[1])
    assert(menuSoundCount() == 0, "character select played " .. menuSoundCount() .. " menu sounds under another scene")

    GAME.navigationStack:pop()
    GAME.navigationStack:updateSelf(1 / 60)

    changeSettingsFromNetwork(room.players[1])
    assert(menuSoundCount() == 2, "character select played " .. menuSoundCount() .. " menu sounds for ranked and level changing instead of 2")
  end)

  room:shutdown()
end

testCharacterSelectPlaysSoundsOnlyWhileShown()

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
  assert(reason:find("selection.ogg", 1, true), "the reason doesn't name the broken file: " .. reason)
end

testACharacterWithABrokenSelectionSoundIsInvalid()
