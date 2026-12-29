local class = require("common.lib.class")
local PanelGenerator = require("common.engine.PanelGenerator")
require("common.lib.util")
table.new = require("table.new")

---@class GeneratorSource : PanelSource
---@field seed integer
---@field shockEnabled boolean
---@field panelGenerator PanelGenerator
---@field garbagePanelGenerator PanelGenerator
---@overload fun(seed: integer, shockEnabled: boolean): GeneratorSource
local GeneratorSource = class(
---@param self GeneratorSource
---@param seed integer
---@param shockEnabled boolean
function(self, seed, shockEnabled)
  self.seed = seed
  self.shockEnabled = shockEnabled
  self.panelBuffer = ""
  self.garbagePanelBuffer = ""
end)

GeneratorSource.TYPE = "GeneratorSource"

---@return ReplayPanelSource
function GeneratorSource:toReplaySource()
  return {
    sourceType = 3,
    seed = self.seed,
    shockEnabled = self.shockEnabled,
  }
end

function GeneratorSource:getStartingBoardHeight(stack)
  return 7
end

---@param stack Stack
---@return string startingBoard
function GeneratorSource:generateStartingBoard(stack)
  local maxStartingHeight = self:getStartingBoardHeight(stack)
  for i = 1, maxStartingHeight do
    self:growPanelBuffer(stack)
  end

  local startingBoardArray = procat(self.panelBuffer)
  self.panelBuffer = ""
  local columnHeights = {}
  for column = 1, stack.width do
    columnHeights[column] = maxStartingHeight
  end

  -- empty the tops of random columns for a non-uniform starting board
  local toRemove = 2 * stack.width
  while toRemove > 0 do
    local column = self.panelGenerator:random(1, stack.width)
    if columnHeights[column] > 0 then
      -- the buffer's first row is the top row of the board
      local topRow = maxStartingHeight - columnHeights[column] + 1
      startingBoardArray[column + stack.width * (topRow - 1)] = "0"
      columnHeights[column] = columnHeights[column] - 1
      toRemove = toRemove - 1
    end
  end

  return table.concat(startingBoardArray)
end

---@param stack Stack
---@return string newPanels
function GeneratorSource:generateGarbagePanels(stack)
  local lastRow = self.garbagePanelBuffer:sub(-stack.width)
  local newPanels = ""

  for i = 1, 20 do
    local newRow = self.garbagePanelGenerator:generatePanels(stack.width, stack.levelData.colors, lastRow)
    newPanels = newPanels .. newRow
    lastRow = newRow
  end

  return newPanels
end

---@param rowString string
---@param metalPanelCount integer
---@return integer[] colorArray
local function convertMetalPanels(rowString, metalPanelCount)
  local colors = table.new(rowString:len(), 0)

  for i = 1, rowString:len() do
    local colorString = rowString:sub(i, i)
    local color = 0
    if tonumber(colorString) then
      color = colorString + 0
    elseif colorString >= "A" and colorString <= "Z" then
      if metalPanelCount > 0 then
        color = 8
      else
        color = PanelGenerator.PANEL_COLOR_TO_NUMBER[colorString]
      end
    elseif colorString >= "a" and colorString <= "z" then
      if metalPanelCount > 1 then
        color = 8
      else
        color = PanelGenerator.PANEL_COLOR_TO_NUMBER[colorString]
      end
    end
    colors[i] = tonumber(color)
  end

  return colors
end

local counts = {0, 0, 0, 0, 0, 0, 0, 0, 0}

---@param rowString string
---@return boolean
local function isBadRow(rowString)
  for i = 1, #counts do
    counts[i] = 0
  end

  for i = 1, rowString:len() do
    local color = tonumber(rowString:sub(i, i))
    ---@cast color -nil
    counts[color] = counts[color] + 1
  end

  for color, count in ipairs(counts) do
    if count ~= 0 and count ~= 2 then
      return false
    end
  end

  return true
end

---@param stack Stack
function GeneratorSource:growPanelBuffer(stack)
  local lastRow = self.panelBuffer:sub(-stack.width)
  local newPanels

  while newPanels == nil or isBadRow(newPanels) do
    newPanels = self.panelGenerator:generatePanels(stack.width, stack.levelData.colors, lastRow)
  end

  if self.shockEnabled then
    newPanels = self.panelGenerator:assignMetalLocations(newPanels, lastRow)
  end

  self.panelBuffer = self.panelBuffer .. newPanels
