local Scene = require("client.src.scenes.Scene")
local class = require("common.lib.class")
local ChallengeMode = require("client.src.ChallengeMode")
local ui = require("client.src.ui")
local CharacterSelectChallengeScene = require("client.src.scenes.CharacterSelectChallengeScene")
local ChallengeDifficultyCard = require("client.src.scenes.components.ChallengeDifficultyCard")
local MenuScene = require("client.src.scenes.MenuScene")
local InputSource = require("client.src.input.InputSource")

local WARNING_BACK_INDEX = 2
local LEVEL_NAMED_DIFFICULTY_COUNT = 4

-- Returns the localization key of the difficulty's name on its row and in the path: its level alone for one named with its
-- level, as the full name is too long for a row beside its stage and continues
---@param difficulty integer
---@return string
local function getRowTitle(difficulty)
  if difficulty <= LEVEL_NAMED_DIFFICULTY_COUNT then
    return "challenge_difficulty_short_" .. difficulty
  end
  return "challenge_difficulty_" .. difficulty
end

-- Picks a difficulty of Challenge Mode, each row marking whether it was beaten or has a run going and showing its unfinished
-- run's stage and continues, or else its best beaten run's continues. Opening one shows its records on a card over Continue and
-- New Game, on a menu scene it owns.
---@class ChallengeModeMenuScene : Scene
---@field save ChallengeModeSave
---@field page MenuPage
---@field menuRows MenuRows the difficulties
local ChallengeModeMenuScene = class(
  function(self, sceneParams)
    self:setMenuBackground()
    self.music = "inherit"
    self.save = sceneParams and sceneParams.save or GAME.challengeModeSave
    self:load(sceneParams)
  end,
  Scene
)

ChallengeModeMenuScene.name = "ChallengeModeMenuScene"

-- Starts the challenge of the difficulty, continuing run or starting a new one if run is nil, going on to its character select
-- in place of Challenge's menus, so back from it returns to where Challenge was opened, as does the end of the run
---@param difficulty integer
---@param run ChallengeRun?
function ChallengeModeMenuScene:goToCharacterSelect(difficulty, run)
  local stack = GAME.navigationStack
  local challengeMode = ChallengeMode.create(difficulty, self.save, run)
  GAME.battleRoom = challengeMode
  challengeMode.openedFromScene = stack.scenes[stack:findScene(self) - 1]
  stack:replaceFrom(self, CharacterSelectChallengeScene({battleRoom = challengeMode}))
end

---@return string
function ChallengeModeMenuScene:getTitle()
  return loc("menu_challenge")
end

-- Shows the difficulties again on coming back to them
function ChallengeModeMenuScene:refresh()
  self.menuRows:refresh()
end

-- Returns the badges of the difficulty's row: its unfinished run's stage and continues, else its best beaten run's continues, none
-- for a difficulty never played to the end
---@param difficulty integer
---@return MenuItemBadgeOptions[]
function ChallengeModeMenuScene:createStatBadges(difficulty)
  local run = self.save:getRun(difficulty)
  if run then
    return {
      {value = run.stageIndex .. "/" .. #run.stages, caption = loc("challenge_stage")},
      {value = tostring(run:getContinues()), caption = loc("challenge_continues")},
    }
  end
  if not self.save:getCompletedRuns(difficulty)[1] then
    return {}
  end
  return {{value = tostring(self.save:getBestContinues(difficulty)), caption = loc("challenge_continues")}}
end

-- Returns New Game for a difficulty with an unfinished run: a warning that it throws the run away, over Start New Game and Back,
-- Back selected first
---@param difficulty integer
---@return MenuScene
function ChallengeModeMenuScene:createDiscardWarningScene(difficulty)
  local card = ui.MenuCard({})
  card:addChild(ui.MenuCard.createDescription({text = "challenge_discard_run_warning"}))
  return MenuScene(self, {title = "challenge_new_game", card = card, rows = {
    {title = "challenge_discard_run_confirm", open = function()
      self.save:discardRun(difficulty)
      self:goToCharacterSelect(difficulty)
    end},
    {title = "back", backs = true, open = function()
      GAME.navigationStack:pop()
    end},
  }, onEnter = function(menuRows)
    menuRows.menu:setSelectedIndex(WARNING_BACK_INDEX)
  end})
end

-- Returns what a difficulty's row opens: its records on a card over continuing its unfinished run, if it has one, and a new
-- game, which asks first when it would throw a run away
---@param difficulty integer
---@return MenuScene
function ChallengeModeMenuScene:createDifficultyScene(difficulty)
  local run = self.save:getRun(difficulty)
  local card = ChallengeDifficultyCard({difficulty = difficulty, run = run, bestContinues = self.save:getBestContinues(difficulty),
                                        bestTime = self.save:getBestTime(difficulty)})
  local rows = {}
  if run then
    rows[1] = {title = "challenge_continue", open = function()
      self:goToCharacterSelect(difficulty, run)
    end}
    rows[2] = {title = "challenge_new_game", opens = function()
      return self:createDiscardWarningScene(difficulty)
    end}
  else
    rows[1] = {title = "challenge_new_game", open = function()
      self:goToCharacterSelect(difficulty)
    end}
  end
  return MenuScene(self, {title = getRowTitle(difficulty), card = card, rows = rows})
end

-- Returns the mark of the difficulty's row: complete once it was ever beaten, partial while a run of it is unfinished, none before
-- a run of it starts
---@param difficulty integer
---@return love.Texture?
function ChallengeModeMenuScene:getRowMark(difficulty)
  if self.save:getBestContinues(difficulty) ~= nil then
    return GAME.theme.images.complete
  elseif self.save:getRun(difficulty) then
    return GAME.theme.images.partial
  end
  return nil
end

function ChallengeModeMenuScene:load(sceneParams)
  local rows = {}
  for difficulty = 1, ChallengeMode.numDifficulties do
    rows[difficulty] = {title = getRowTitle(difficulty), iconImage = self:getRowMark(difficulty), keepsIconRoom = true,
                        badges = self:createStatBadges(difficulty), opens = function()
                          return self:createDifficultyScene(difficulty)
                        end}
  end
  self.menuRows = ui.MenuRows({rows = rows})
  local page = ui.MenuPage({content = self.menuRows, onBack = function()
    GAME.navigationStack:pop()
  end})
  self.menuRows.menu:setSelectedIndex(self.save:getLastDifficulty() or 1)
  self:showPage(page)
  self.uiRoot:focusChild(page, InputSource.anyPlayer)
end

return ChallengeModeMenuScene
