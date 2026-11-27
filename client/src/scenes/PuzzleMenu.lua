local Scene = require("client.src.scenes.Scene")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")
local BattleRoom = require("client.src.BattleRoom")
local ui = require("client.src.ui")
local BattleRoom = require("client.src.BattleRoom")
local PuzzleLibrary = require("client.src.PuzzleLibrary")
local PuzzleSetIterator = require("client.src.PuzzleSetIterator")
local PuzzleHierarchyDisplay = require("client.src.graphics.PuzzleHierarchyDisplay")
local PuzzleGame = require("client.src.scenes.PuzzleGame")
local PuzzleEditorScene = require("client.src.scenes.PuzzleEditorScene")
local InputDeviceOverlay = require("client.src.scenes.components.InputDeviceOverlay")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local LevelPresets      = require("common.data.LevelPresets")
local Stack = require("common.engine.Stack")
local InputSource = require("client.src.input.InputSource")
local Layout = require("client.src.ui.Layout")

-- a menu button's label sits 8 from the button's left
local LEFT_LABEL_PADDING = {left = 8, right = ui.Button.WIDTH_PADDING, top = ui.Button.HEIGHT_PADDING, bottom = ui.Button.HEIGHT_PADDING}
local LEFT_LABEL_ALIGNMENT = {x = "left", y = "center"}

-- Puts a menu button's label 8 from the button's left instead of centering it
---@param textButton TextButton
local function alignLabelLeft(textButton)
  textButton:setLayoutRule("padding", LEFT_LABEL_PADDING)
  textButton:setLayoutRule("childAlignment", LEFT_LABEL_ALIGNMENT)
end

-- Scene for the puzzle selection menu
---@class PuzzleMenu : Scene
---@field menu Menu
---@field puzzleLibrary PuzzleLibrary
---@field levelSlider LevelSlider
---@field randomColorButtons ButtonGroup
---@field battleRoom BattleRoom
---@field rootPuzzleSet table
---@field currentPuzzleSetIndices table<integer, integer> integer index into sub puzzle sets
---@field selectedIndexStack table<integer, integer> stores selected menu index for each navigation level
---@field puzzlePreviewStack StackElement
---@field puzzleDescriptionLabel Label
---@field inputDeviceOverlay InputDeviceOverlay
---@field menuButtonWidth number the least width of the menu's buttons, the level slider item's
local PuzzleMenu = class(
  function (self, sceneParams)
    self.music = "select_screen"
    self.fallbackMusic = "main"
    -- set in load
    self.levelSlider = nil
    self.randomColorButtons = nil
    self.menu = nil
    self.puzzleLibrary = PuzzleLibrary(GAME.scores)
    self.puzzlePreviewStack = nil
    self.puzzleDescriptionLabel = nil
    self.battleRoom = sceneParams.battleRoom
    self.rootPuzzleSet = nil
    self.currentPuzzleSetIndices = {}
    self.selectedIndexStack = {}

    self:load(sceneParams)
  end,
  Scene
)

PuzzleMenu.name = "PuzzleMenu"

local BUTTON_WIDTH = 60
local BUTTON_HEIGHT = 25

function PuzzleMenu:setupPuzzleSetForStartGame(puzzleSet, puzzleSetIterator)

  if (self.levelSlider and config.puzzle_level ~= self.levelSlider.value) or 
     (self.randomColorsButtons and config.puzzle_randomColors ~= self.randomColorsButtons.value) then
    logger.debug("saving settings...")
    write_conf_file()
  end

  -- Set scene parameters for the puzzle game
  self.battleRoom.sceneParameters = {
    puzzleSet = puzzleSet,
    puzzleSetIterator = puzzleSetIterator
  }

  if PuzzleGame.setupNextPuzzle(self.battleRoom, puzzleSetIterator, puzzleSet, true) == nil then
    assert(false, "could not setup puzzle")
  end
end

