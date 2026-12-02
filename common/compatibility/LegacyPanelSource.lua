local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local LegacyPanelGenerator = require("common.compatibility.LegacyPanelGenerator")
require("common.lib.util")

---@class LegacyPanelSource : PanelSource
---@field seed integer
---@field allowAdjacentColors boolean
---@field allowAdjacentColorsOnStartingBoard boolean
---@field shockEnabled boolean
---@field panelGenCount integer How many times the panelBuffer was extended; relevant to keep PRNG deterministic for replays
---@field garbageGenCount integer How many times the garbagePanelBuffer was extended; relevant to keep PRNG deterministic for replays
---@overload fun(seed: integer, shockEnabled: boolean): LegacyPanelSource
local LegacyPanelSource = class(
---@param self LegacyPanelSource
---@param seed integer
---@param shockEnabled boolean
function(self, seed, shockEnabled)
  self.seed = seed
  self.panelBuffer = ""
  self.garbagePanelBuffer = ""
  self.panelGenCount = 0
  self.garbageGenCount = 0
  self.allowAdjacentColors = false
  self.allowAdjacentColorsOnStartingBoard = false
  self.shockEnabled = shockEnabled
end)

LegacyPanelSource.TYPE = "LegacyPanelSource"

---@return ReplayPanelSource
function LegacyPanelSource:toReplaySource()
  return {
    sourceType = 1,
    seed = self.seed,
    allowAdjacentColors = self.allowAdjacentColors,
    allowAdjacentColorsOnStartingBoard = self.allowAdjacentColorsOnStartingBoard,
    shockEnabled = self.shockEnabled
  }
end

---@param allow boolean
function LegacyPanelSource:setAllowAdjacentColorsOnStartingBoard(allow)
  self.allowAdjacentColorsOnStartingBoard = allow
end

function LegacyPanelSource:getStartingBoardHeight(stack)
  return 7
end

---@param stack Stack
---@return string
function LegacyPanelSource:generateStartingBoard(stack)
  LegacyPanelGenerator:setSeed(self.seed + self.panelGenCount)

  local ret = LegacyPanelGenerator.privateGeneratePanels(self:getStartingBoardHeight(stack), stack.width, stack.levelData.colors, self.panelBuffer, not self.allowAdjacentColorsOnStartingBoard)
  -- technically there can never be metal on the starting board but we need to call it to advance the RNG (compatibility)
  ret = LegacyPanelGenerator.assignMetalLocations(ret, stack.width)

  self.panelGenCount = self.panelGenCount + 1

  -- the column indexing below expects an empty row above the generated rows, it is cut off again at the end
  ret = string.rep("0", stack.width) .. ret
  -- empty the tops of random columns for a non-uniform starting board
  local returnArray = procat(ret)
  local maxStartingHeight = 7
  local height = tableUtils.map(procat(string.rep(maxStartingHeight, stack.width)), function(s) return tonumber(s) end)
  local to_remove = 2 * stack.width
  while to_remove > 0 do
    local idx = LegacyPanelGenerator:random(1, stack.width) -- pick a random column
    if height[idx] > 0 then
      returnArray[idx + stack.width * (-height[idx] + 8)] = "0" -- delete the topmost panel in this column
      height[idx] = height[idx] - 1
      to_remove = to_remove - 1
    end
  end

  ret = table.concat(returnArray)
  ret = string.sub(ret, stack.width + 1)

  return ret
end

---@param stack Stack
---@return string
function LegacyPanelSource:generatePanels(stack)
  LegacyPanelGenerator:setSeed(self.seed + self.panelGenCount)

  local panelColors = LegacyPanelGenerator.privateGeneratePanels(100, stack.width, stack.levelData.colors, self.panelBuffer, not self.allowAdjacentColors)
  panelColors = LegacyPanelGenerator.assignMetalLocations(panelColors, stack.width)

  self.panelGenCount = self.panelGenCount + 1

  return panelColors
end

---@param stack Stack
---@return string
function LegacyPanelSource:generateGarbagePanels(stack)
  LegacyPanelGenerator:setSeed(self.seed + self.garbageGenCount)
  self.garbageGenCount = self.garbageGenCount + 1
  return LegacyPanelGenerator.privateGeneratePanels(20, stack.width, stack.levelData.colors, self.garbagePanelBuffer, not self.allowAdjacentColors)
