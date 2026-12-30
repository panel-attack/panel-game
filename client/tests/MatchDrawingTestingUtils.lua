local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local StackLayout = require("client.src.graphics.StackLayout")
local tableUtils = require("common.lib.tableUtils")
local Telegraph = require("client.src.graphics.Telegraph")

-- Watches what is drawn of a match, and where its elements are
local MatchDrawingTestingUtils = {}

-- Leaves out the drawing that needs a character's pictures, which these matches don't load.
---@param match ClientMatch
---@return integer[] draws how often each stack was drawn since
function MatchDrawingTestingUtils.skipDrawingOfCharacters(match)
  local draws = {}
  for i, stack in ipairs(match.stacks) do
    draws[i] = 0
    stack.render = function()
      draws[i] = draws[i] + 1
    end
  end
  return draws
end

-- Returns the labels an element shows, after an update and a layout as every frame has
---@param root UiElement
---@return Label[]
function MatchDrawingTestingUtils.getShownLabels(root)
  root:update(0)
  root:getRoot():layOut()
  local labels = MatchDrawingTestingUtils.findElements(root, "Label")
  return tableUtils.filter(labels, function(label)
    local element = label
    while element ~= root and element.isVisible do
      element = element.parent
    end
    return element.isVisible
  end)
end

-- Counts the texts an element shows
---@param root UiElement
---@return table<string, integer>
function MatchDrawingTestingUtils.countShownTexts(root)
  local counts = {}
  for _, label in ipairs(MatchDrawingTestingUtils.getShownLabels(root)) do
    counts[label.shownText] = (counts[label.shownText] or 0) + 1
  end
  return counts
end

-- Returns the label that shows each text
---@param root UiElement
---@return table<string, Label>
function MatchDrawingTestingUtils.getLabelsByText(root)
  local labels = {}
  for _, label in ipairs(MatchDrawingTestingUtils.getShownLabels(root)) do
    labels[label.shownText] = label
  end
  return labels
end

-- Returns the elements of a type in the tree of the element
---@param element UiElement
---@param elementType string
---@return UiElement[]
function MatchDrawingTestingUtils.findElements(element, elementType)
  local found = {}
  if element.TYPE == elementType then
    found[1] = element
  end
  for _, child in ipairs(element.children) do
    tableUtils.appendToList(found, MatchDrawingTestingUtils.findElements(child, elementType))
  end
  return found
end

---@class ScreenArea
---@field name string
---@field left number
---@field right number
---@field top number
---@field bottom number

-- Returns where on screen an element is, named by its type
---@param element UiElement
---@return ScreenArea
function MatchDrawingTestingUtils.getScreenArea(element)
  local x, y = element:getScreenPos()
  local rect = element.layoutRect
  return {name = element.TYPE, left = x, right = x + rect.width, top = y, bottom = y + rect.height}
end

-- Fails if a text reaches out of the element or is cut off
---@param element UiElement after a layout
---@param situation string
function MatchDrawingTestingUtils.checkTextsFit(element, situation)
  local area = MatchDrawingTestingUtils.getScreenArea(element)
  for _, label in ipairs(MatchDrawingTestingUtils.findElements(element, "Label")) do
    local labelArea = MatchDrawingTestingUtils.getScreenArea(label)
    assert(labelArea.left >= area.left and labelArea.right <= area.right, label.shownText .. " is too wide " .. situation)
    assert(labelArea.top >= area.top and labelArea.bottom <= area.bottom, label.shownText .. " is too high " .. situation)
    assert(not label.isCut, label.shownText .. " is cut off " .. situation)
  end
end

-- Fails if the shapes of a number's digits aren't in the middle of the area, by more than a point
---@param label NumberLabel
---@param area ScreenArea
---@param checksAcross boolean whether they have to be in the middle of its width too, not only of its height
function MatchDrawingTestingUtils.checkDigitsAreInTheMiddle(label, area, checksAcross)
  local screenX, screenY = label:getScreenPos()
  local shiftX, shiftY = label:getTextShift()
  local inkX, inkY = GraphicsUtil.getTextInkCenter(label.drawable:getFont(), label.shownText)
  local offY = screenY + math.round(label.paddingTop) + shiftY + inkY - (area.top + area.bottom) / 2
  assert(math.abs(offY) <= 1, label.shownText .. " is " .. offY .. " points off the middle of the height")
  if checksAcross then
    local offX = screenX + math.round(label:getTextX()) + shiftX + inkX - (area.left + area.right) / 2
    assert(math.abs(offX) <= 1, label.shownText .. " is " .. offX .. " points off the middle of the width")
  end
end

-- Returns the area on screen of the telegraph above the match's first stack
---@param match ClientMatch
---@return ScreenArea
function MatchDrawingTestingUtils.getTelegraphArea(match)
  local stack = match.stacks[1]
  local right = (Telegraph:telegraphRenderXPosition(stack, 0) + 26) * stack.gfxScale
  return {name = "telegraph", left = 0, right = right, top = 0, bottom = StackLayout.USUAL_Y}
end

-- Fails if two of the areas overlap or one is partly outside of the canvas
---@param areas ScreenArea[]
---@param width number of the canvas
---@param height number of the canvas
---@param situation string
function MatchDrawingTestingUtils.checkNoneOverlapOrLeaveTheCanvas(areas, width, height, situation)
  for i, area in ipairs(areas) do
    assert(area.left >= 0 and area.right <= width and area.top >= 0 and area.bottom <= height,
           "a " .. area.name .. " leaves the canvas with " .. situation)
    for j = i + 1, #areas do
      local other = areas[j]
      local isOverlappingAcross = area.left < other.right and other.left < area.right
      local isOverlappingDown = area.top < other.bottom and other.top < area.bottom
      assert(not (isOverlappingAcross and isOverlappingDown), "a " .. area.name .. " and a " .. other.name .. " overlap with " .. situation)
    end
  end
end

-- Fails if the win counts of two teams cover the time or the telegraph, or don't grow with the first player's wins
---@param match ClientMatch
---@param root UiElement of the match's plates
function MatchDrawingTestingUtils.checkWinCountsBesideTheTime(match, root)
  local narrowWidth
  for _, winCount in ipairs({0, 12345678}) do
    match.players[1]:setWinCount(winCount)
    root:getRoot():layOut()
    local plates = MatchDrawingTestingUtils.findElements(root, "WinCountPlate")
    assert(#plates == 2)
    local areas = tableUtils.map(plates, MatchDrawingTestingUtils.getScreenArea)
    local width = areas[1].right - areas[1].left
    areas[3] = MatchDrawingTestingUtils.getScreenArea(MatchDrawingTestingUtils.findElements(root, "TimePlate")[1])
    areas[4] = MatchDrawingTestingUtils.getTelegraphArea(match)
    MatchDrawingTestingUtils.checkNoneOverlapOrLeaveTheCanvas(areas, consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, winCount .. " wins")
    assert(narrowWidth == nil or width > narrowWidth, "the plate doesn't grow with the win count")
    narrowWidth = width
  end
end

return MatchDrawingTestingUtils
