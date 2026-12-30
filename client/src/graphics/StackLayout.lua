-- The size a stack usually has, as in a match of up to two, and where below a stack its health is.
---@class StackLayout
---@field BOARD_WIDTH integer of a stack's frame at a gfxScale of 1
---@field MULTIBAR_WIDTH integer of the room for the multibar beside a stack, at a gfxScale of 1
---@field HEALTH_Y integer how far below the top of a stack its health starts: the panels and the edge of the wall stay uncovered
---@field HEALTH_AREA_HEIGHT integer of the health of a stack, at a gfxScale of 1
---@field USUAL_Y integer how far down a stack of the usual size is, with room for its telegraph above and its health below
---@field USUAL_SCALE integer the gfxScale of a stack of the usual size
local StackLayout = {}

StackLayout.BOARD_WIDTH = 104
StackLayout.MULTIBAR_WIDTH = 13
StackLayout.HEALTH_Y = 200
StackLayout.HEALTH_AREA_HEIGHT = 21
StackLayout.USUAL_Y = 55
StackLayout.USUAL_SCALE = 3

-- Returns the size of the area below a stack that its health is drawn in
---@param scale number the gfxScale of a stack with its health across it and its multibar
---@return number width
---@return number height
function StackLayout.getHealthAreaSize(scale)
  return (StackLayout.MULTIBAR_WIDTH + StackLayout.BOARD_WIDTH) * scale, StackLayout.HEALTH_AREA_HEIGHT * scale
end

-- Returns where the health of a stack of the usual size is, in canvas units: below the stack and its multibar.
---@param stack ClientStack
---@return {x: number, y: number, width: number, height: number}
function StackLayout.getHealthArea(stack)
  local scale = stack.gfxScale
  local x = stack.frameOriginX * scale
  if stack.mirror_x == 1 then
    x = x - StackLayout.MULTIBAR_WIDTH * scale
  end
  local width, height = StackLayout.getHealthAreaSize(scale)
  return {x = x, y = (stack.frameOriginY + StackLayout.HEALTH_Y) * scale, width = width, height = height}
end

return StackLayout
