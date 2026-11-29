local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local UIKeyPress = require("client.src.input.UIKeyPress")

-- create a new cursor that can navigate on the specified grid
-- grid: the target grid that is navigated on
-- translateSubGrids: if true, grids inside the target grid will directly be navigated into, treating them as if their elemens were part of the main grid
-- activeArea: specify an area on the grid for movement, the cursor cannot move outside
-- selectedGridPos: the starting position for the cursor on the grid
local GridCursor = class(function(self, options)
  self.target = options.grid
  -- at the grid's top left, taking no room, drawing itself at the selected element's place in the grid
  self:setLayoutRule("floating", Layout.OUT_OF_FLOW)
  self.translateSubGrids = options.translateSubGrids or false

  self.player = options.player
  self.frameImages = options.frameImages or themes[config.theme]:getGridCursor(self.player.playerNumber)
  self.imageWidth, self.imageHeight = self.frameImages[1]:getDimensions()
  self.quads = {}
  self.quads.left = love.graphics.newQuad(0, 0, self.imageWidth / 2, self.imageHeight, self.imageWidth, self.imageHeight)
  self.quads.right = love.graphics.newQuad(self.imageWidth / 2, 0, self.imageWidth / 2, self.imageHeight, self.imageWidth, self.imageHeight)

  if self.target then
    self.selectedGridPos = options.startPosition or {x = 1, y = 1}
    self.activeArea = options.activeArea or {x1 = 1, y1 = 1, x2 = self.target.gridWidth, y2 = self.target.gridHeight}
    self.imageScale = self.target.unitSize / self.imageHeight
    self.target:addChild(self)
  end

  self.blinkFrequency = options.blinkFrequency or 8
  self.rapidBlinking = options.rapidBlinking or false
  self.trapped = false
  self.drawClock = 0

  self.TYPE = "GridCursor"
end, UiElement)

GridCursor.directions = {up = {x = 0, y = -1}, down = {x = 0, y = 1}, left = {x = -1, y = 0}, right = {x = 1, y = 0}}
-- a list, so two directions pressed on one frame always resolve the same way
local DIRECTION_PRESSES = {
  {press = UIKeyPress.UP, direction = GridCursor.directions.up},
  {press = UIKeyPress.DOWN, direction = GridCursor.directions.down},
  {press = UIKeyPress.LEFT, direction = GridCursor.directions.left},
  {press = UIKeyPress.RIGHT, direction = GridCursor.directions.right},
}

function GridCursor:setTarget(grid, startPosition, activeArea)
  if self.target then
    self:detach()
  end

  self.target = grid
  if self.target then
    self.selectedGridPos = startPosition or {x = 1, y = 1}
    self.activeArea = activeArea or {x1 = 1, y1 = 1, x2 = self.target.gridWidth, y2 = self.target.gridHeight}
    self.imageScale = self.target.unitSize / self.imageHeight
    self.target:addChild(self)
  end
  self:focusCellContent()
end

-- Focuses what is in the selected cell, if it takes focus
---@param inputSource InputSource
function GridCursor:onFocus(inputSource)
  local content = self.target and self:getElementAt(self.selectedGridPos.y, self.selectedGridPos.x).content
  -- an empty cell's content is no element
  if content and content.focusChild then
    self:focusChild(content, inputSource)
  elseif self.focusedChild[inputSource] then
    self.focusedChild[inputSource]:resignFocus(inputSource)
  end
end

---Focuses the content of the cell the cursor is on for every input source that has the cursor on its focus chain. The
---cursor does this when it moves; whatever else changes what is under it has to call this.
function GridCursor:focusCellContent()
  local content = self.target and self:getElementAt(self.selectedGridPos.y, self.selectedGridPos.x).content
  for inputSource in pairs(self.focusedFrom) do
    if self.focusedChild[inputSource] ~= content then
      self:onFocus(inputSource)
    end
  end
end

function GridCursor:updatePosition(x, y, silent)
  local moved = (x ~= self.selectedGridPos.x or y ~= self.selectedGridPos.y)
  self.selectedGridPos.x = x
  self.selectedGridPos.y = y
  if not silent then
    if moved then
      self:playMoveSfx()
    else
      self:playCancelSfx()
    end
  end
  self:focusCellContent()
  self:onMove(moved)
end

function GridCursor:getElementAt(y, x)
  local element = self.target:getElementAt(y, x)
  if self.translateSubGrids and element.content and element.content.TYPE == "Grid" or element.content.TYPE == "PagedUniGrid" then
    if element.content.TYPE == "Grid" and element.content.unitSize == self.target.unitSize then
      local relativeOffsetX = (x - element.gridOriginX) + 1
      local relativeOffsetY = (y - element.gridOriginY) + 1
      return element.content:getElementAt(relativeOffsetY, relativeOffsetX)
    elseif element.content.TYPE == "PagedUniGrid" and element.content.pages[element.content.currentPage].unitSize == self.target.unitSize then
      local relativeOffsetX = (x - element.gridOriginX) + 1
      local relativeOffsetY = (y - element.gridOriginY) + 1
      return element.content:getElementAt(relativeOffsetY, relativeOffsetX)
    end
  end
  return element
end

