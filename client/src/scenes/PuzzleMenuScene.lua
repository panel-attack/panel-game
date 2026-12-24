local Scene = require("client.src.scenes.Scene")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")
local BattleRoom = require("client.src.BattleRoom")
local ui = require("client.src.ui")
local PuzzleLibrary = require("client.src.PuzzleLibrary")
local PuzzleSetIterator = require("client.src.PuzzleSetIterator")
local PuzzleGameScene = require("client.src.scenes.PuzzleGameScene")
local PuzzleEditorScene = require("client.src.scenes.PuzzleEditorScene")
local InputDeviceOverlay = require("client.src.scenes.components.InputDeviceOverlay")
local PuzzleCard = require("client.src.scenes.components.PuzzleCard")
local class = require("common.lib.class")
local util = require("common.lib.util")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local Stack = require("common.engine.Stack")
local InputSource = require("client.src.input.InputSource")
local MenuScene = require("client.src.scenes.MenuScene")

-- Picks puzzles to play: a menu for each puzzle set listing its sets and puzzles, with rows that play or train on the
-- whole set and one opening its Options, under a card showing the selected puzzle's board.
---@class PuzzleMenuScene : Scene
---@field page MenuPage
---@field menuRows MenuRows the root set's rows
---@field puzzleLibrary PuzzleLibrary
---@field battleRoom BattleRoom
---@field rootPuzzleSet PuzzleSet
---@field inputDeviceOverlay InputDeviceOverlay asks a player without a device for one, over whichever of its menus is shown
local PuzzleMenuScene = class(
  function (self, sceneParams)
    self:setMenuBackground()
    self.music = {"select_screen", "main"}
    self.puzzleLibrary = PuzzleLibrary(GAME.scores)
    self.battleRoom = sceneParams.battleRoom
    self.rootPuzzleSet = self.puzzleLibrary:getDefaultPuzzleSet()

    self:load(sceneParams)
  end,
  Scene
)

PuzzleMenuScene.name = "PuzzleMenuScene"

function PuzzleMenuScene:setupPuzzleSetForStartGame(puzzleSet, puzzleSetIterator)
  self.battleRoom.sceneParameters = {
    puzzleSet = puzzleSet,
    puzzleSetIterator = puzzleSetIterator
  }

  if PuzzleGameScene.setupNextPuzzle(self.battleRoom, puzzleSetIterator, puzzleSet, true) == nil then
    assert(false, "could not setup puzzle")
  end
end

-- Starts a puzzle session playing the puzzles puzzleSetIterator gives, unless a start is already waiting for the match to load
---@param puzzleSet PuzzleSet
---@param puzzleSetIterator PuzzleSetIterator a new iterator that has not given a puzzle yet
function PuzzleMenuScene:startGame(puzzleSet, puzzleSetIterator)
  assert(puzzleSetIterator)

  local player = self.battleRoom.players[1]
  -- the menu keeps taking input while the match loads, so a second press lands here before the first one's match starts
  if player.settings.wantsReady then
    return
  end
  assert(player.inputConfiguration, "Player must have an input configuration assigned before starting puzzle game")
  write_conf_file()

  self.battleRoom.stackSettingOverrides = {
    [player] = {
      style = GameModes.Styles.MODERN,
      level = config.puzzle_level,
      levelData = LevelPresets.getModern(config.puzzle_level),
    },
  }

  player.settings.lockCharacterAndStage = true

  -- Use the resolved stage for all matches in this session
  self.battleRoom.preferredStageId = player.settings.stageId

  -- Refresh to set characterId/stageId and emit signals for loading
  player:refreshCharacter()
  player:refreshStage()

  self.battleRoom:updateLoadingState()

  self:setupPuzzleSetForStartGame(puzzleSet, puzzleSetIterator)
  player:setWantsReady(true)
end

-- Leaves the menu, from whichever of its menus is shown, and the puzzle session; the back that does so plays its own sound
function PuzzleMenuScene:exit()
  self.battleRoom:shutdown()
  GAME.navigationStack:popFrom(self)
end

-- Shows the root set's rows again, made from the puzzles' statistics as they are, as after a game
function PuzzleMenuScene:refresh()
  self.menuRows:refresh()
end

---@return string
function PuzzleMenuScene:getTitle()
  return self.rootPuzzleSet.localizedSetName
end

function PuzzleMenuScene:load(sceneParams)
  self.menuRows = ui.MenuRows(self:createSetOptions(self.rootPuzzleSet, {}))
  local page = ui.MenuPage({content = self.menuRows, onBack = function()
    self:exit()
  end})
  self:showPage(page)
  self.uiRoot:focusChild(page, InputSource.anyPlayer)
  self:createInputDeviceOverlay()
