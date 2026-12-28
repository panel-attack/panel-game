local class = require("common.lib.class")
local UiElement = require("client.src.ui.UIElement")
local GraphicsUtil = require("client.src.graphics.graphics_util")

-- Display constants
local BACKGROUND_PADDING = 8
local SEPARATOR_WIDTH = 16

local COLORS = {
  background = {0.05, 0.05, 0.1, 0.75},
  border = {1.0, 0.8, 0.1, 0.4}, -- Bright gold border  
  white = {1, 1, 1, 1}
}

-- Progressive gold color system - gets darker/richer with depth
local function getGoldColorForDepth(depth)
  if depth == 0 then
    return {1.0, 0.9, 0.4, 1.0} -- Bright light gold (root)
  elseif depth == 1 then
    return {1.0, 0.8, 0.2, 1.0} -- Medium gold (first level sets)
  elseif depth == 2 then
    return {0.9, 0.7, 0.1, 1.0} -- Darker gold (second level sets)
  elseif depth == 3 then
    return {0.85, 0.65, 0.075, 1.0} -- Deep gold (third level sets)
  else
    return {0.8, 0.6, 0.05, 1.0} -- Deepest gold (puzzle or deeper levels)
  end
end

---@class PuzzleHierarchyDisplayOptions : UiElementOptions
---@field puzzleSet PuzzleSet
---@field puzzleSetIndices integer[]
---@field puzzleIndex integer?

---@class PuzzleHierarchyDisplay : UiElement
---@field puzzleSet PuzzleSet
---@field puzzleSetIndices integer[]
---@field puzzleIndex integer?
---@field cachedParts table[]
---@field firstShownPart integer the sets before this part are left out to fit a narrow canvas
local PuzzleHierarchyDisplay = class(function(self, options)
  self.puzzleSet = options.puzzleSet
  self.puzzleSetIndices = options.puzzleSetIndices or {}
  self.puzzleIndex = options.puzzleIndex
  self.cachedParts = {}
  self.firstShownPart = 1
  self:buildParts()
end, UiElement)

function PuzzleHierarchyDisplay:buildParts()
  if not self.puzzleSet then
    self.cachedParts = {}
    self:updateDimensions()
    return
  end

  local parts = {}
  local currentSet = self.puzzleSet
  local depth = 0

  parts[#parts + 1] = {
    text = currentSet.localizedSetName or currentSet.setName,
    type = "root",
    depth = depth
  }

  if self.puzzleSetIndices then
    for i = 1, #self.puzzleSetIndices do
      local index = self.puzzleSetIndices[i]
      if currentSet.puzzleSets and currentSet.puzzleSets[index] then
        currentSet = currentSet.puzzleSets[index]
        depth = depth + 1
        parts[#parts + 1] = {
          text = currentSet.localizedSetName or currentSet.setName,
          type = "set",
          depth = depth
        }
      else
        break
      end
    end
  end

  if self.puzzleIndex then
    depth = depth + 1
    parts[#parts + 1] = {
      text = "Puzzle " .. self.puzzleIndex,
      type = "puzzle",
      depth = depth
    }
  end

  self.cachedParts = parts
  self:updateDimensions()
end

-- Leaves out the outermost sets until the rest fits the width, always keeping the puzzle
---@param width number? nil to show every set
function PuzzleHierarchyDisplay:limitWidth(width)
  self.firstShownPart = 1
  while width and self.firstShownPart < #self.cachedParts and self:calculateContentWidth() + 2 * BACKGROUND_PADDING > width do
    self.firstShownPart = self.firstShownPart + 1
  end
  self:updateDimensions()
end

function PuzzleHierarchyDisplay:calculateContentWidth()
  if #self.cachedParts == 0 then
    return 0
  end

  local totalWidth = 0
  ---@type love.Font
  local font = love.graphics.getFont() ---@diagnostic disable-line: assign-type-mismatch

  for i = self.firstShownPart, #self.cachedParts do
    local part = self.cachedParts[i]
    totalWidth = totalWidth + font:getWidth(part.text)

    if i < #self.cachedParts then
      totalWidth = totalWidth + SEPARATOR_WIDTH + 12 -- 6px padding on each side
    end
  end

  return totalWidth
end

-- Sizes the box to fit the hierarchy's text and separators
function PuzzleHierarchyDisplay:updateDimensions()
  local contentWidth = self:calculateContentWidth()
  ---@type love.Font
  local font = love.graphics.getFont() ---@diagnostic disable-line: assign-type-mismatch

  self:setFixedSize(contentWidth + (BACKGROUND_PADDING * 2), font:getHeight() + (BACKGROUND_PADDING * 2))
end

function PuzzleHierarchyDisplay:drawSteampunkSeparator(x, y)
  GraphicsUtil.setColor(COLORS.white)
  local image = themes[config.theme].images.separator
  GraphicsUtil.draw(image, x, y, 0, 1, 1, 0, 0)
end

function PuzzleHierarchyDisplay:drawSelf()
  self:drawHierarchyWithStyling()
end

function PuzzleHierarchyDisplay:drawHierarchyWithStyling()
  if #self.cachedParts == 0 then
    return
  end

  GraphicsUtil.setColor(COLORS.background)
  local width, height = self.layoutRect.width, self.layoutRect.height
  love.graphics.rectangle("fill", 0, 0, width, height)

  GraphicsUtil.setColor(COLORS.border)
  love.graphics.rectangle("line", 0, 0, width, height)

  local contentWidth = self:calculateContentWidth()
  local startX = (width - contentWidth) / 2
  local drawY = BACKGROUND_PADDING
  local xOffset = 0

  for i = self.firstShownPart, #self.cachedParts do
    local part = self.cachedParts[i]
    local goldColor = getGoldColorForDepth(part.depth)
    GraphicsUtil.setColor(goldColor)

    love.graphics.print(part.text, startX + xOffset, drawY)
    ---@type love.Font
    local currentFont = love.graphics.getFont() ---@diagnostic disable-line: assign-type-mismatch
    xOffset = xOffset + currentFont:getWidth(part.text)

    if i < #self.cachedParts then
      xOffset = xOffset + 6 -- Space before separator
      self:drawSteampunkSeparator(startX + xOffset, drawY - 2)
      xOffset = xOffset + SEPARATOR_WIDTH + 6 -- Space after separator
    end
  end

  GraphicsUtil.setColor(COLORS.white)
end

return PuzzleHierarchyDisplay