-- Draws the runs of parts in an animation that never change into one image per run when it loads, so each frame draws that image
-- instead of every part in it. A run is the still parts drawn one after another between two parts that move or blend differently,
-- so drawing its image in the first part's place keeps the draw order. Fewer parts drawn means less transform work on the CPU and
-- fewer overlapping pixels blended on the GPU, for the memory of the run images.
local GraphicsUtil = require("client.src.graphics.graphics_util")
local tableUtils = require("common.lib.tableUtils")
local consts = require("common.engine.consts")

local AnimationBaker = {}

-- The size of the square a scene is shown in, the longer side of the canvas either way it is turned
local SHOWN_SIDE = math.max(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)

-- Adds the node's parts that can be baked to the last run, or ends it at a part that moves or can't be drawn ahead of time.
-- A part moves when it or a node above it has tracks, siblings a stencil masks with are drawn every frame, and so is a shape or
-- a sliced image, which is drawn over its size in pieces.
---@param node Drawable
---@param moves boolean whether a node above this one moves, or it is masked with by a stencil
---@param runs Drawable[][] the runs so far, the last one still open
local function collectRuns(node, moves, runs)
  moves = moves or #node.animationTracks > 0
  local run = runs[#runs]
  if not moves and node:canBeBaked() then
    run[#run + 1] = node
  elseif node.drawSelf and #run > 0 then
    runs[#runs + 1] = {}
  end
  local childrenMove = moves or tableUtils.trueForAny(node.children, "stencil")
  for _, child in ipairs(node.children) do
    collectRuns(child, childrenMove, runs)
  end
end

-- Returns the runs of still parts that can be baked in draw order, each with at least two parts
---@param drawables Drawable[] the drawables AnimationLoader.loadFromFile built
---@return Drawable[][] runs
function AnimationBaker.findStillRuns(drawables)
  local runs = {{}}
  for _, drawable in ipairs(drawables) do
    collectRuns(drawable, false, runs)
  end
  local longRuns = {}
  for _, run in ipairs(runs) do
    if #run > 1 then
      longRuns[#longRuns + 1] = run
    end
  end
  return longRuns
end

-- Marks every node that draws nothing of its own any more and has nothing under it that does, so drawing can skip it whole, and
-- records each node's parent
---@param node Drawable
---@param parent Drawable?
---@param parents table<Drawable, Drawable?>
---@param isBaked table<Drawable, boolean> the parts drawn into a run image, which draw nothing of their own any more
---@return boolean drawsNothing
local function markSubtreesDrawingNothing(node, parent, parents, isBaked)
  parents[node] = parent
  local drawsNothing = node.drawSelf == nil or isBaked[node] == true
  for _, child in ipairs(node.children) do
    if not markSubtreesDrawingNothing(child, node, parents, isBaked) then
      drawsNothing = false
    end
  end
  node.drawsNothing = drawsNothing
  return drawsNothing
end

-- The part of the canvas a run's image covers
---@class RunArea
---@field x0 number
---@field y0 number
---@field x1 number
---@field y1 number

-- Returns the run's area on the canvas inside the shown area, on whole pixels at the given density, or nil if none of it shows
---@param run Drawable[]
---@param worlds table<Drawable, love.Transform>
---@param scale number
---@return RunArea?
local function runArea(run, worlds, scale)
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, node in ipairs(run) do
    local world = worlds[node]
    local ax, ay = world:transformPoint(0, 0)
    local bx, by = world:transformPoint(node.width, 0)
    local cx, cy = world:transformPoint(0, node.height)
    local dx, dy = world:transformPoint(node.width, node.height)
    x0, y0 = math.min(x0, ax, bx, cx, dx), math.min(y0, ay, by, cy, dy)
    x1, y1 = math.max(x1, ax, bx, cx, dx), math.max(y1, ay, by, cy, dy)
  end
  x0 = math.floor(math.max(0, x0) * scale) / scale
  y0 = math.floor(math.max(0, y0) * scale) / scale
  x1 = math.ceil(math.min(SHOWN_SIDE, x1) * scale) / scale
  y1 = math.ceil(math.min(SHOWN_SIDE, y1) * scale) / scale
  if x1 <= x0 or y1 <= y0 then
    return nil
  end
  return {x0 = x0, y0 = y0, x1 = x1, y1 = y1}
end

-- Draws the run's parts into an image of their area at the given density, one pixel a unit
---@param run Drawable[]
---@param worlds table<Drawable, love.Transform>
---@param scale number
---@param area RunArea
---@return love.Texture
local function drawRun(run, worlds, scale, area)
  local pixelWidth = math.round((area.x1 - area.x0) * scale)
  local pixelHeight = math.round((area.y1 - area.y0) * scale)
  -- kept at one pixel a unit and scaled down where it's drawn, as LÖVE rounds an image's size in points to whole points
  return GraphicsUtil.renderToTexture(pixelWidth, pixelHeight, function()
    love.graphics.scale(scale)
    love.graphics.translate(-area.x0, -area.y0)
    for _, node in ipairs(run) do
      local drawSelf = node.drawSelf
      if drawSelf then
        love.graphics.push()
        love.graphics.applyTransform(worlds[node])
        drawSelf(node)
        love.graphics.pop()
      end
    end
  end, 1, love.graphics.getDefaultFilter())
end

-- Returns the highest node above the run's first part that draws nothing else, the node drawn in the run's place
---@param run Drawable[]
---@param parents table<Drawable, Drawable?>
---@return Drawable
local function runAnchor(run, parents)
  local anchor = run[1]
  local parent = parents[anchor]
  while parent and parent.drawsNothing do
    anchor = parent
    parent = parents[anchor]
  end
  return anchor
end

-- Bakes every run of still parts into an image drawn in the run's place, taking the parts' own images off them so they aren't drawn.
-- Runs are baked at the density the scene is drawn at, as a coarser image drawn larger blurs edges its parts drew sharp, and only as
-- far as the shown area, as nothing still moves into it.
---@param drawables Drawable[] the drawables AnimationLoader.loadFromFile built
---@param worlds table<Drawable, love.Transform> each node's transform on the canvas
---@param scale number the density the scene is drawn at
function AnimationBaker.bake(drawables, worlds, scale)
  local baked = {}
  local isBaked = {}
  for _, run in ipairs(AnimationBaker.findStillRuns(drawables)) do
    local area = runArea(run, worlds, scale)
    if area then
      baked[#baked + 1] = {run = run, texture = drawRun(run, worlds, scale, area), x = area.x0, y = area.y0}
    end
    for _, node in ipairs(run) do
      node.texture = nil
      isBaked[node] = true
    end
  end
  local parents = {}
  for _, drawable in ipairs(drawables) do
    markSubtreesDrawingNothing(drawable, nil, parents, isBaked)
  end
  local identity = love.math.newTransform()
  for _, image in ipairs(baked) do
    local anchor = runAnchor(image.run, parents)
    anchor.bakedRun = {
      texture = image.texture,
      -- drawn under the anchor's parent's transform, so that is undone to place the image on the canvas
      transform = (worlds[parents[anchor]] or identity):inverse():translate(image.x, image.y):scale(1 / scale)
    }
  end
end

return AnimationBaker