end

function PuzzleMenuScene:createInputDeviceOverlay()
  self.inputDeviceOverlay = InputDeviceOverlay({
    players = self.battleRoom.players,
    onClose = function()
      self:onInputDeviceOverlayClosed()
    end,
    onCancel = function()
      self:exit()
    end
  })
  self.uiRoot:addChild(self.inputDeviceOverlay)
end

function PuzzleMenuScene:onInputDeviceOverlayClosed()
end

-- Asks a player without a device for one over the scene, which shows one of its menus, moving the question there first
---@param scene Scene
function PuzzleMenuScene:askForMissingDevicesOver(scene)
  if self.inputDeviceOverlay.parent ~= scene.uiRoot then
    self.inputDeviceOverlay:detach()
    scene.uiRoot:addChild(self.inputDeviceOverlay)
  end
  self.inputDeviceOverlay:openInputDeviceOverlayIfNeeded()
end

---@param ownedScene Scene
---@param dt number
function PuzzleMenuScene:updateOwnedScene(ownedScene, dt)
  self:askForMissingDevicesOver(ownedScene)
end

-- Returns the menu of the set at the indices, its card showing what its selected row plays, its rows made from the puzzles'
-- statistics each time they are shown
---@param puzzleSet PuzzleSet
---@param puzzleSetIndices integer[]
---@return MenuSceneOptions
function PuzzleMenuScene:createSetOptions(puzzleSet, puzzleSetIndices)
  local card = PuzzleCard({})
  return {title = puzzleSet.localizedSetName, translate = false, card = card, rows = function()
    self.puzzleLibrary:addStatisticsToPuzzleSet(self.rootPuzzleSet)
    return self:createRows(puzzleSet, puzzleSetIndices, card)
  end}
end

