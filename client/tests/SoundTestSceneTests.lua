local SoundTestScene = require("client.src.scenes.SoundTestScene")
local TestScreen = require("client.tests.TestScreen")
local NavigationStack = require("client.src.NavigationStack")
local logger = require("common.lib.logger")

-- Runs the test with the sound test shown on a navigation stack of its own, counting the validation sounds played
---@param test fun(soundTest: table, validationSounds: fun(): integer)
local function withSoundTest(test)
  local navigationStack = GAME.navigationStack
  local theme = GAME.theme
  local menuValidate = theme.sounds.menu_validate
  local validationSoundCount = 0
  theme.playValidationSfx = function() validationSoundCount = validationSoundCount + 1 end
  GAME.navigationStack = NavigationStack({})
  TestScreen.put(GAME.navigationStack)
  local ok, err = pcall(function()
    local soundTest = SoundTestScene()
    GAME.navigationStack:push(soundTest)
    GAME.navigationStack:updateSelf(1 / 60)
    test(soundTest, function() return validationSoundCount end)
  end)
  GAME.navigationStack = navigationStack
  theme.playValidationSfx = nil
  theme.sounds.menu_validate = menuValidate
  SoundController:stopMusic()
  assert(ok, err)
end

local function testChoosingAMusicTypePlaysNoValidationSound()
  withSoundTest(function(soundTest, validationSounds)
    local musicTypeButtonGroup = soundTest.soundTestMenu.menuItems[3].control

    musicTypeButtonGroup.buttons[2]:onClick(nil, 0)

    assert(musicTypeButtonGroup.value == "danger_music", "the danger music is chosen")
    assert(validationSounds() == 0, "choosing plays no validation sound, not " .. validationSounds())
  end)
  logger.trace("passed test testChoosingAMusicTypePlaysNoValidationSound")
end

local function testTheSoundTestLeavesTheThemesValidationSoundAlone()
  local menuValidate = GAME.theme.sounds.menu_validate
  withSoundTest(function()
    assert(GAME.theme.sounds.menu_validate == menuValidate, "the theme keeps its validation sound")
  end)
  logger.trace("passed test testTheSoundTestLeavesTheThemesValidationSoundAlone")
end

local function testChangingTheCharacterShowsItsSoundsInTheSameMenuItem()
  withSoundTest(function(soundTest)
    local menu = soundTest.soundTestMenu
    local characterStepper = menu.menuItems[1].control
    assert(#characterStepper.values >= 2, "there are characters to step between")
    local sfxMenuItem = menu.menuItems[5]
    local sfxStepper = sfxMenuItem.control
    local sfxValues = sfxStepper.values

    characterStepper:setState(2)
    GAME.navigationStack:getRoot():layOut()

    assert(menu.menuItems[5] == sfxMenuItem, "the sound effect menu item stays")
    assert(sfxMenuItem.control == sfxStepper and sfxStepper.parent == sfxMenuItem, "the item keeps the stepper")
    assert(sfxStepper.values ~= sfxValues, "the stepper shows the new character's sounds")
    local itemX = sfxMenuItem:getScreenPos()
    local stepperX = sfxStepper:getScreenPos()
    assert(stepperX + sfxStepper.layoutRect.width <= itemX + sfxMenuItem.layoutRect.width,
      "the item fits the stepper's new width")
  end)
  logger.trace("passed test testChangingTheCharacterShowsItsSoundsInTheSameMenuItem")
end

logger.info("running SoundTestSceneTests")
testChoosingAMusicTypePlaysNoValidationSound()
testTheSoundTestLeavesTheThemesValidationSoundAlone()
testChangingTheCharacterShowsItsSoundsInTheSameMenuItem()