end

---@param stack Stack
---@param row integer
---@return Panel[] panelRow
function LegacyPanelSource:createNewRow(stack, row)
  if self.panelGenCount == 0 then
    self.panelBuffer = self:generateStartingBoard(stack)
  else
    if string.len(self.panelBuffer) <= 10 * stack.width then
      self.panelBuffer = self:generatePanels(stack)
    end
  end


  -- assign colors to the new row 0
  local metal_panels_this_row = 0
  if self.shockEnabled then
    if stack.metalPanelsQueued > 3 then
      stack.metalPanelsQueued = stack.metalPanelsQueued - 2
      metal_panels_this_row = 2
    elseif stack.metalPanelsQueued > 0 then
      stack.metalPanelsQueued = stack.metalPanelsQueued - 1
      metal_panels_this_row = 1
    end
  end

  for col = 1, stack.width do
    local panel = stack:createPanelAt(row, col)
    local colorString = self.panelBuffer:sub(col, col)
    local color = 0
    if tonumber(colorString) then
      color = colorString + 0
    elseif colorString >= "A" and colorString <= "Z" then
      if metal_panels_this_row > 0 then
        color = 8
      else
        color = LegacyPanelGenerator.PANEL_COLOR_TO_NUMBER[colorString]
      end
    elseif colorString >= "a" and colorString <= "z" then
      if metal_panels_this_row > 1 then
        color = 8
      else
        color = LegacyPanelGenerator.PANEL_COLOR_TO_NUMBER[colorString]
      end
    end
    panel.color = color
    panel.state = "dimmed"
  end

  self.panelBuffer = string.sub(self.panelBuffer, stack.width + 1)

  return stack.panels[row]
end

---@param stack Stack
---@return string
function LegacyPanelSource:getGarbagePanelRowString(stack)
  if string.len(self.garbagePanelBuffer) <= 10 * stack.width then
    -- generateGarbagePanels returns the remaining buffer with the new rows appended, so appending that to the buffer
    -- repeats the up to 10 remaining rows of garbage colors; old replays depend on the repeat
    local newGarbagePanels = self:generateGarbagePanels(stack)
    self.garbagePanelBuffer = self.garbagePanelBuffer .. newGarbagePanels
  end
  local garbagePanelRow = string.sub(self.garbagePanelBuffer, 1, stack.width)
  self.garbagePanelBuffer = string.sub(self.garbagePanelBuffer, stack.width + 1)
  return garbagePanelRow
end

-- a generator never runs out of panels
---@return boolean
function LegacyPanelSource:hasQueuedPanels()
  return true
end

---@param stack Stack
---@return LegacyPanelSource
function LegacyPanelSource:clone(stack)
  local source = LegacyPanelSource(self.seed, self.shockEnabled)
  source.panelBuffer = self.panelBuffer
  source.garbagePanelBuffer = self.garbagePanelBuffer
  source.panelGenCount = self.panelGenCount
  source.garbageGenCount = self.garbageGenCount
  source.allowAdjacentColors = (stack.levelData.adjacentDenialFrequency == 0)
  source.allowAdjacentColorsOnStartingBoard = self.allowAdjacentColorsOnStartingBoard
  return source
end

---Transfers LegacyPanelSource state variables between source and copy (bidirectional)
---@param destination table Destination to write to
---@param source table Source to read from
function LegacyPanelSource.transferStateVariables(destination, source)
  destination.panelBuffer = source.panelBuffer
  destination.garbagePanelBuffer = source.garbagePanelBuffer
  destination.panelGenCount = source.panelGenCount
  destination.garbageGenCount = source.garbageGenCount
end

---Writes the panel buffers and generation counts into copy
---@param copy table
function LegacyPanelSource:saveIntoRollbackCopy(copy)
  LegacyPanelSource.transferStateVariables(copy, self)
end

---Restores the panel buffers and generation counts from copy
---@param copy table
---@param clock integer
---@param isRewind boolean
function LegacyPanelSource:restoreFromRollbackCopy(copy, clock, isRewind)
  LegacyPanelSource.transferStateVariables(self, copy)
end

return LegacyPanelSource