-- Returns the rows of the set at the indices: below the top a row playing the whole set first, then its sets and its puzzles,
-- and below the top a row training on it when it has puzzles to train on and the row opening the options last
---@param puzzleSet PuzzleSet
---@param puzzleSetIndices integer[]
---@param card PuzzleCard the card of the set's menu, which the rows show what they play on
---@return MenuRow[]
function PuzzleMenuScene:createRows(puzzleSet, puzzleSetIndices, card)
  local rows = {}
  local atRoot = #puzzleSetIndices == 0
  if not atRoot then
    rows[#rows + 1] = self:createPlayRow(puzzleSet, puzzleSetIndices, nil, card)
  end

  for index, childSet in ipairs(puzzleSet.puzzleSets) do
    local childIndices = deepcpy(puzzleSetIndices)
    childIndices[#childIndices + 1] = index
    rows[#rows + 1] = self:createSetRow(childSet, childIndices, card)
  end

  for index in ipairs(puzzleSet.puzzles) do
    rows[#rows + 1] = self:createPlayRow(puzzleSet, puzzleSetIndices, index, card)
  end

  if not atRoot then
    rows[#rows + 1] = self:createTrainingRow(puzzleSetIndices, card)
    rows[#rows + 1] = self:createOptionsRow(puzzleSet, puzzleSetIndices, card)
  end
  return rows
end

-- Shows the first puzzle the iterator plays on the card, under the title and description
---@param card PuzzleCard
---@param puzzleSetIterator PuzzleSetIterator a new iterator that has not given a puzzle yet
---@param title string already translated
---@param description string? already translated
---@param onEdit fun()? opens the puzzle in the editor, for a single puzzle
function PuzzleMenuScene:showOnCard(card, puzzleSetIterator, title, description, onEdit)
  local stack = nil
  local firstIndices = puzzleSetIterator:nextPuzzle()
  if firstIndices then
    local puzzle = PuzzleSetIterator.getPuzzleFromIndices(self.rootPuzzleSet, firstIndices)
    if puzzle then
      stack = self:getDisplayStack(puzzle)
    end
  end
  card:show(stack, title, description, onEdit)
end

-- Shows the set at the indices on the card: its first puzzle's board, its name and its description
---@param card PuzzleCard
---@param puzzleSet PuzzleSet
---@param puzzleSetIndices integer[]
function PuzzleMenuScene:showSetOnCard(card, puzzleSet, puzzleSetIndices)
  self:showOnCard(card, PuzzleSetIterator.makePuzzleSetIterator(self.rootPuzzleSet, puzzleSetIndices), puzzleSet.localizedSetName,
                  puzzleSet.localizedDescription)
end

-- Returns the row opening the menu of the level and random colors settings, which shows the set it is in on the card, as
-- does the menu's own card
---@param puzzleSet PuzzleSet the set the row is in
---@param puzzleSetIndices integer[] the path to that set
---@param card PuzzleCard the card of the set's menu
---@return MenuRow
function PuzzleMenuScene:createOptionsRow(puzzleSet, puzzleSetIndices, card)
  local title = loc("mm_options")
  return {title = title, keepsIconRoom = true,
    onSelect = function()
      self:showSetOnCard(card, puzzleSet, puzzleSetIndices)
    end,
    opens = function()
      local optionsCard = PuzzleCard({})
      return MenuScene(self, {title = title, translate = false, card = optionsCard, rows = {
        self:createLevelRow(puzzleSet, puzzleSetIndices, optionsCard),
        self:createRandomColorsRow(puzzleSet, puzzleSetIndices, optionsCard),
      }})
    end}
end

-- Returns the row picking the level the puzzles are played at, which shows the set it is in on the card
---@param puzzleSet PuzzleSet the set the row is in
---@param puzzleSetIndices integer[] the path to that set
---@param card PuzzleCard the card of the options' menu
---@return MenuRow
function PuzzleMenuScene:createLevelRow(puzzleSet, puzzleSetIndices, card)
  local most = #GAME.theme.images.IMG_levels
  local row = ui.SettingRows.createSliderRow("level", {min = 1, max = most, tickAmount = 1}, function()
    return util.bound(1, config.puzzle_level, most)
  end, function(level)
    config.puzzle_level = level
  end)
  row.translate = true
  row.onSelect = function()
    self:showSetOnCard(card, puzzleSet, puzzleSetIndices)
  end
  return row
end

-- Returns the row turning random panel colors on and off, which shows the set it is in on the card
---@param puzzleSet PuzzleSet the set the row is in
---@param puzzleSetIndices integer[] the path to that set
---@param card PuzzleCard the card of the options' menu
---@return MenuRow
function PuzzleMenuScene:createRandomColorsRow(puzzleSet, puzzleSetIndices, card)
  local row = ui.SettingRows.createConfigSwitchRow("randomColors", "puzzle_randomColors")
  row.translate = true
  row.onSelect = function()
    self:showSetOnCard(card, puzzleSet, puzzleSetIndices)
  end
  return row
end

-- Returns the row playing the set at the indices from its puzzle at the index, or the whole set without an index, with the
-- complete check left of its title when the puzzle was beaten and the hint mark right of it when it has a hint
---@param puzzleSet PuzzleSet
---@param puzzleSetIndices integer[]
---@param index integer?
---@param card PuzzleCard the card of the menu the row is in
---@return MenuRow
function PuzzleMenuScene:createPlayRow(puzzleSet, puzzleSetIndices, index, card)
  local puzzle = index and puzzleSet.puzzles[index]
  assert(PuzzleSetIterator.makePuzzleSetIterator(self.rootPuzzleSet, puzzleSetIndices, index):totalPuzzleCount() > 0)

  local marks = {}
  if puzzle and puzzle.solution then
    marks[#marks + 1] = GAME.theme.images.hint
  end

  local title = loc("start")
  if index then
    title = loc("rp_browser_info_puzzle") .. " " .. index
  end
  local iconImage = nil
  if puzzle and puzzle.puzzleEverBeaten then
    iconImage = GAME.theme.images.complete
  end
  return {title = title, marks = marks, keepsIconRoom = true,
    iconImage = iconImage,
    onSelect = function()
      if not puzzle or not index then
        self:showSetOnCard(card, puzzleSet, puzzleSetIndices)
        return
      end
      self:showOnCard(card, PuzzleSetIterator.makePuzzleSetIterator(self.rootPuzzleSet, puzzleSetIndices, index), title,
                      puzzle.helpDescription, function()
        self:openPuzzleEditor(puzzleSet, index, puzzleSetIndices)
      end)
    end,
    open = function()
      self:startGame(self.rootPuzzleSet, PuzzleSetIterator.makePuzzleSetIterator(self.rootPuzzleSet, puzzleSetIndices, index))
    end}
end

-- Returns the row opening the set at the indices, with the complete or partial check left of its title when it was fully or partly
-- beaten
---@param puzzleSet PuzzleSet
---@param puzzleSetIndices integer[]
---@param card PuzzleCard the card of the menu the row is in
---@return MenuRow
function PuzzleMenuScene:createSetRow(puzzleSet, puzzleSetIndices, card)
  local check
  if puzzleSet:isCompleted() then
    check = GAME.theme.images.complete
  elseif puzzleSet:isPartiallyCompleted() then
    check = GAME.theme.images.partial
  end

  return {title = puzzleSet.localizedSetName, iconImage = check, keepsIconRoom = true,
    onSelect = function()
      self:showSetOnCard(card, puzzleSet, puzzleSetIndices)
    end,
    opens = function()
      return MenuScene(self, self:createSetOptions(puzzleSet, puzzleSetIndices))
    end}
end

-- Returns the row training on the set's puzzles, the ones the player finds difficult most, its badge showing how many it picks
-- from, or nil when it has none to train on
---@param puzzleSetIndices integer[]
---@param card PuzzleCard the card of the menu the row is in
---@return MenuRow?
function PuzzleMenuScene:createTrainingRow(puzzleSetIndices, card)
  local function makeIterator()
    return PuzzleSetIterator.makeTrainingOrderIterator(self.rootPuzzleSet, puzzleSetIndices, self.puzzleLibrary)
  end
  local puzzleCount = makeIterator():totalPuzzleCount()
  if puzzleCount == 0 then
    return nil
  end

  local title = loc("puzzle_training")
  return {title = title, badge = tostring(puzzleCount), keepsIconRoom = true,
    onSelect = function()
      self:showOnCard(card, makeIterator(), title, loc("puzzle_training_description", puzzleCount))
    end,
    open = function()
      self:startGame(self.rootPuzzleSet, makeIterator())
    end}
end

-- Opens the puzzle in the puzzle editor, which saves it to the file of the first set on the path that has one
---@param puzzleSet PuzzleSet the set holding the puzzle
---@param index integer the puzzle's index in the set
---@param puzzleSetIndices integer[] the path to the set from the root set
function PuzzleMenuScene:openPuzzleEditor(puzzleSet, index, puzzleSetIndices)
  local puzzle = puzzleSet.puzzles[index]
  local gameMode = puzzle:toGameMode()
  local tempBattleRoom = BattleRoom.createLocalFromGameMode(gameMode)
  if not tempBattleRoom then
    logger.warn("Failed to create BattleRoom for puzzle editor")
    return
  end
  tempBattleRoom.panelSource = puzzle:toPanelSource(false)

  if not tempBattleRoom.players[1].inputConfiguration then
    local player = tempBattleRoom.players[1]
    assert(player)
    player:setInputMethod("controller")
    player:restrictInputs(GAME.input.inputConfigurations[1])
  end

  local match = tempBattleRoom:createMatch()

  -- Start the match to position stacks properly
  match:start()

  local sourceRootPuzzleSet = self.rootPuzzleSet
  local adjustedPath = {}

  for i, pathIndex in ipairs(puzzleSetIndices) do
    if sourceRootPuzzleSet.puzzleSets[pathIndex] and sourceRootPuzzleSet.puzzleSets[pathIndex].fileSource then
      sourceRootPuzzleSet = sourceRootPuzzleSet.puzzleSets[pathIndex]
      for j = i + 1, #puzzleSetIndices do
        adjustedPath[#adjustedPath + 1] = puzzleSetIndices[j]
      end
      break
    else
      sourceRootPuzzleSet = sourceRootPuzzleSet.puzzleSets[pathIndex]
    end
  end

  local editor = PuzzleEditorScene({
    match = match,
    puzzleSet = puzzleSet,
    puzzleIndex = index,
    rootPuzzleSet = sourceRootPuzzleSet,
    puzzleSetPath = adjustedPath
  })
  editor:load()
  GAME.navigationStack:push(editor)
end

function PuzzleMenuScene:updateSelf(dt)
  self:askForMissingDevicesOver(self)
end

---@param puzzle Puzzle
function PuzzleMenuScene:getDisplayStack(puzzle)
  local gameMode = puzzle:toGameMode()
  local args = {
    which = 1,
    levelData = LevelPresets.getModern(config.puzzle_level),
    is_local = false,
    stackOverConditions = gameMode.matchRules.stackOverConditions,
    stackWinConditions = gameMode.matchRules.stackWinConditions,
    panelSource = puzzle:toPanelSource(),
    inputMethod = "controller",
    stackSetupModifications = gameMode.matchRules.stackSetupModifications or {},
    engineVersion = consts.ENGINE_VERSION,
  }
  local engineStack = Stack(args)

  local playerStack = GAME.localPlayer:createClientStack(engineStack, GAME.localPlayer:getStackSettings())
  playerStack:moveForRenderIndex(1)
  engineStack:starting_state()

  return playerStack
end

return PuzzleMenuScene