end

---@param stack Stack
---@param row integer
---@return Panel[] panelRow
function GeneratorSource:createNewRow(stack, row)
  if string.len(self.panelBuffer) <= 2 * stack.width then
    self:growPanelBuffer(stack)
  end

  local metalPanelsThisRow = 0
  if self.shockEnabled then
    -- a new row takes at most two of the queued shock panels
    if stack.metalPanelsQueued > 3 then
      stack.metalPanelsQueued = stack.metalPanelsQueued - 2
      metalPanelsThisRow = 2
    elseif stack.metalPanelsQueued > 0 then
      stack.metalPanelsQueued = stack.metalPanelsQueued - 1
      metalPanelsThisRow = 1
    end
  end

  local colors = convertMetalPanels(self.panelBuffer:sub(1, stack.width), metalPanelsThisRow)
  self.panelBuffer = self.panelBuffer:sub(stack.width + 1)

  for col = 1, stack.width do
    local panel = stack:createPanelAt(row, col)
    panel.color = colors[col]
    panel.state = "dimmed"
  end

  return stack.panels[row]
end

---@param stack Stack
---@return string
function GeneratorSource:getGarbagePanelRowString(stack)
  if string.len(self.garbagePanelBuffer) <= 10 * stack.width then
    self.garbagePanelBuffer = self.garbagePanelBuffer .. self:generateGarbagePanels(stack)
  end
  local garbagePanelRow = self.garbagePanelBuffer:sub(1, stack.width)
  self.garbagePanelBuffer = self.garbagePanelBuffer:sub(stack.width + 1)
  return garbagePanelRow
end

-- a generator never runs out of panels
---@return boolean
function GeneratorSource:hasQueuedPanels()
  return true
end

-- creates a standalone clone that uses the Stack's level data settings
---@param stack Stack
---@return GeneratorSource
function GeneratorSource:clone(stack)
  local source = GeneratorSource(self.seed, self.shockEnabled)
  source.panelGenerator = PanelGenerator(self.seed, stack.levelData.adjacentDenialFrequency)
  source.garbagePanelGenerator = PanelGenerator(math.floor((self.seed + 5) / 2), 1)
  if self.panelGenerator then
    source.panelGenerator:setState(self.panelGenerator:getState())
  end
  if self.garbagePanelGenerator then
    source.garbagePanelGenerator:setState(self.garbagePanelGenerator:getState())
  end
  if self.panelBuffer:len() > 0 then
    source.panelBuffer = self.panelBuffer
  else
    source.panelBuffer = source:generateStartingBoard(stack)
  end

  source.garbagePanelBuffer = self.garbagePanelBuffer
  return source
end

-- writes the panel buffers and the state of both panel generators into copy
---@param copy table
function GeneratorSource:saveIntoRollbackCopy(copy)
  GeneratorSource.transferStateVariables(copy, self)
  copy.panelGenState = self.panelGenerator:getState()
  copy.garbagePanelGenState = self.garbagePanelGenerator:getState()
  copy.adjacentAccepted = self.panelGenerator.adjacentAccepted
  copy.adjacentDenied = self.panelGenerator.adjacentDenied
end

-- restores the panel buffers and the state of both panel generators from copy
---@param copy table
---@param clock integer
---@param isRewind boolean
function GeneratorSource:restoreFromRollbackCopy(copy, clock, isRewind)
  GeneratorSource.transferStateVariables(self, copy)
  self.panelGenerator:setState(copy.panelGenState)
  self.garbagePanelGenerator:setState(copy.garbagePanelGenState)
  self.panelGenerator.adjacentAccepted = copy.adjacentAccepted
  self.panelGenerator.adjacentDenied = copy.adjacentDenied
end

-- transfers the panel buffers from source to destination (bidirectional)
---@param destination GeneratorSource|table
---@param source GeneratorSource|table
function GeneratorSource.transferStateVariables(destination, source)
  destination.panelBuffer = source.panelBuffer
  destination.garbagePanelBuffer = source.garbagePanelBuffer
end

return GeneratorSource