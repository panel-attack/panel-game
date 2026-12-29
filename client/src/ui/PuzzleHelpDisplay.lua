local UIElement = require("client.src.ui.UIElement")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local PuzzleHintHelper = require("client.src.PuzzleHintHelper")

local BACKGROUND_PADDING = 8
local BACKGROUND_PADDING_VERTICAL = 4
local LABEL_GAP = 10

local COLORS = {
  background = {0.05, 0.05, 0.15, 0.85},
  border = {0.2, 0.8, 1.0, 0.6},
  white = {1, 1, 1, 1}
}

---@class PuzzleHelpDisplayOptions : UiElementOptions
---@field puzzle Puzzle The puzzle instance to provide help for
---@field puzzleGame table The puzzle game scene for interactions
---@field stack Stack The engine stack the puzzle is played on

---@enum PuzzleHelpState
local PuzzleHelpState = {
  HIDDEN = "hidden",
  UNAVAILABLE = "unavailable",
  HINT_SHOWN = "hint_shown"
}

-- Shows a puzzle's help text, and what became of the hint or solution the player asked for
---@class PuzzleHelpDisplay : UiElement
---@field puzzle Puzzle The puzzle instance
---@field puzzleGame table The puzzle game scene
---@field hintHelper PuzzleHintHelper Helper for hint logic
---@field state PuzzleHelpState Current help system state
---@field contentLabel Label The main content text label
---@field hintLabel Label What became of the hint asked for
---@field helpContent table Database of help content for different puzzle patterns
---@field tauntDownPressed boolean Whether taunt down button is currently pressed
---@overload fun(options: PuzzleHelpDisplayOptions): PuzzleHelpDisplay
local PuzzleHelpDisplay = class(
  function(self, options)
    self.puzzle = options.puzzle
    assert(options.puzzleGame)
    self.puzzleGame = options.puzzleGame
    self.hintHelper = PuzzleHintHelper(self.puzzle)
    self.hintHelper:followPlayerStack(options.stack)
    self.state = PuzzleHelpState.HIDDEN
    self.tauntDownPressed = false
    
    self:createLabels()
    self:transitionToState(PuzzleHelpState.HIDDEN)
  end,
  UIElement
)
PuzzleHelpDisplay.TYPE = "PuzzleHelpDisplay"


-- Lays the panel out as a column of the help and, under it, what became of the hint
function PuzzleHelpDisplay:createLabels()
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childGap", LABEL_GAP)
  self:setLayoutRule("padding", {
    left = BACKGROUND_PADDING,
    right = BACKGROUND_PADDING,
    top = BACKGROUND_PADDING_VERTICAL,
    bottom = BACKGROUND_PADDING_VERTICAL + LABEL_GAP
  })

  self.contentLabel = ui.Label.createBody({
    text = "",
    fontSize = 14,
    translate = false,
    wrapWidth = 220
  })
  
  self.hintLabel = ui.Label.createBody({
    text = "",
    fontSize = 12,
    translate = false,
    wrapWidth = 220
  })
  
  self:addChild(self.contentLabel)
  self:addChild(self.hintLabel)
end

function PuzzleHelpDisplay:update(dt)
  self:updateDimensions()
end

function PuzzleHelpDisplay:onTauntUp()
  self.tauntDownPressed = false
end

function PuzzleHelpDisplay:onTauntDown()
  if self.tauntDownPressed then
    return
  end
  
  self.tauntDownPressed = true
  self:requestHint()
end

-- Gives the next hint or plays the solution, or says there is none, for the hint key or button
function PuzzleHelpDisplay:requestHint()
  if self:hasSolution() then
    self:executeHint()
  else
    self:transitionToState(PuzzleHelpState.UNAVAILABLE)
  end
end

function PuzzleHelpDisplay:hasSolution()
  return self.hintHelper:hasSolution()
end

function PuzzleHelpDisplay:transitionToState(newState)
  self.state = newState
  self:updateContent()
  self:updateVisibility()
end

function PuzzleHelpDisplay:updateContent()
  
  if self.puzzle.helpDescription and self.puzzle.helpDescription ~= "" then
    self.contentLabel:setText(self.puzzle.helpDescription, {}, true)
  else
    self.contentLabel:setText("", {}, false)
  end
  
  if self.state == PuzzleHelpState.HINT_SHOWN then
    if self.hintHelper:isMovePuzzle() then
      self.hintLabel:setText("puzzle_help_hint_given", {}, true)
    else
      self.hintLabel:setText("puzzle_help_solution_playing", {}, true)
    end
  elseif self.state == PuzzleHelpState.UNAVAILABLE then
    if self.hintHelper:isMovePuzzle() then
      self.hintLabel:setText("puzzle_help_no_hints", {}, true)
    else
      self.hintLabel:setText("puzzle_help_no_solution", {}, true)
    end
  else
    self.hintLabel:setText("", {}, false)
  end
end

function PuzzleHelpDisplay:updateVisibility()
  self.visible = (self.state ~= PuzzleHelpState.HIDDEN) or (self.puzzle.helpDescription ~= nil and self.puzzle.helpDescription ~= "")
end

-- Hides the box and takes it out of the flow while it has nothing to show, and fits its labels while shown
function PuzzleHelpDisplay:updateDimensions()
  if self.isVisible ~= self.visible then
    self:setHiddenAndFloating(not self.visible)
  end
end

function PuzzleHelpDisplay:drawSelf()
  GraphicsUtil.setColor(COLORS.background)
  love.graphics.rectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height)

  GraphicsUtil.setColor(COLORS.border)
  love.graphics.rectangle("line", 0, 0, self.layoutRect.width, self.layoutRect.height)
  
  GraphicsUtil.setColor(COLORS.white)
end

function PuzzleHelpDisplay:executeHint()
  self:transitionToState(PuzzleHelpState.HINT_SHOWN)

  if self.hintHelper:isMovePuzzle() == false then
    return self:playSolution()
  end

  if self.hintHelper:isPlayerInSync() == false then
    self.puzzleGame:resetPuzzle()
  end

  local nextHint = self.hintHelper:getNextHint()
  if nextHint == nil then
    return false
  end
  return self.puzzleGame:executePuzzleHint(nextHint.row, nextHint.column)
end

function PuzzleHelpDisplay:playSolution()
  if not self.hintHelper:hasSolution() then
    return false
  end
  
  local solutionInputs = self.hintHelper:getSolutionInputString()
  return self.puzzleGame:playPuzzleSolution(solutionInputs)
end

return PuzzleHelpDisplay