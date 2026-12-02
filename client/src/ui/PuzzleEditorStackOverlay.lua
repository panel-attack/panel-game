local ui = require("client.src.ui")
local TouchInputDetector = require("client.src.TouchInputDetector")
local class = require("common.lib.class")
local logger = require("common.lib.logger")

-- Handles touch/mouse interaction overlay for editing puzzle panels in the puzzle editor
---@class PuzzleEditorStackOverlay : UiElement
---@field stack any
---@field touchInputDetector TouchInputDetector
---@field puzzleEditor any
---@field isDragging boolean
---@field lastTouchedRow integer
---@field lastTouchedCol integer
local PuzzleEditorStackOverlay = class(
  function(self, options)
    self.stack = options.stack
    self.touchInputDetector = TouchInputDetector(self.stack)
    self.puzzleEditor = options.puzzleEditor
    
    -- Touch state tracking
    self.isDragging = false
    self.lastTouchedRow = 0
    self.lastTouchedCol = 0
  end,
  ui.UiElement
)

function PuzzleEditorStackOverlay:onTouch(x, y)
  if self.touchInputDetector:isMouseOverStack(x, y) then
    local row, col = self.touchInputDetector:touchedPanelCoordinate(x, y)
    
    if row and col and row > 0 and col > 0 then
      self.isDragging = true
      self.lastTouchedRow = row
      self.lastTouchedCol = col
      
      self.puzzleEditor:startDrag(row, col)
      
      logger.debug("PuzzleEditorStackOverlay: Touch started at row=" .. row .. ", col=" .. col)
    end
  end
end

function PuzzleEditorStackOverlay:onDrag(x, y)
  if not self.isDragging then
    return
  end
  
  local row, col = self.touchInputDetector:touchedPanelCoordinate(x, y)
  
  if row and col and row > 0 and col > 0 then
    -- Only update if we've moved to a different cell
    if row ~= self.lastTouchedRow or col ~= self.lastTouchedCol then
      self.lastTouchedRow = row
      self.lastTouchedCol = col
      
      self.puzzleEditor:updateDrag(row, col)
      
      logger.debug("PuzzleEditorStackOverlay: Drag updated to row=" .. row .. ", col=" .. col)
    end
  end
end

function PuzzleEditorStackOverlay:onRelease(x, y)
  if not self.isDragging then
    return
  end
  
  local row, col = self.touchInputDetector:touchedPanelCoordinate(x, y)
  
  if row and col and row > 0 and col > 0 then
    self.puzzleEditor:finishDrag(row, col)
    
    logger.debug("PuzzleEditorStackOverlay: Touch ended at row=" .. row .. ", col=" .. col)
  else
    self.puzzleEditor:cancelDrag()
    
    logger.debug("PuzzleEditorStackOverlay: Touch cancelled (outside grid)")
  end
  
  self.isDragging = false
  self.lastTouchedRow = 0
  self.lastTouchedCol = 0
end

local GraphicsUtil = require("client.src.graphics.graphics_util")

-- The garbage preview is see-through so the panels it would replace stay visible
local GARBAGE_PREVIEW_ALPHA = 0.7

-- Draws the garbage preview in the parent's space, which the stack's panel origin is measured in, rather than the overlay's own
function PuzzleEditorStackOverlay:drawSelf()
  love.graphics.push("transform")
  love.graphics.translate(-self.layoutRect.x, -self.layoutRect.y)
  self:drawGarbagePreview()
  love.graphics.pop()
end

function PuzzleEditorStackOverlay:drawGarbagePreview()
  if not self.puzzleEditor.isDraggingGarbage or not self.puzzleEditor.garbageDragStart or not self.puzzleEditor.garbageDragCurrent then
    return
  end
  
  local stack = self.stack
  
  local startRow = self.puzzleEditor.garbageDragStart.row
  local startCol = self.puzzleEditor.garbageDragStart.column
  local endRow = self.puzzleEditor.garbageDragCurrent.row
  local endCol = self.puzzleEditor.garbageDragCurrent.column

  -- Calculate garbage dimensions and position (same logic as placeGarbageBlock)
  local minRow = math.min(startRow, endRow)
  local maxRow = math.max(startRow, endRow)
  local minCol = math.min(startCol, endCol)
  local maxCol = math.max(startCol, endCol)
  
  local width = maxCol - minCol + 1
  local height = maxRow - minRow + 1
  
  -- Shock garbage is limited to 1 panel high
  if self.puzzleEditor.shockGarbageMode and height > 1 then
    -- Keep only the start row for shock garbage
    maxRow = startRow
    minRow = startRow
    height = 1
  elseif height > 1 and not self.puzzleEditor.shockGarbageMode then
    -- Regular garbage can expand to 6-wide when dragging vertically
    minCol = 1
    maxCol = 6
    width = 6
  end

  -- Ensure we don't exceed board boundaries
  if maxCol > stack.engine.width then
    local excess = maxCol - stack.engine.width
    minCol = minCol - excess
    maxCol = stack.engine.width
  end
  if minCol < 1 then
    local deficit = 1 - minCol
    minCol = 1
    maxCol = maxCol + deficit
    width = maxCol - minCol + 1
  end
  if maxRow > stack.engine.height then
    local excess = maxRow - stack.engine.height
    minRow = minRow - excess
    maxRow = stack.engine.height
  end
  if minRow < 1 then
    minRow = 1
    height = maxRow - minRow + 1
  end

  -- Garbage is placed from its bottom right panel, the one with y_offset 0 on minRow
  local bottomRightX = stack.panelOriginX + (maxCol - 1) * 16
  local bottomRightY = stack.panelOriginY + (11 - minRow) * 16 + stack.engine.displacement

  GraphicsUtil.setColor(1, 1, 1, GARBAGE_PREVIEW_ALPHA)
  if self.puzzleEditor.shockGarbageMode then
    panels[stack.panels_dir]:drawMetalGarbage(bottomRightX, bottomRightY, width, stack.gfxScale)
  else
    local topLeftX = bottomRightX - (width - 1) * 16
    local topLeftY = bottomRightY - (height - 1) * 16
    stack.character:drawGarbage(topLeftX, topLeftY, width, height, stack.gfxScale)
  end
  GraphicsUtil.setColor(1, 1, 1, 1)
end

return PuzzleEditorStackOverlay