-- Starts a puzzle session playing the puzzles puzzleSetIterator gives, unless a start is already waiting for the match to load
---@param puzzleSet PuzzleSet
---@param puzzleSetIterator PuzzleSetIterator a new iterator that has not given a puzzle yet
function PuzzleMenu:startGame(puzzleSet, puzzleSetIterator)
  assert(puzzleSetIterator)

  local player = self.battleRoom.players[1]
  -- the menu keeps taking input while the match loads, so a second press lands here before the first one's match starts
  if player.settings.wantsReady then
    return
  end
  assert(player.inputConfiguration, "Player must have an input configuration assigned before starting puzzle game")

  GAME.localPlayer:setLevel(config.puzzle_level)
  GAME.localPlayer:setLevelData(LevelPresets.getModern(config.puzzle_level))

  -- Lock character and stage for the entire puzzle session
  -- This prevents them from changing between puzzles
  player.settings.lockCharacterAndStage = true

  -- Use the resolved stage for all matches in this session
  self.battleRoom.preferredStageId = player.settings.stageId

  -- Refresh to set characterId/stageId and emit signals for loading
  player:refreshCharacter()
  player:refreshStage()

  -- Update loading state to ensure BattleRoom knows assets need to load
  self.battleRoom:updateLoadingState()

  self:setupPuzzleSetForStartGame(puzzleSet, puzzleSetIterator)
  player:setWantsReady(true)
  self:playValidationSfx()
end

function PuzzleMenu:exit()
  self:playValidationSfx()
  self.battleRoom:shutdown()
  GAME.navigationStack:pop()
end


function PuzzleMenu:refresh()
  -- Preserve current selected index when refreshing from puzzle game
  local currentSelectedIndex = nil
  if self.menu then
    currentSelectedIndex = self.menu.selectedIndex
  end
  
  self:updateCurrentPuzzleSet()
  -- Reload puzzle statistics to show updated completion status
  if self.rootPuzzleSet then
    self.puzzleLibrary:addStatisticsToPuzzleSet(self.rootPuzzleSet)
  end
  self:refreshMenu()
  
  -- Restore the selected index after menu refresh
  if self.menu and currentSelectedIndex and currentSelectedIndex <= #self.menu.menuItems then
    self.menu:setSelectedIndex(currentSelectedIndex)
  end
end

function PuzzleMenu:load(sceneParams)
  self:updateCurrentPuzzleSet()

  local tickLength = 16
  self.levelSlider = ui.LevelSlider({
      tickLength = tickLength,
      value = config.puzzle_level or 5,
      onValueChange = function(s)
        self:playMoveSfx()
        config.puzzle_level = s.value
      end
    })

  self.randomColorsButtons = ui.ButtonGroup(
    {
      buttons = {
        ui.TextButton({label = ui.Label({text = "op_off"}), layoutRules = {sizing = Layout.fixedSize(BUTTON_WIDTH, BUTTON_HEIGHT)}}),
        ui.TextButton({label = ui.Label({text = "op_on"}), layoutRules = {sizing = Layout.fixedSize(BUTTON_WIDTH, BUTTON_HEIGHT)}}),
      },
      values = {false, true},
      selectedIndex = config.puzzle_randomColors and 2 or 1,
      onChange = function(group, value)
        self:playMoveSfx()
        config.puzzle_randomColors = value
      end
    }
  )

  self.puzzlePreviewStack = ui.StackElement({scale=2})

  self.puzzleDescriptionLabel = ui.Label({text = "", fontSize = 20, translate = false,
      paddingTop = 8, paddingBottom = 8, paddingLeft = 16, paddingRight = 16, layoutRules = {sizing = Layout.fixedSize(400, 100)}})
  self.puzzleDescriptionLabel:setFillColors(.2, .2, .2, .8)
  self.puzzleDescriptionLabel:setStrokeColors(1, 1, 1, 1)
  self.puzzleDescriptionLabel:setWrap(400, "left")

  -- Edit puzzle button (initially nil, created when needed)
  self.editPuzzleButton = nil

  -- Create PuzzleHierarchyDisplay for navigation
  self.puzzleHierarchyDisplay = PuzzleHierarchyDisplay({
    puzzleSet = self.rootPuzzleSet,
    puzzleSetIndices = self.currentPuzzleSetIndices,
    layoutRules = {floating = Layout.floatAt("centerTop", 0, 56)}
  })

  self:loadMenu()

  self.previewStackPanel = ui.StackPanel(
    {
      alignment = "top",
      -- ideally the width is determined by children
      layoutRules = {sizing = {horizontal = Layout.fixed(400)}, childAlignment = {x = "center"}},
    }
  )

  self.previewStackPanel:addElement(self.puzzlePreviewStack)

  local verticalSpacer = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(1, 10)}})
  self.previewStackPanel:addElement(verticalSpacer)

  self.previewStackPanel:addElement(self.puzzleDescriptionLabel)

  self.containerStackPanel = ui.StackPanel(
    {
      alignment = "left",
      layoutRules = {
        sizing = {vertical = Layout.fixed(themes[config.theme].main_menu_max_height)},
        childAlignment = {y = "center"},
        floating = Layout.floatAt("centerCenter")
      },
    }
  )

  self.containerStackPanel:addElement(self.menu)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)

  local horizontalSpacer = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(20, 1)}})
  self.containerStackPanel:addElement(horizontalSpacer)

  self.containerStackPanel:addElement(self.previewStackPanel)

  self.uiRoot:addChild(self.containerStackPanel)
  self.uiRoot:addChild(self.puzzleHierarchyDisplay)

  self:createInputDeviceOverlay()
