local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local BackingPanel = require(PATH .. ".BackingPanel")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local StackCell = require(PATH .. ".StackCell")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local HIDDEN_STACK_COUNT_FONT_SIZE = 30
local GROWING = {horizontal = Layout.GROW, vertical = Layout.GROW}

---@class StackGridElementOptions : UiElementOptions
---@field match ClientMatch
---@field grid StackGrid
---@field stacks ClientStack[] in the order of the grid's groups
---@field hiddenStackCount integer how many more stacks there are, which the grid has one more place for together
---@field hasUsualPlates boolean? whether the stacks have plates as in a match of two, which are added once they have their places
---@field createWinCountPlate fun(stack: ClientStack): WinCountPlate? for the team of the stack

-- The stacks of a team that are in one row of a grid
---@class StackGroup
---@field stacks ClientStack[]
---@field winCountPlate WinCountPlate? above them

-- Stacks in rows, with as much free room above each row as below it
---@class StackGridElement : UiElement
---@field match ClientMatch
---@field grid StackGrid
---@field hasUsualPlates boolean
---@field cells table<ClientStack, StackCell>
---@field groups StackGroup[] from the top down
---@field hiddenStacksPlate BackingPanel? in the last place, nil if the grid has a place for every stack
---@field hiddenStackCountLabel Label?
---@overload fun(options: StackGridElementOptions): StackGridElement
local StackGridElement = class(
---@param self StackGridElement
---@param options StackGridElementOptions
function(self, options)
  self.match = options.match
  self.hasUsualPlates = options.hasUsualPlates == true
  self.grid = options.grid
  self.cells = {}
  self.groups = {}
  self:setLayoutRule("sizing", GROWING)
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", Layout.CENTER_HORIZONTALLY)

  local sizes = self.grid.sizes
  local nextIndex = 1
  for i, row in ipairs(self.grid.rows) do
    local rules = {childGap = sizes.stackGap + sizes.groupGap}
    if i > 1 and row.startsGroup then
      rules.padding = {top = sizes.groupGap}
    end
    local rowElement = UiElement({layoutRules = rules})
    for _, stackCount in ipairs(row.stackCounts) do
      if nextIndex > #options.stacks then
        rowElement:addChild(self:createHiddenStacksCell(options.hiddenStackCount))
      else
        local stacks = {unpack(options.stacks, nextIndex, nextIndex + stackCount - 1)}
        rowElement:addChild(self:createGroup(stacks, options.createWinCountPlate(stacks[1])))
      end
      nextIndex = nextIndex + stackCount
    end
    self:addChild(UiElement({layoutRules = {sizing = GROWING}}))
    self:addChild(rowElement)
    self:addChild(UiElement({layoutRules = {sizing = GROWING}}))
  end
end, UiElement)

StackGridElement.TYPE = "StackGridElement"

-- Creates the cells of the stacks of one team in a row, with room for its win count above them.
---@param stacks ClientStack[]
---@param winCountPlate WinCountPlate?
---@return UiElement
function StackGridElement:createGroup(stacks, winCountPlate)
  local sizes = self.grid.sizes
  local winCountRoom = UiElement({
    layoutRules = {
      sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(sizes.winCountHeight)},
      childAlignment = Layout.CENTER_HORIZONTALLY
    }
  })
  if winCountPlate then
    winCountRoom:addChild(winCountPlate)
  end
  local cells = UiElement({layoutRules = {childGap = sizes.stackGap}})
  for _, stack in ipairs(stacks) do
    stack.gfxScale = sizes.scale
    self.cells[stack] = StackCell({stack = stack, match = self.match, sizes = sizes, hasUsualPlate = self.hasUsualPlates})
    cells:addChild(self.cells[stack])
  end
  self.groups[#self.groups + 1] = {stacks = stacks, winCountPlate = winCountPlate}
  local groupElement = UiElement({layoutRules = {layoutDirection = "topToBottom"}})
  groupElement:addChild(winCountRoom)
  groupElement:addChild(cells)
  return groupElement
end

-- Creates a plate as large as a stack with how many stacks there are besides those in the grid.
---@param hiddenStackCount integer
---@return UiElement
function StackGridElement:createHiddenStacksCell(hiddenStackCount)
  local sizes = self.grid.sizes
  self.hiddenStackCountLabel = Label({
    text = "",
    translate = false,
    fontSize = math.floor(HIDDEN_STACK_COUNT_FONT_SIZE * sizes.scale),
    shrinksToFit = true,
    textAlign = "center",
    layoutRules = {sizing = {horizontal = Layout.GROW}}
  }, Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL)
  local hiddenStacksPlate = BackingPanel({
    layoutRules = {
      sizing = Layout.fixedSize(sizes.multibarWidth + sizes.stackWidth, sizes.stackHeight + sizes.healthHeight),
      childAlignment = Layout.CENTER_VERTICALLY
    }
  })
  hiddenStacksPlate:addChild(self.hiddenStackCountLabel)
  self.hiddenStacksPlate = hiddenStacksPlate
  self:setHiddenStackCount(hiddenStackCount)
  local cell = UiElement({layoutRules = {padding = {top = sizes.winCountHeight + sizes.telegraphHeight}}})
  cell:addChild(hiddenStacksPlate)
  return cell
end

-- Writes how many stacks there are besides those in the grid, nothing if there are none anymore
---@param count integer
function StackGridElement:setHiddenStackCount(count)
  local plate, label = self.hiddenStacksPlate, self.hiddenStackCountLabel
  if plate and label then
    plate:setVisibility(count > 0)
    label:setText("+" .. count)
  end
end

-- Moves the stacks to their cells, and those without one to the plate that counts them, where their attacks fly to and from. The
-- grid is laid out by now.
---@param hiddenStacks ClientStack[]
function StackGridElement:moveStacks(hiddenStacks)
  for stack, cell in pairs(self.cells) do
    stack:moveToPosition(cell:getScreenPosOfStack())
  end
  local hiddenStacksPlate = self.hiddenStacksPlate
  if hiddenStacksPlate then
    for _, stack in ipairs(hiddenStacks) do
      stack.gfxScale = self.grid.sizes.scale
      stack:moveToPosition(hiddenStacksPlate:getScreenPos())
    end
  end
end

return StackGridElement