function GridCursor:move(direction)
  local selectedGridElement = self:getElementAt(self.selectedGridPos.y, self.selectedGridPos.x)
  local nextGridElement
  local acceptPlaceholders = false
  if direction.x ~= 0 then
    local newX = wrap(self.activeArea.x1, self.selectedGridPos.x + direction.x, self.activeArea.x2)
    nextGridElement = self:getElementAt(self.selectedGridPos.y, newX)
    -- look for a different UiElement until we wrapped back to our position before the move
    while (not nextGridElement:isSelectable() and not acceptPlaceholders) or (selectedGridElement == nextGridElement and newX ~= self.selectedGridPos.x) do
      newX = wrap(self.activeArea.x1, newX + direction.x, self.activeArea.x2)
      nextGridElement = self:getElementAt(self.selectedGridPos.y, newX)
      if self.selectedGridPos.x == newX then
        -- if we get here that means we're looping in an empty column
        -- accept placeholders so the cursor can get back into legal area
        acceptPlaceholders = true
        newX = wrap(self.activeArea.x1, newX + direction.x, self.activeArea.x2)
        nextGridElement = self:getElementAt(self.selectedGridPos.y, newX)
      end
    end
    if nextGridElement == selectedGridElement then
      -- this must be the only UiElement in this column, abort here
      self:updatePosition(self.selectedGridPos.x, self.selectedGridPos.y, false)
    else
      -- new UiElement was found!
      self:updatePosition(newX, self.selectedGridPos.y, false)
    end
  else
    local newY = wrap(self.activeArea.y1, self.selectedGridPos.y + direction.y, self.activeArea.y2)
    nextGridElement = self:getElementAt(newY,self.selectedGridPos.x)
    -- look for a different UiElement until we wrapped back to our position before the move
    while (not nextGridElement:isSelectable() and not acceptPlaceholders) or (selectedGridElement == nextGridElement and newY ~= self.selectedGridPos.y) do
      newY = wrap(self.activeArea.y1, newY + direction.y, self.activeArea.y2)
      nextGridElement = self:getElementAt(newY,self.selectedGridPos.x)
      if self.selectedGridPos.y == newY then
        -- if we get here that means we're looping in an empty column
        -- accept placeholders so the cursor can get back into legal area
        acceptPlaceholders = true
        newY = wrap(self.activeArea.y1, newY + direction.y, self.activeArea.y2)
        nextGridElement = self:getElementAt(newY,self.selectedGridPos.x)
        break
      end
    end
    if nextGridElement == selectedGridElement then
      -- this must be the only UiElement in this row, abort here
      self:updatePosition(self.selectedGridPos.x, self.selectedGridPos.y, false)
    else
      -- new UiElement was found!
      self:updatePosition(self.selectedGridPos.x, newY, false)
    end
  end
end

function GridCursor:onMove(moved)

end

function GridCursor:setRapidBlinking(rapid)
  self.rapidBlinking = rapid
end

---@return boolean # if the cursor's player plays by touch, which acts on what it touches and needs no cursor
function GridCursor:isPlayerUsingTouch()
  local inputConfiguration = self.player.inputConfiguration
  return inputConfiguration ~= nil and inputConfiguration.deviceType == "touch"
end

function GridCursor:drawSelf()
  if self.target and not self:isPlayerUsingTouch() then
    self.drawClock = self.drawClock + 1
    local cursorFrame
    local drawThisFrame
    if self.rapidBlinking then
      cursorFrame = 1
      drawThisFrame  = (math.floor(self.drawClock / self.blinkFrequency) + (self.player.playerNumber or 1)) % 2 + 1 == (self.player.playerNumber or 1)
    else
      cursorFrame = (math.floor(self.drawClock / 8) + (self.player.playerNumber or 1)) % 2 + 1
      drawThisFrame = true
    end

    local image = self.frameImages[cursorFrame]
    local element = self:getElementAt(self.selectedGridPos.y, self.selectedGridPos.x)
    local topLevelElement = self.target:getElementAt(self.selectedGridPos.y, self.selectedGridPos.x)
    local x, y
    if element == topLevelElement then
      x = (element.gridOriginX - 1) * self.target.unitSize
      y = (element.gridOriginY - 1) * self.target.unitSize
    else
      -- we're in a subgrid!
      x = (topLevelElement.gridOriginX + element.gridOriginX - 2) * self.target.unitSize
      y = (topLevelElement.gridOriginY + element.gridOriginY - 2) * self.target.unitSize
    end
    if drawThisFrame then
      GraphicsUtil.drawQuad(image, self.quads.left, x, y, 0, self.imageScale, self.imageScale)
      GraphicsUtil.drawQuad(image, self.quads.right, x + element.layoutRect.width + self.target.unitMargin * 2 - self.imageWidth * self.imageScale / 2, y, 0, self.imageScale, self.imageScale)
    end
  end
end

---A direction nothing below used moves the cursor. A select nothing below used does nothing on a cell with content, and
---a back is left to the back action the cursor's scene gives it.
---@param inputSource InputSource
---@param dt number
---@return boolean
function GridCursor:handlePress(inputSource, dt)
  if not self.target then
    return false
  end
  for _, directionPress in ipairs(DIRECTION_PRESSES) do
    if inputSource:isPressedOrRepeating(directionPress.press) then
      self:move(directionPress.direction)
      return true
    end
  end
  if self.focusedChild[inputSource] and inputSource:isPressed(UIKeyPress.SELECT) then
    self:playCancelSfx()
    return true
  end
  return false
end

function GridCursor:onDetach()
  if self.target then
    self:setTarget()
  end
end

function GridCursor:trap(trap)
  if not self.trapped and trap then
    self.untrappedActiveArea = self.activeArea
    self.activeArea =  {x1 = self.selectedGridPos.x, y1 = self.selectedGridPos.y,
                        x2 = self.selectedGridPos.x, y2 = self.selectedGridPos.y}
    self.trapped = true
  elseif self.trapped and not trap then
    self.activeArea = self.untrappedActiveArea
    self.trapped = false
  end
end

return GridCursor
