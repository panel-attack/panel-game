local GameBaseScene = require("client.src.scenes.GameBaseScene")
local class = require("common.lib.class")
local InputCompression = require("common.data.InputCompression")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local consts = require("common.engine.consts")
local PuzzleHierarchyDisplay = require("client.src.graphics.PuzzleHierarchyDisplay")
local PuzzleGoalDisplay = require("client.src.graphics.PuzzleGoalDisplay")
local PuzzleHelpDisplay = require("client.src.ui.PuzzleHelpDisplay")
local PuzzleSetIterator = require("client.src.PuzzleSetIterator")
local PuzzleSet = require("client.src.PuzzleSet")
local Puzzle = require("common.engine.Puzzle")
local MultibarElement = require("client.src.ui.MultibarElement")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SoundController = require("client.src.music.SoundController")

local GOAL_DISPLAY_Y = 358
-- the help display sits here, or this far under a goal display reaching past it
local HELP_DISPLAY_Y = 490
local GOAL_HELP_GAP = 8
local STACK_SCALE = 3
local NAME_Y = 18
local UNDER_NAME_Y = 58
local HINT_BUTTONS_HEIGHT_WITH_ROOM = 68
local UPRIGHT_NAME_Y = HINT_BUTTONS_HEIGHT_WITH_ROOM
local UPRIGHT_DISPLAYS_Y = UPRIGHT_NAME_Y + 40
local UPRIGHT_ROOM_BESIDE_STACK = 58
local UPRIGHT_ROOM_UNDER_STACK = 24
local UPRIGHT_GAME_OVER_TEXT_Y = 12

