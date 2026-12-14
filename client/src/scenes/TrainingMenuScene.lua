local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local CharacterSelectVsSelfScene = require("client.src.scenes.CharacterSelectVsSelfScene")
local GameModes = require("common.data.GameModes")
local GameBaseScene = require("client.src.scenes.GameBaseScene")
local save = require("client.src.save")
local InputSource = require("client.src.input.InputSource")

local TrainingMenuScene = class(
  function (self, sceneParams)
    self.backgroundImg = themes[config.theme].images.bg_main
    self.music = "inherit"
    self.menu = nil
    self:load(sceneParams)
  end,
  Scene
)

TrainingMenuScene.name = "TrainingMenuScene"

local function exitMenu(backButton)
  backButton:playCancelSfx()
  GAME.navigationStack:pop()
end

local function createBasicTrainingMode(name, width, height)
  local delayBeforeStart = 150
  local delayBeforeRepeat = 900
  local attacksPerVolley = 50
  local attackPatterns = {}

  for i = 1, attacksPerVolley do
    table.insert(attackPatterns, {width = width, height = height, startTime = i, metal = false, chain = false, endsChain = false})
  end

  local customTrainingModeData = {delayBeforeStart = delayBeforeStart, delayBeforeRepeat = delayBeforeRepeat, attackPatterns = attackPatterns}

  return customTrainingModeData
end

function TrainingMenuScene:goToCharacterSelect(value, width, height)
  if value == nil then
    value = createBasicTrainingMode("", width, height)
  end
  GAME.battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_TRAINING), GameBaseScene)
  if GAME.battleRoom then
    GAME.localPlayer:setAttackEngineSettings(value)
    GAME.navigationStack:push(CharacterSelectVsSelfScene({battleRoom = GAME.battleRoom}))
  end
end

function TrainingMenuScene:load(sceneParams)
  local garbagePatternNames = {"Custom", "combo_storm", "factory", "large_garbage"}
  local garbagePatternValues = {
    nil,
    createBasicTrainingMode(loc("combo_storm"), 4, 1),
    createBasicTrainingMode(loc("factory"), 6, 2),
    createBasicTrainingMode(loc("large_garbage"), 6, 12),
  }
  local translatableGarbagePatternNames = {"combo_storm", "factory", "large_garbage"}
  for _, value in ipairs(save.readAttackFiles("training")) do
    table.insert(garbagePatternNames, value.name)
    table.insert(garbagePatternValues, value)
  end
  
  local garbagePatternChoiceNames = {}
  for _, garbagepatternName in ipairs(garbagePatternNames) do
    table.insert(garbagePatternChoiceNames, {
        text = garbagepatternName,
        translate = tableUtils.contains(translatableGarbagePatternNames, garbagepatternName)})
  end

  local garbagePatternStepper = ui.Stepper({
      names = garbagePatternChoiceNames,
      values = garbagePatternValues,
      selectedIndex = 1,
      onChange = function(value)
        self:playMoveSfx()
      end
    }
  )

  local widthSlider = ui.MenuSlider({
    min = 1,
    max = 6,
    value = 1,
    onValueChange = function() garbagePatternStepper:setState(1) end
  })

  local heightSlider = ui.MenuSlider({
    min = 1,
    max = 99,
    value = 1,
    onValueChange = function() garbagePatternStepper:setState(1) end
  })

  local menuItems = {
    ui.StepperMenuItem({title = "Garbage Pattern", translate = false, stepper = garbagePatternStepper}),
    ui.SliderMenuItem({title = "width", slider = widthSlider}),
    ui.SliderMenuItem({title = "height", slider = heightSlider}),
    ui.ButtonMenuItem({title = "go_", onClick = function()
      self:goToCharacterSelect(garbagePatternStepper.value, widthSlider.value, heightSlider.value)
    end}),
    ui.ButtonMenuItem({title = "back", onClick = exitMenu})
  }

  self.menu = ui.Menu.createCenteredMenu(menuItems)
  self.uiRoot:addChild(self.menu)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)
end

function TrainingMenuScene:update(dt)
  self.backgroundImg:play(self.animator)
end

function TrainingMenuScene:draw()
  self.backgroundImg:draw()
  self.uiRoot:draw()
end

return TrainingMenuScene