end

function PuzzleMenu:createInputDeviceOverlay()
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

function PuzzleMenu:onInputDeviceOverlayClosed()
  -- Input device overlay closed, all assignments should be done
end

function PuzzleMenu:refreshMenu()

  if self.menu then
    self.containerStackPanel:remove(self.menu)
    self.menu = nil
  end

  self:loadMenu()
  self.containerStackPanel:insertElementAtIndex(self.menu, 1)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)
end

function PuzzleMenu:loadMenu()

  local menuOptions = {}

  self.levelSliderMenuItem = ui.MenuItem.createSliderMenuItem("level", nil, nil, self.levelSlider)
  -- every button is at least as wide as the level slider's item, measured by laying the item out on its own
  self.levelSliderMenuItem:layOut()
  self.menuButtonWidth = self.levelSliderMenuItem.layoutRect.width

  if self:currentlyAtRootLevel() == false then
    menuOptions[#menuOptions+1] = self.levelSliderMenuItem
    menuOptions[#menuOptions+1] = ui.MenuItem.createToggleButtonGroupMenuItem("randomColors", nil, nil, self.randomColorsButtons)
    for index, value in ipairs(menuOptions) do
      value.onSelectedFunction = self:clearPreviewFunction()
    end
  end

  if self:currentlyAtRootLevel() == false then
    menuOptions[#menuOptions + 1] = self:menuItemToPlayPuzzleSet(self.rootPuzzleSet, self.currentPuzzleSetIndices, nil)
  end

  local currentPuzzleSet = self.rootPuzzleSet:getPuzzleSetFromIndices(self.currentPuzzleSetIndices)

  for index, currentPuzzleSet in ipairs(currentPuzzleSet.puzzleSets) do
    local nextIndices = deepcpy(self.currentPuzzleSetIndices)
    nextIndices[#nextIndices+1] = index
    menuOptions[#menuOptions + 1] = self:menuItemToViewPuzzleSet(self.rootPuzzleSet, nextIndices, index)
  end

  for index, currentPuzzle in ipairs(currentPuzzleSet.puzzles) do
    menuOptions[#menuOptions + 1] = self:menuItemToPlayPuzzleSet(self.rootPuzzleSet, self.currentPuzzleSetIndices, index)
  end

  if self:currentlyAtRootLevel() == false then
    local menuItem = self:menuItemToTrainWithIterator(self.currentPuzzleSetIndices)
    if menuItem then
      menuOptions[#menuOptions + 1] = menuItem
    end
  end

  -- Create the back button with left-aligned text
  local backTextButton = ui.TextButton({
    label = ui.Label({
      text = "back",
      translate = true,
    }),
    onClick = function()
      self:playCancelSfx()
      if self:currentlyAtRootLevel() then
        self:exit()
      else
        table.remove(self.currentPuzzleSetIndices)
        -- Restore the previous selected index when going back
        local previousSelectedIndex = table.remove(self.selectedIndexStack) or 1
        self:updateCurrentPuzzleSet()
        self:refreshMenu()
        -- Set the selected index after the menu is refreshed
        if self.menu and previousSelectedIndex <= #self.menu.menuItems then
          self.menu:setSelectedIndex(previousSelectedIndex)
        end
      end
    end,
    layoutRules = {sizing = {horizontal = Layout.fixed(self.menuButtonWidth)}}
  })
  
  alignLabelLeft(backTextButton)

  local backMenuItem = ui.MenuItem.createMenuItem(backTextButton)
  backMenuItem.textButton = backTextButton
  backMenuItem.onSelectedFunction = self:clearPreviewFunction()
  menuOptions[#menuOptions + 1] = backMenuItem

  self.menu = ui.Menu({
    menuItems = menuOptions,
    layoutRules = {sizing = {vertical = Layout.fixed(themes[config.theme].main_menu_max_height)}}
  })
end

function PuzzleMenu:currentlyAtRootLevel()
  return #self.currentPuzzleSetIndices == 0
end

function PuzzleMenu:setPuzzleDescription(puzzleDescription)
  if puzzleDescription and puzzleDescription ~= "" then
    self.puzzleDescriptionLabel:setText(puzzleDescription, nil, false)
    self.puzzleDescriptionLabel:setVisibility(true)
  else
    self.puzzleDescriptionLabel:setText("", nil, false)
    self.puzzleDescriptionLabel:setVisibility(false)
  end
end

function PuzzleMenu:removeEditButton()
  if self.editPuzzleButton then
    self.editPuzzleButton:detach()
    self.editPuzzleButton = nil
  end
end

function PuzzleMenu:clearPreviewFunction()
  return function ()
    self.puzzlePreviewStack:setStack(nil)
    self:setPuzzleDescription(nil)
    self:removeEditButton()
  end
end

function PuzzleMenu:updatePuzzlePreviewStackForPuzzle(puzzle)
  local stack = self:getDisplayStack(puzzle)
  self.puzzlePreviewStack:setStack(stack)
end

---Creates a preview function for a puzzle set that updates the preview stack and description
---@param puzzleSet PuzzleSet The root puzzle set to navigate from
---@param puzzleSetIndices table Array of indices to navigate to the target puzzle set
---@param index number|nil The specific puzzle index within the target set (nil to start from first puzzle)
---@param isIndividualPuzzle boolean Whether this is for an individual puzzle (true) or puzzle set (false)
---@return function The preview function to be called when the menu item is selected
function PuzzleMenu:previewFunctionForPuzzleSet(puzzleSet, puzzleSetIndices, index, isIndividualPuzzle)
  local currentPuzzleSet = self.rootPuzzleSet:getPuzzleSetFromIndices(puzzleSetIndices)
  assert(currentPuzzleSet)
  return function ()
    local puzzleSetIterator = PuzzleSetIterator.makePuzzleSetIterator(puzzleSet, puzzleSetIndices, index)
    local firstIndices = puzzleSetIterator:nextPuzzle()
    if firstIndices then
      local puzzle = PuzzleSetIterator.getPuzzleFromIndices(self.rootPuzzleSet, firstIndices)
      if puzzle then
        self:updatePuzzlePreviewStackForPuzzle(puzzle)
      end
    end
    -- For individual puzzles, check if the puzzle itself has a description
    -- For puzzle sets, use the set's description
    if isIndividualPuzzle and index and currentPuzzleSet.puzzles and currentPuzzleSet.puzzles[index] then
      local puzzle = currentPuzzleSet.puzzles[index]
      self:setPuzzleDescription(puzzle.helpDescription)
    else
      self:setPuzzleDescription(currentPuzzleSet.localizedDescription)
    end
    
    -- Create edit button for individual puzzles only
    if isIndividualPuzzle and index and currentPuzzleSet.puzzles and currentPuzzleSet.puzzles[index] then
      self:createEditPuzzleButton(currentPuzzleSet, index)
    else
      self:removeEditButton()
    end
  end
end

function PuzzleMenu:createEditPuzzleButton(puzzleSet, index)
  self:removeEditButton()
  
  -- Create clickable image button for edit
  local editImage = themes[config.theme].images.edit
  assert(editImage, "Edit icon must be loaded in theme")
  
  -- Position it in the right corner of the preview stack
  self.editPuzzleButton = ui.ImageButton({
    image = editImage,
    layoutRules = {
      sizing = Layout.fixedSize(40, 40),
      floating = Layout.floatAt("centerCenter", 256, -236)
    },
    backgroundColor = {0, 0, 0, 0},
    outlineColor = {0, 0, 0, 0},
    onClick = function()
      self:openPuzzleEditor(puzzleSet, index)
      self:playValidationSfx()
    end
  })
  
  -- Add edit button directly to the UI root
  self.uiRoot:addChild(self.editPuzzleButton)
end

function PuzzleMenu:openPuzzleEditor(puzzleSet, index)
  -- Create a match for the editor like BattleRoom does
  local puzzle = puzzleSet.puzzles[index]
  local gameMode = puzzle:toGameMode()
  local tempBattleRoom = BattleRoom.createLocalFromGameMode(gameMode)
  tempBattleRoom.panelSource = puzzleSet.puzzles[index]:toPanelSource(false)
  if not tempBattleRoom then
    logger.warn("Failed to create BattleRoom for puzzle editor")
    return
  end
  
  if not tempBattleRoom.players[1].inputConfiguration then
    local player = tempBattleRoom.players[1]
    assert(player)
    player:setInputMethod("controller")
    player:restrictInputs(GAME.input.inputConfigurations[1])
  end
  
  local match = tempBattleRoom:createMatch()
  
  -- Start the match to position stacks properly
  match:start()
  
  -- Find the puzzle set with fileSource and adjust the path
  local sourceRootPuzzleSet = self.rootPuzzleSet
  local adjustedPath = {}
  
  -- Walk down the hierarchy to find the first puzzle set with a fileSource
  for i, pathIndex in ipairs(self.currentPuzzleSetIndices) do
    if sourceRootPuzzleSet.puzzleSets[pathIndex] and sourceRootPuzzleSet.puzzleSets[pathIndex].fileSource then
      sourceRootPuzzleSet = sourceRootPuzzleSet.puzzleSets[pathIndex]
      -- Copy the remaining path after this point
      for j = i + 1, #self.currentPuzzleSetIndices do
        adjustedPath[#adjustedPath + 1] = self.currentPuzzleSetIndices[j]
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

function PuzzleMenu:menuItemToPlayPuzzleSet(puzzleSet, puzzleSetIndices, index)
  assert(puzzleSet)
  assert(puzzleSetIndices)
  local textString = loc("start")
  if index then
    textString = loc("rp_browser_info_puzzle") .. " " .. index
  end
  
  local puzzle = nil
  if index then
    local nextIndices = deepcpy(puzzleSetIndices)
    nextIndices[#nextIndices+1] = index
    puzzle = PuzzleSetIterator.getPuzzleFromIndices(puzzleSet, nextIndices)
    assert(puzzle)
  end
  
  assert(PuzzleSetIterator.makePuzzleSetIterator(puzzleSet, puzzleSetIndices, index):totalPuzzleCount() > 0)

  -- Create the main text button
  local textButton = ui.TextButton({
    label = ui.Label({
      text = textString,
      translate = false,
    }),
    onClick = function()
      self:startGame(puzzleSet, PuzzleSetIterator.makePuzzleSetIterator(puzzleSet, puzzleSetIndices, index))
    end,
    layoutRules = {sizing = {horizontal = Layout.fixed(self.menuButtonWidth)}}
  })
  
  alignLabelLeft(textButton)

  -- If puzzle has been beaten, overlay completion icon on the right side (to the left of hint)
  if puzzle and puzzle.puzzleEverBeaten then
    local completeImage = themes[config.theme].images.complete
    assert(completeImage, "Complete icon must be loaded in theme")
    
    -- Position completion icon based on whether there's also a hint icon
    local xOffset = puzzle and puzzle.solution and -32 or -8 -- Further left if there's also a hint icon
    
    local completeImageContainer = ui.ImageContainer({
      image = completeImage,
      layoutRules = {sizing = Layout.fixedSize(16, 16), floating = Layout.floatAt("rightCenter", xOffset)}
    })
    
    textButton:addChild(completeImageContainer)
  end

  -- If puzzle has a solution, overlay hint image on the right side of the button
  if puzzle and puzzle.solution then
    local hintImage = themes[config.theme].images.hint
    assert(hintImage, "Hint icon must be loaded in theme")
    
    local hintImageContainer = ui.ImageContainer({
      image = hintImage,
      layoutRules = {sizing = Layout.fixedSize(16, 16), floating = Layout.floatAt("rightCenter", -8)} -- 8 pixels from right edge
    })
    
    textButton:addChild(hintImageContainer)
  end

  local result = ui.MenuItem.createMenuItem(textButton)
  
  result.textButton = textButton
  result.onSelectedFunction = self:previewFunctionForPuzzleSet(puzzleSet, puzzleSetIndices, index, index ~= nil)

  return result
end

function PuzzleMenu:menuItemToViewPuzzleSet(puzzleSet, puzzleSetIndices, index)
  local currentPuzzleSet = self.rootPuzzleSet:getPuzzleSetFromIndices(puzzleSetIndices)
  
  -- Create the main text button
  local textButton = ui.TextButton({
    label = ui.Label({
      text = currentPuzzleSet.localizedSetName,
      translate = false,
    }),
    onClick = function() 
      self:playValidationSfx()
      -- Save current selected index before navigating
      if self.menu and self.menu.selectedIndex <= #self.menu.menuItems then
        self.selectedIndexStack[#self.selectedIndexStack+1] = self.menu.selectedIndex
      end
      self.currentPuzzleSetIndices[#self.currentPuzzleSetIndices+1] = index
      self:updateCurrentPuzzleSet()
      self:refreshMenu()
    end,
    layoutRules = {sizing = {horizontal = Layout.fixed(self.menuButtonWidth)}}
  })
  
  alignLabelLeft(textButton)

  -- If puzzle set is fully completed, overlay completion icon on the right side
  if currentPuzzleSet:isCompleted() then
    local completeImage = themes[config.theme].images.complete
    assert(completeImage, "Complete icon must be loaded in theme")
    
    local completeImageContainer = ui.ImageContainer({
      image = completeImage,
      layoutRules = {sizing = Layout.fixedSize(16, 16), floating = Layout.floatAt("rightCenter", -8)} -- 8 pixels from right edge
    })
    
    textButton:addChild(completeImageContainer)
  elseif currentPuzzleSet:isPartiallyCompleted() then
    local partialImage = themes[config.theme].images.partial
    assert(partialImage, "Partial icon must be loaded in theme")
    
    local partialImageContainer = ui.ImageContainer({
      image = partialImage,
      layoutRules = {sizing = Layout.fixedSize(16, 16), floating = Layout.floatAt("rightCenter", -8)} -- 8 pixels from right edge
    })
    
    textButton:addChild(partialImageContainer)
  end

  local result = ui.MenuItem.createMenuItem(textButton)
  result.textButton = textButton
  result.onSelectedFunction = self:previewFunctionForPuzzleSet(puzzleSet, puzzleSetIndices, nil, false)

  return result
end

function PuzzleMenu:menuItemToTrainWithIterator(puzzleSetIndices)
  local puzzleCount = PuzzleSetIterator.makeTrainingOrderIterator(self.rootPuzzleSet, puzzleSetIndices, self.puzzleLibrary):totalPuzzleCount()
  
  if puzzleCount == 0 then
    return nil
  end

  local trainingSetName = loc("puzzle_training") .. " " .. puzzleCount
  
  local trainingTextButton = ui.TextButton({
    label = ui.Label({
      text = trainingSetName,
      translate = false,
    }),
    onClick = function()
      self:startGame(self.rootPuzzleSet, PuzzleSetIterator.makeTrainingOrderIterator(self.rootPuzzleSet, puzzleSetIndices, self.puzzleLibrary))
    end,
    layoutRules = {sizing = {horizontal = Layout.fixed(self.menuButtonWidth)}}
  })
  
  alignLabelLeft(trainingTextButton)

  local result = ui.MenuItem.createMenuItem(trainingTextButton)
  result.textButton = trainingTextButton

  -- Preview the first training puzzle
  result.onSelectedFunction = function()
    local previewIterator = PuzzleSetIterator.makeTrainingOrderIterator(self.rootPuzzleSet, puzzleSetIndices, self.puzzleLibrary)
    local firstIndices = previewIterator:nextPuzzle()
    if firstIndices then
      local puzzle = PuzzleSetIterator.getPuzzleFromIndices(self.rootPuzzleSet, firstIndices)
      if puzzle then
        self:updatePuzzlePreviewStackForPuzzle(puzzle)
      end
    end
    
    -- Set training description with puzzle count
    local trainingDescription = "Practice puzzles - the game learns which ones you find difficult and focuses on those. (" .. puzzleCount .. " available)"
    self:setPuzzleDescription(trainingDescription)

    self:removeEditButton()
  end

  return result
end

function PuzzleMenu:updateCurrentPuzzleSet()
  if self.rootPuzzleSet == nil then
    self.rootPuzzleSet = self.puzzleLibrary:getDefaultPuzzleSet()
  end

  -- Update hierarchy display if it exists
  if self.puzzleHierarchyDisplay then
    self.puzzleHierarchyDisplay:updateDisplay(self.rootPuzzleSet, self.currentPuzzleSetIndices)
  end
end


function PuzzleMenu:updateSelf(dt)
  self.inputDeviceOverlay:openInputDeviceOverlayIfNeeded()

  if self.inputDeviceOverlay:isActive() then
    return
  end
end

function PuzzleMenu:draw()
  themes[config.theme].images.bg_main:draw()
  self.uiRoot:draw()
end

---@param puzzle Puzzle
function PuzzleMenu:getDisplayStack(puzzle)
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

  local playerStack = GAME.localPlayer:createClientStack(engineStack)
  playerStack:moveForRenderIndex(1)
  engineStack:starting_state()

  return playerStack
end

return PuzzleMenu