-- Scene for a puzzle mode instance of the game
---@class PuzzleGameScene : GameBaseScene
---@field battleRoom BattleRoom
---@field player Player
---@field puzzleSet PuzzleSet?
---@field puzzleSetIterator PuzzleSetIterator?
---@field puzzleIndex integer?
---@field rootPuzzleSet PuzzleSet?
---@field puzzleHierarchyDisplay PuzzleHierarchyDisplay
---@field currentPuzzleIndices integer[]?
---@field puzzleGoalDisplay PuzzleGoalDisplay?
---@field puzzleHelpDisplay PuzzleHelpDisplay?
---@field puzzleDisplays UiElement? the goal box over the help box, right of the stack
---@field helpAction ("puzzleHint"|"puzzleSolution")? what the player can ask for, nil without a solution or while it plays
---@field goalSpace UiElement? holds the goal box, keeping the help box at its place under it beside the stack
---@field laidOutWidth number the canvas's size the puzzle was last laid out for
---@field laidOutHeight number
---@field measuredDisplaysHeight number? how high the goal and help boxes were when they were last placed by their height, nil
--- while they have their usual place
---@field queuedInputs string[] Queue of inputs to be fed one per frame
---@field inputQueueIndex integer Current position in the input queue
---@field hintUsed boolean Whether a hint has been used for this puzzle
---@field multibarElement MultibarElement? Relative multibar component
---@field playerStack PlayerStack? Player stack associated with the current puzzle run
local PuzzleGameScene = class(
  function (self, sceneParams)
    self.battleRoom = sceneParams.battleRoom
    self.music = "inherit"
    self.fadeOutMusicOnGameOver = false
    self.saveReplay = false
    
    self.queuedInputs = {}
    self.inputQueueIndex = 1
    self.hintUsed = false
    assert(sceneParams.puzzleSet)
    assert(sceneParams.puzzleSetIterator)
    self.puzzleSet = sceneParams.puzzleSet
    self.puzzleSetIterator = sceneParams.puzzleSetIterator

    -- the match playing a puzzle's solution back is started with the solution's inputs
    if sceneParams.queuedSolutionInputs then
      self.queuedInputs = sceneParams.queuedSolutionInputs
      self.hintUsed = true
    end

    local indices = deepcpy(self.puzzleSetIterator:currentPuzzle())
    local index = indices[#indices]
    indices[#indices] = nil
    self.puzzleHierarchyDisplay = PuzzleHierarchyDisplay({
      puzzleSet = self.puzzleSet,
      puzzleSetIndices = indices,
      puzzleIndex = index,
      layoutRules = {floating = Layout.floatAt("centerTop", 0, NAME_Y)}
    })
    self.uiRoot:addChild(self.puzzleHierarchyDisplay)
  end,
  GameBaseScene
)

PuzzleGameScene.name = "PuzzleGameScene"

-- Returns the stage track the puzzle before it left playing, so a retry or the next puzzle plays on in it, or else the game's own
---@return StageTrack? stageTrack
function PuzzleGameScene:getStageTrack()
  local activeTrack = SoundController.activeTrack
  if activeTrack and activeTrack.changeMusic and activeTrack:isPlaying() then
    return activeTrack
  end
  return GameBaseScene.getStageTrack(self)
end

function PuzzleGameScene:getCurrentPuzzle()
  local puzzleSetIterator = assert(self.puzzleSetIterator)
  local currentPuzzleIndices = puzzleSetIterator:currentPuzzle()

  if currentPuzzleIndices then
    local puzzle = PuzzleSetIterator.getPuzzleFromIndices(self.puzzleSet, currentPuzzleIndices)
    assert(puzzle)
    return puzzle
  end

  return nil
end

function PuzzleGameScene.setupNextPuzzle(battleRoom, puzzleSetIterator, puzzleSet, advance)
  local puzzleIndices
  if advance == false then
    puzzleIndices = puzzleSetIterator:currentPuzzle()
  else
    puzzleIndices = puzzleSetIterator:nextPuzzle()
  end

  if puzzleIndices then
    local puzzle = PuzzleSetIterator.getPuzzleFromIndices(puzzleSet, puzzleIndices)
    if puzzle then
      battleRoom:setGameMode(puzzle:toGameMode())
      battleRoom.panelSource = puzzle:toPanelSource(config.puzzle_randomColors)
    end
  end
  return puzzleIndices
end

function PuzzleGameScene:customLoad()
  -- we cache the player's input configuration here so that only inputs from this config can start the next puzzle
  self.player = self.battleRoom.players[1]
  local playerStack = self.match:getStackOfPlayer(self.player)
  self.playerStack = playerStack

  -- Override drawTimer to prevent elapsed time display in puzzles
  ---@diagnostic disable-next-line: duplicate-set-field
  self.match.drawTimer = function() end
  
  local stack = playerStack
  local multibarElement = MultibarElement({
    layoutRules = {floating = Layout.floatAt("leftTop")},
    stack = stack,
    framePos = {0, 0},
    barPos = {0, 0},
    overtimePos = {0, 0},
    frameScale = themes[config.theme].healthbar_frame_Scale,
    barScale = themes[config.theme].multibar_Scale,
    overtimeDecimals = themes[config.theme].multibar_LeftoverTime_Decimals
  })
  self.multibarElement = multibarElement
  self.uiRoot:addChild(multibarElement)
  
  -- the pause screen covers the match, so what is drawn over the match hides with it
  self.match:connectSignal("pauseChanged", self, function(subscriber, match)
    multibarElement:setVisibility(not match.isPaused)
    local puzzleDisplays = self.puzzleDisplays
    if puzzleDisplays then
      puzzleDisplays:setVisibility(not match.isPaused)
    end
  end)
  
  local currentPuzzle = self:getCurrentPuzzle()
  local activeStack = self.playerStack
  if currentPuzzle and activeStack then
    local stack = activeStack
    -- the goal display over the help display, right of the stack
    local puzzleDisplays = ui.UiElement({
      layoutRules = {
        layoutDirection = "topToBottom",
        childGap = GOAL_HELP_GAP,
        floating = Layout.floatAt("leftTop")
      }
    })
    self.puzzleDisplays = puzzleDisplays
    self.uiRoot:addChild(puzzleDisplays)

    self.puzzleGoalDisplay = PuzzleGoalDisplay({
      puzzle = currentPuzzle,
      stack = stack.engine
    })
    -- a goal box with cards and several rows reaches past where the help box normally sits, pushing it down
    local goalSpace = ui.UiElement({})
    self.goalSpace = goalSpace
    goalSpace:addChild(self.puzzleGoalDisplay)
    puzzleDisplays:addChild(goalSpace)

    local puzzleHelpDisplay = PuzzleHelpDisplay({
      puzzle = currentPuzzle,
      puzzleGame = self,
      stack = stack.engine
    })
    self.puzzleHelpDisplay = puzzleHelpDisplay
    puzzleDisplays:addChild(puzzleHelpDisplay)

    if currentPuzzle.solution and not self.hintUsed then
      if currentPuzzle.puzzleType == Puzzle.PUZZLE_TYPES.moves then
        self.helpAction = "puzzleHint"
      else
        self.helpAction = "puzzleSolution"
      end
    end

    -- If solution is playing (non-move puzzle with hint used), show the hint state
    if self.hintUsed and currentPuzzle.puzzleType ~= "moves" then
      puzzleHelpDisplay:transitionToState("hint_shown")
    end
  end
  self:layOutPuzzle()
end

-- Places the stack, its multibar and the goal and help boxes for the canvas's shape: the boxes right of a centered stack, or
-- over it on an upright canvas
function PuzzleGameScene:layOutPuzzle()
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  self.laidOutWidth, self.laidOutHeight = canvasWidth, canvasHeight
  local stack = self.playerStack
  if not stack then
    return
  end
  if canvasHeight > canvasWidth then
    self:layOutUpright(stack, canvasWidth, canvasHeight)
  else
    self:layOutSideways(stack, canvasWidth, canvasHeight)
  end
  self:placeMultibar(stack)
  self:tellHintsChanged()
end

-- Stacks the hint bar, the puzzle's name, the boxes and the stack, which is as large as the room left allows
---@param stack PlayerStack
---@param canvasWidth number
---@param canvasHeight number
function PuzzleGameScene:layOutUpright(stack, canvasWidth, canvasHeight)
  self.hintCorner = "leftTop"
  self.puzzleHierarchyDisplay:limitWidth(canvasWidth)
  self.puzzleHierarchyDisplay:setLayoutRule("floating", Layout.floatAt("centerTop", 0, UPRIGHT_NAME_Y))
  local top = UPRIGHT_DISPLAYS_Y
  local puzzleDisplays, goalSpace, puzzleGoalDisplay = self.puzzleDisplays, self.goalSpace, self.puzzleGoalDisplay
  if puzzleDisplays and goalSpace and puzzleGoalDisplay then
    goalSpace:setLayoutRule("sizing", nil)
    puzzleGoalDisplay:limitWidth(canvasWidth)
    puzzleDisplays:setLayoutRule("childAlignment", {x = "center"})
    puzzleDisplays:setLayoutRule("floating", Layout.floatAt("centerTop", 0, UPRIGHT_DISPLAYS_Y))
    top = top + self:measureDisplaysHeight(puzzleDisplays) + GOAL_HELP_GAP
  end
  local widthScale = (canvasWidth - 2 * UPRIGHT_ROOM_BESIDE_STACK) / stack.baseWidth
  local heightScale = (canvasHeight - top - UPRIGHT_ROOM_UNDER_STACK) / stack.baseHeight
  stack.gfxScale = math.min(widthScale, heightScale)
  stack:moveToPosition((canvasWidth - stack:canvasWidth()) / 2, canvasHeight - UPRIGHT_ROOM_UNDER_STACK - stack:canvasHeight())
end

---@param stack PlayerStack
---@param canvasWidth number
---@param canvasHeight number
function PuzzleGameScene:layOutSideways(stack, canvasWidth, canvasHeight)
  self.hintCorner = "rightBottom"
  self.puzzleHierarchyDisplay:limitWidth(canvasWidth)
  self.puzzleHierarchyDisplay:setLayoutRule("floating", Layout.floatAt("centerTop", 0, NAME_Y))
  stack.gfxScale = STACK_SCALE * math.min(1, canvasHeight / consts.CANVAS_HEIGHT)
  local stackWidth = (stack.baseWidth + stack.panelOriginXOffset) * stack.gfxScale
  local stackX = (canvasWidth - stackWidth) / 2
  stack:moveToPosition(stackX, (stack.baseWidth + stack.panelOriginXOffset) * stack.gfxScale / STACK_SCALE)
  local puzzleDisplays, goalSpace, puzzleGoalDisplay = self.puzzleDisplays, self.goalSpace, self.puzzleGoalDisplay
  if puzzleDisplays and goalSpace and puzzleGoalDisplay then
    puzzleGoalDisplay:limitWidth(nil)
    puzzleDisplays:setLayoutRule("childAlignment", nil)
    local displaysX, displaysY = stackX + stackWidth + 2, GOAL_DISPLAY_Y
    if canvasHeight < consts.CANVAS_HEIGHT then
      goalSpace:setLayoutRule("sizing", nil)
      puzzleDisplays:setLayoutRule("floating", Layout.floatAt("leftTop"))
      local lowestY = canvasHeight - HINT_BUTTONS_HEIGHT_WITH_ROOM - self:measureDisplaysHeight(puzzleDisplays)
      displaysY = math.max(UNDER_NAME_Y, math.min(GOAL_DISPLAY_Y, lowestY))
    else
      goalSpace:setLayoutRule("sizing", {vertical = Layout.fit(HELP_DISPLAY_Y - GOAL_DISPLAY_Y - GOAL_HELP_GAP)})
      self.measuredDisplaysHeight = nil
    end
    puzzleDisplays:setLayoutRule("floating", Layout.floatAt("leftTop", displaysX, displaysY))
  end
end

-- Lays the goal and help boxes out on their own to tell how high they are, as the scene isn't on a screen yet when it loads
---@param puzzleDisplays UiElement
---@return number
function PuzzleGameScene:measureDisplaysHeight(puzzleDisplays)
  local puzzleHelpDisplay = self.puzzleHelpDisplay
  if puzzleHelpDisplay then
    puzzleHelpDisplay:updateDimensions()
  end
  puzzleDisplays:detach()
  puzzleDisplays:layOut()
  local height = puzzleDisplays.layoutRect.height
  self.uiRoot:addChild(puzzleDisplays)
  local indexUnderPauseScreen = 1
  self.uiRoot:moveChild(puzzleDisplays, indexUnderPauseScreen)
  self.measuredDisplaysHeight = height
  return height
end

-- Puts the multibar beside the stack, sized to it
---@param stack PlayerStack
function PuzzleGameScene:placeMultibar(stack)
  local multibarElement = self.multibarElement
  if not multibarElement then
    return
  end
  local theme = themes[config.theme]
  local frameScale = theme.healthbar_frame_Scale * stack.gfxScale / STACK_SCALE
  local percentWidthShift = 0
  if stack.multiplication > 0 then
    percentWidthShift = 1
  end
  local frameWidth = stack.assets.multibar.frameAbsolute:getWidth()
  local frameX = stack:labelOriginXWithOffset(theme.healthbar_frame_Pos, frameScale, false, frameWidth, percentWidthShift, false)
  local frameY = stack:elementOriginYWithOffset(theme.healthbar_frame_Pos, false)
  local evenPointX = 2 * math.floor(frameX / 2)
  local evenPointY = 2 * math.floor(frameY / 2)
  local function toElement(themeOffset)
    return {stack:elementOriginXWithOffset(themeOffset, false) - evenPointX, stack:elementOriginYWithOffset(themeOffset, false) - evenPointY}
  end
  multibarElement:setLayoutRule("floating", Layout.floatAt("leftTop", evenPointX, evenPointY))
  multibarElement:place({frameX - evenPointX, frameY - evenPointY}, toElement(theme.multibar_Pos), toElement(theme.multibar_LeftoverTime_Pos))
end

function PuzzleGameScene:update(dt)
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  local isLaidOut = canvasWidth == self.laidOutWidth and canvasHeight == self.laidOutHeight
  local puzzleDisplays = self.puzzleDisplays
  if self.measuredDisplaysHeight and puzzleDisplays and not self.match.isPaused then
    isLaidOut = isLaidOut and puzzleDisplays.layoutRect.height == self.measuredDisplaysHeight
  end
  if not isLaidOut then
    self:layOutPuzzle()
  end
  GameBaseScene.update(self, dt)
end

-- Over the stack on an upright canvas, where the theme's position is behind the goal box
---@return number x
---@return number y
function PuzzleGameScene:getGameOverTextPosition()
  local x, y = GameBaseScene.getGameOverTextPosition(self)
  if self.laidOutHeight > self.laidOutWidth then
    y = UPRIGHT_GAME_OVER_TEXT_Y
  end
  return x, y
end

-- Does what the key or button of the hint does
---@param action HintAction
function PuzzleGameScene:doHintAction(action)
  if action == "resetPuzzle" then
    self:resetIfPlaying()
  elseif action == "puzzleHint" or action == "puzzleSolution" then
    local puzzleHelpDisplay = self.puzzleHelpDisplay
    if puzzleHelpDisplay and not self.match.ended and not self.match.isPaused then
      puzzleHelpDisplay:requestHint()
    end
  else
    GameBaseScene.doHintAction(self, action)
  end
end

-- Starts the puzzle over unless it is paused or has ended
function PuzzleGameScene:resetIfPlaying()
  if not self.match.ended and not self.match.isPaused then
    self:playValidationSfx()
    self:resetPuzzle()
  end
end

-- Adds the puzzle's own controls to the match's while it is played, and keeps them named while a reset starts it over
---@return HintAction[]
function PuzzleGameScene:getHintActions()
  local isOver = self.match.ended and not self.isResetting
  if self.match.isPaused or isOver then
    return GameBaseScene.getHintActions(self)
  end
  local actions = {"resetPuzzle"}
  actions[#actions + 1] = self.helpAction
  actions[#actions + 1] = "pause"
  return actions
end

function PuzzleGameScene:runGame(dt)
  self:feedQueuedInput()
  
  if not self.match.isPaused then
    self.match:run()
  end
  
  self:customRun()
  self:pauseIfUnattended()
end

function PuzzleGameScene:customRun()
  if not self.player.inputConfiguration then
    return
  end
  local inputSource = self.player.inputSource
  local puzzleHelpDisplay = self.puzzleHelpDisplay

  if inputSource:isPressed(UIKeyPress.RESET_PUZZLE) then
    self:resetIfPlaying()
  end
  
  if puzzleHelpDisplay then
    if not inputSource:isHeld(UIKeyPress.SHOW_PUZZLE_HELP) then
      puzzleHelpDisplay:onTauntUp()
    elseif not self.match.ended and not self.match.isPaused then
      puzzleHelpDisplay:onTauntDown()
    end
  end
end

function PuzzleGameScene:readyToProceedToNextScene()
  return self.player.inputSource:isAnyPressed()
end

-- Adds a "Skip for now" pause menu item that moves the current puzzle to the end of the session's queue
-- Only offered while other puzzles remain, as there is nothing to skip ahead to otherwise
---@return MenuItem[]
function PuzzleGameScene:customPauseMenuItems()
  local puzzleSetIterator = self.puzzleSetIterator
  if not (puzzleSetIterator and puzzleSetIterator:hasPuzzlesAfterCurrent()) then
    return {}
  end

  return {
    ui.ButtonMenuItem({title = "pause_skip_puzzle", leastWidth = 0}, function()
      self:playValidationSfx()
      self:skipPuzzle()
    end),
  }
end

function PuzzleGameScene:startNextScene()
  local shouldPop = self.match.engine.aborted or not self.puzzleSetIterator

  if shouldPop then
    if self.player then
      self.player.settings.lockCharacterAndStage = nil
    end
    GAME.navigationStack:pop()
  else
    self.player:setWantsReady(true)
  end
end

function PuzzleGameScene:savePuzzleRecordResult(success)
  local playerStack = self.playerStack
  if not playerStack then
    return
  end
  local inputs = InputCompression.compressInputString(table.concat(playerStack.engine.confirmedInput))
  local currentPuzzle = self:getCurrentPuzzle()
  if currentPuzzle then
    GAME.scores:savePuzzleRecord(currentPuzzle, inputs, to_UTC(os.time()), success)
  end
end

function PuzzleGameScene:recordPuzzleSolution()
  local playerStack = self.playerStack
  if not playerStack then
    return
  end

  local currentPuzzle = self:getCurrentPuzzle()
  if not currentPuzzle or currentPuzzle.solution then
    return
  end

  if playerStack.level ~= Puzzle.SOLUTION_LEVEL then
    return
  end

  local engine = playerStack.engine
  if engine.inputMethod ~= "controller" then
    return
  end

  local inputs = InputCompression.compressInputString(table.concat(engine.confirmedInput))
  if not inputs or inputs == "" then
    return
  end
  
  currentPuzzle.solution = inputs
  
  local puzzleSet = self.puzzleSet
  local puzzleSetIterator = self.puzzleSetIterator
  if puzzleSetIterator and puzzleSet then
    local currentIndices = puzzleSetIterator:currentPuzzle()
    if currentIndices then
      local targetIndices = {unpack(currentIndices)}
      local puzzleIndex = table.remove(targetIndices)
      
      local sourceRootPuzzleSet, adjustedPath = PuzzleSet.findPuzzleSetWithFileSource(puzzleSet, targetIndices)
      
      local targetPuzzleSet = sourceRootPuzzleSet
      for _, index in ipairs(adjustedPath) do
        targetPuzzleSet = targetPuzzleSet.puzzleSets[index] or targetPuzzleSet
      end
      
      if sourceRootPuzzleSet.saveTargetPuzzleToFile then
        sourceRootPuzzleSet:saveTargetPuzzleToFile(targetPuzzleSet, puzzleIndex, currentPuzzle)
      end
    end
  end
end

function PuzzleGameScene:drawEndGameText()
  if self.isResetting or self.hintUsed then
    return
  end

  GameBaseScene.drawEndGameText(self)
end

function PuzzleGameScene:customGameOverSetup()
  if self.isResetting then
    self.text = nil
    return
  end

  local playerStack = self.playerStack
  if playerStack and playerStack.engine.game_over_clock <= 0 and not self.match.engine.aborted then -- puzzle has been solved successfully
    self.text = loc("pl_you_win")
    self:savePuzzleRecordResult(not self.hintUsed)
    self:recordPuzzleSolution()

    local puzzleIndices = PuzzleGameScene.setupNextPuzzle(self.battleRoom, self.puzzleSetIterator, self.puzzleSet, not self.hintUsed)
    if puzzleIndices then
    else
      self.puzzleSetIterator = nil
    end
  else -- puzzle failed or was aborted
    self.text = loc("pl_you_lose")
    if (self.match.engine.aborted == false) then
      self:savePuzzleRecordResult(false)
    end
  end
end

function PuzzleGameScene:drawHUD()
  -- HUD elements are drawn via normal element hierarchy in puzzle game
  -- Draw level display
  local isUpright = self.laidOutHeight > self.laidOutWidth
  if not self.match.isPaused and self.match.stacks[1] and not isUpright then
    self.match.stacks[1]:drawLevel()
  end
end

function PuzzleGameScene:drawBackground()
  self:drawStageBackground()
  -- Skip drawing bg_overlay for puzzles
end

-- Disable taunt sounds in puzzle mode
function PuzzleGameScene:shouldDisableTauntSounds()
  return true
end

function PuzzleGameScene:feedQueuedInput()
  if #self.queuedInputs > 0 and self.inputQueueIndex <= #self.queuedInputs then
    local playerStack = self.playerStack
    if playerStack then
      local stack = playerStack.engine
      local input = self.queuedInputs[self.inputQueueIndex]
      stack:receiveConfirmedInput(input)
      self.inputQueueIndex = self.inputQueueIndex + 1
    end
  end
end

function PuzzleGameScene:queueInputs(inputs)
  self.queuedInputs = {}
  self.inputQueueIndex = 1
  
  for _, input in ipairs(inputs) do
    table.insert(self.queuedInputs, input)
  end
end

-- Helper method to add a key input followed by idle inputs
function PuzzleGameScene:addKeyWithIdles(inputs, key, idleCount)
  table.insert(inputs, key)
  for _ = 1, idleCount do
    table.insert(inputs, KeyDataEncoding.idle)
  end
end

---@param matchOptions MatchStartOptions? what the restarted match changes from the puzzle's usual one
function PuzzleGameScene:resetPuzzle(matchOptions)
  self:savePuzzleRecordResult(false)
  self:restartAtCurrentPuzzle(matchOptions)
end

-- Moves the current puzzle to the end of this session's queue and continues with the next one
-- The reordering only lasts for this session, the puzzle menu builds a fresh iterator when returning to it
function PuzzleGameScene:skipPuzzle()
  local puzzleSetIterator = assert(self.puzzleSetIterator)
  local deferred = puzzleSetIterator:deferCurrentPuzzle()
  assert(deferred, "Tried to skip the last remaining puzzle of the session")
  self:restartAtCurrentPuzzle()
end

-- Aborts the running match and starts a fresh one on the iterator's current puzzle without showing the game over text
-- Callers are responsible for recording a result and for moving the iterator beforehand if needed
---@param matchOptions MatchStartOptions? what the restarted match changes from the puzzle's usual one
function PuzzleGameScene:restartAtCurrentPuzzle(matchOptions)
  -- Mark that we're resetting to avoid showing "you lose" text
  self.isResetting = true

  -- Abort the current match to properly end it and reset BattleRoom state to Setup
  self.match:abort()

  PuzzleGameScene.setupNextPuzzle(self.battleRoom, self.puzzleSetIterator, self.puzzleSet, false)

  self.battleRoom:startMatch(nil, matchOptions)
end

-- Execute a single hint (position cursor and swap)
function PuzzleGameScene:executePuzzleHint(targetRow, targetColumn)
  local playerStack = self.playerStack
  if not playerStack then
    return false
  end
  
  local stack = playerStack.engine

  -- a touch stack reads its inputs as touches, so instead of moving a cursor the pair to swap is marked
  if stack.inputMethod == "touch" then
    playerStack:showSwapHint(targetRow, targetColumn)
    self.hintUsed = true
    return true
  end

  local currentRow = stack.cur_row 
  local currentColumn = stack.cur_col
  
  local inputs = {}
  
  -- Add vertical movement inputs with 10 idle frames per move
  local rowDiff = targetRow - currentRow
  if rowDiff > 0 then
    for _ = 1, rowDiff do
      self:addKeyWithIdles(inputs, KeyDataEncoding.up, 10)
    end
  elseif rowDiff < 0 then
    for _ = 1, -rowDiff do
      self:addKeyWithIdles(inputs, KeyDataEncoding.down, 10)
    end
  end
  
  -- Add horizontal movement inputs with 10 idle frames per move
  local colDiff = targetColumn - currentColumn
  if colDiff > 0 then
    for _ = 1, colDiff do
      self:addKeyWithIdles(inputs, KeyDataEncoding.right, 10)
    end
  elseif colDiff < 0 then
    for _ = 1, -colDiff do
      self:addKeyWithIdles(inputs, KeyDataEncoding.left, 10)
    end
  end
  
  -- Add some idle frames before ending
  for _ = 1, 10 do
    table.insert(inputs, KeyDataEncoding.idle)
  end
  
  self.hintUsed = true
  self:queueInputs(inputs)
  
  return true
end

-- Play full puzzle solution
function PuzzleGameScene:playPuzzleSolution(solutionInputs)
  if not solutionInputs or solutionInputs == "" then
    return false
  end
  
  if not self.playerStack then
    return false
  end

  local currentPuzzle = self:getCurrentPuzzle()
  local isMovePuzzle = currentPuzzle and currentPuzzle.puzzleType == "moves"

  -- the solution is recorded as controller inputs, and a puzzle that isn't counted in moves at the level it was
  -- recorded at, so the playback stack plays with those whatever the player's own settings are
  ---@type StackSettingOverrides
  local overrides = {inputMethod = "controller"}
  if not isMovePuzzle then
    overrides.style = GameModes.Styles.MODERN
    overrides.level = Puzzle.SOLUTION_LEVEL
    overrides.levelData = LevelPresets.getModern(Puzzle.SOLUTION_LEVEL)
  end

  self:resetPuzzle({
    sceneParameters = {queuedSolutionInputs = procat(solutionInputs)},
    stackSettingOverrides = {[self.player] = overrides},
  })

  return true
end

return PuzzleGameScene
