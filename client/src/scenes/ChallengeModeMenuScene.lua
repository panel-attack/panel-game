local Scene = require("client.src.scenes.Scene")
local class = require("common.lib.class")
local ChallengeMode = require("client.src.ChallengeMode")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local CharacterSelectChallengeScene = require("client.src.scenes.CharacterSelectChallengeScene")
local ChallengeRunRecords = require("client.src.scenes.components.ChallengeRunRecords")
local InputSource = require("client.src.input.InputSource")

-- lets the records and the discard warning pin to the menu
local MENU_ID = "challengeMenu"
-- how far left of the middle of the screen the menu sits, so that it and the records right of it are about centered together
local MENU_OFFSET = -130
-- the room between the menu and the records right of it
local RECORDS_GAP = 40
-- the room between the discard warning and the answers to it under it
local WARNING_GAP = 16
-- pins the records' left to the menu's right
---@type LayoutFloating
local RECORDS_FLOATING = {
  attachTo = "element", parentId = MENU_ID, attachPoints = {element = "leftCenter", parent = "rightCenter"},
  offset = {x = RECORDS_GAP, y = 0}
}
-- pins the discard warning's bottom above the top of the menu, which is as high as the answers to it while it is shown
---@type LayoutFloating
local WARNING_FLOATING = {
  attachTo = "element", parentId = MENU_ID, attachPoints = {element = "centerBottom", parent = "centerTop"},
  offset = {x = 0, y = -WARNING_GAP}
}

-- Picks the difficulty of a challenge and whether to continue its unfinished run or start a new one
---@class ChallengeModeMenuScene : Scene
---@field save ChallengeModeSave
---@field runRecords ChallengeRunRecords
---@field discardWarning Label shown above the menu while it asks whether to throw away the unfinished run
---@field menu Menu
---@field menuSizing LayoutSizingAxes the menu's sizing while it doesn't ask about the unfinished run
local ChallengeModeMenuScene = class(
  function (self, sceneParams)
    self.backgroundImg = themes[config.theme].images.bg_main
    self.music = "inherit"
    self.save = sceneParams and sceneParams.save or GAME.challengeModeSave
    self:load(sceneParams)
  end,
  Scene
)

ChallengeModeMenuScene.name = "ChallengeModeMenuScene"

local function exitMenu(backButton)
  backButton:playCancelSfx()
  GAME.navigationStack:pop()
end

-- Starts the challenge of the difficulty, continuing run or starting a new one if run is nil
---@param difficulty integer
---@param run ChallengeRun?
function ChallengeModeMenuScene:goToCharacterSelect(difficulty, run)
  self:playValidationSfx()
  GAME.battleRoom = ChallengeMode.create(difficulty, self.save, run)
  GAME.navigationStack:replace(CharacterSelectChallengeScene({battleRoom = GAME.battleRoom}))
end

function ChallengeModeMenuScene:load(sceneParams)
  local difficultyNames = {}
  local challengeModes = {}
  for i = 1, ChallengeMode.numDifficulties do
    table.insert(difficultyNames, {text = "challenge_difficulty_" .. i})
    table.insert(challengeModes, i)
  end

  self.difficultyStepper = ui.Stepper({
      names = difficultyNames,
      values = challengeModes,
      selectedIndex = self.save:getLastDifficulty() or 1,
      onChange = function(value)
        self:playMoveSfx()
        self:showDifficulty(value)
      end
    }
  )
  self.difficultyMenuItem = ui.StepperMenuItem({title = "difficulty", stepper = self.difficultyStepper})

  self.menu = ui.Menu.createCenteredMenu({self.difficultyMenuItem}, nil, {
    layoutRules = {id = MENU_ID, floating = Layout.floatAt("centerCenter", MENU_OFFSET)}
  })
  self.menuSizing = self.menu.layoutRules.sizing
  self.uiRoot:addChild(self.menu)

  self.runRecords = ChallengeRunRecords({alignment = "top", layoutRules = {floating = RECORDS_FLOATING}})
  self.uiRoot:addChild(self.runRecords)

  self.discardWarning = ui.Label.createBody({
    text = "challenge_discard_run_warning", layoutRules = {floating = WARNING_FLOATING}
  })
  self.discardWarning:setVisibility(false)
  self.uiRoot:addChild(self.discardWarning)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)
  self:showDifficulty(self.difficultyStepper.value)
end

-- Shows the records of the difficulty and offers to continue its unfinished run if it has one
---@param difficulty integer
function ChallengeModeMenuScene:showDifficulty(difficulty)
  local run = self.save:getRun(difficulty)
  self.discardWarning:setVisibility(false)
  self.menu:setLayoutRule("sizing", self.menuSizing)
  self.runRecords:show(run, self.save:getBestContinues(difficulty), self.save:getBestTime(difficulty))

  ---@type MenuItem[]
  local menuItems = {self.difficultyMenuItem}
  if run then
    menuItems[#menuItems + 1] = ui.ButtonMenuItem({title = "challenge_continue", onClick = function()
      self:goToCharacterSelect(difficulty, run)
    end})
    menuItems[#menuItems + 1] = ui.ButtonMenuItem({title = "challenge_new_game", onClick = function()
      self:warnBeforeDiscarding(difficulty)
    end})
  else
    menuItems[#menuItems + 1] = ui.ButtonMenuItem({title = "challenge_new_game", onClick = function()
      self:goToCharacterSelect(difficulty)
    end})
  end
  menuItems[#menuItems + 1] = ui.ButtonMenuItem({title = "back", onClick = exitMenu})
  self.menu:setMenuItems(menuItems)
end

-- Asks the player to confirm that starting a new game throws away the difficulty's unfinished run
---@param difficulty integer
function ChallengeModeMenuScene:warnBeforeDiscarding(difficulty)
  self:playValidationSfx()
  self.discardWarning:setVisibility(true)
  -- as high as the answers, around the same middle, so the warning pins right above them
  self.menu:setLayoutRule("sizing", {vertical = Layout.FIT})
  self.menu:setMenuItems({
    ui.ButtonMenuItem({title = "challenge_discard_run_confirm", onClick = function()
      self.save:discardRun(difficulty)
      self:goToCharacterSelect(difficulty)
    end}),
    ui.ButtonMenuItem({title = "back", onClick = function()
      self:playCancelSfx()
      self:showDifficulty(difficulty)
    end}),
  })
  self.menu:setSelectedIndex(2)
end

function ChallengeModeMenuScene:updateSelf(dt)
  self.backgroundImg:play(self.animator)
end

function ChallengeModeMenuScene:draw()
  self.backgroundImg:draw()
  self.uiRoot:draw()
end

return ChallengeModeMenuScene
