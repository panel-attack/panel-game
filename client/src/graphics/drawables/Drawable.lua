local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

-- Shader used for clipping using a stencil pass
local alphaDiscardShader = love.graphics.newShader([[
    vec4 effect(vec4 tintColor, Image tex, vec2 texCoord, vec2 screenCoord)
    {
        vec4 pixelColor = Texel(tex, texCoord);

        if (pixelColor.a * tintColor.a <= 0.0)
        {
            discard;
        }

        return vec4(0.0);
    }
]])

-- Reused by every drawable drawn, as applying it copies it onto the graphics transform
local sharedTransform = love.math.newTransform()

-- One node of an animation file as AnimationLoader builds it: where it is in its parent's space, and the children drawn in its own.
-- This class is a container, a node that draws nothing of its own. A class extending it that draws something has a drawSelf
-- method, which draw calls inside the drawable's transform, blend mode and stencil.
-- A class takes only the fields of a node it uses. FIELDS lists the ones it adds to its parent class's, and the loader refuses a
-- node with any other, so no file holds a field that changes nothing.
---@class Drawable
---@field KIND string what an error calls a drawable of the class
---@field FIELDS string[] the fields of a node the class takes on top of its parent class's
---@field DEFAULT_PIVOT string the pivot of a node that gives none
---@field id string?
---@field x number where its anchor is in its parent's space
---@field y number
---@field width number? its size before its scale, nil for a container given none
---@field height number?
---@field rotation number in radians
---@field xScale number
---@field yScale number
---@field anchor string the point of the drawable its position places, see anchorOffset
---@field pivot string the point of the drawable it rotates and scales about
---@field animationTracks table[] its tracks as the animation file writes them
---@field trackStartValues table<string, number>? the value its node gives each property its tracks animate, put back as they start
---@field originalRef string? the id of the node it was a ref to
---@field children Drawable[] drawn after it in its space, in order
---@field fillsParent boolean? whether its size is its parent's, taken again each time it is drawn; set by fillParentUnlessSized
---@field drawSelf (fun(self: Drawable))? draws its own picture at its origin and sets the color for it; a container has none
---@field alpha number? how opaque its own picture is, from 0 to 1, set by readDrawingFields
---@field blendMode string? the LÖVE blend mode its own picture is drawn in, set by readDrawingFields
---@field alphaMode string? the LÖVE alpha mode of its blend mode, set by readDrawingFields
---@field stencil boolean? whether its own picture is drawn only where its siblings before it drew, set by readDrawingFields
---@field texture love.Texture? the image a class that draws one draws, or its atlas page; nil once drawn into a run image
---@field quad love.Quad? the part of the texture a class that draws an image draws, its region of an atlas page for one
---@field bakedRun {texture: love.Texture, transform: love.Transform}? the image of a run of still parts AnimationBaker has it draw first
---@field drawsNothing boolean? set by AnimationBaker when neither it nor anything under it draws any more
---@overload fun(data: table, parent: Drawable?): Drawable
local Drawable = class(
---@param self Drawable
---@param data table the node as the animation file writes it, with no ref left to resolve
function(self, data)
  self.id = data.id
  self.x = data.position and data.position.x or 0
  self.y = data.position and data.position.y or 0
  self.width = data.size and data.size.width
  self.height = data.size and data.size.height
  self.rotation = data.rotation or 0
  self.xScale = data.xScale or 1
  self.yScale = data.yScale or 1
  self.anchor = data.anchor or "topLeft"
  self.pivot = data.pivot or self.DEFAULT_PIVOT
  self.animationTracks = data.animationTracks or {}
  self.originalRef = data.originalRef
  self.children = {}
end)

Drawable.KIND = "container"
-- originalRef is written by the loader, on a node it resolved from a ref
Drawable.FIELDS = {
  "id", "position", "size", "rotation", "xScale", "yScale", "anchor", "pivot", "animationTracks", "children", "originalRef"
}
-- the top left, so a container works without a size
Drawable.DEFAULT_PIVOT = "topLeft"
-- The fields readDrawingFields reads, for the FIELDS of a class that draws something
Drawable.DRAWING_FIELDS = {"alpha", "blendMode", "alphaMode", "stencil"}

-- Returns what an error calls a drawable of the kind with the id
---@param kind string a class's KIND
---@param id string?
---@return string
function Drawable.nameOf(kind, id)
  return kind .. " " .. tostring(id)
end

-- Reads what every drawable with a drawSelf takes from its node: how opaque it is, how it blends and whether its siblings mask it
---@param data table the node as the animation file writes it
function Drawable:readDrawingFields(data)
  self.alpha = data.alpha or 1
  self.blendMode = data.blendMode or "alpha"
  self.alphaMode = data.alphaMode or "alphamultiply"
  self.stencil = data.stencil == true
end

-- For a drawable drawn over its size: with no size on its node it fills its parent from now on, so its size is the parent's, and
-- follows it when the parent's changes. Errors if the size lacks a width or a height, or there is no size and no parent with one.
---@param size {width: number?, height: number?}? the size as the drawable's node writes it
---@param parent Drawable? the drawable it is a child of
function Drawable:fillParentUnlessSized(size, parent)
  local name = Drawable.nameOf(self.KIND, self.id)
  if size then
    if not (size.width and size.height) then
      local missing = size.width and "height" or "width"
      error("The " .. name .. " has a size without a " .. missing .. ", give both or no size to fill its parent")
    end
    return
  end
  if not (parent and parent.width and parent.height) then
    error("The " .. name .. " has no size, so it fills its parent, but it has no parent with a size")
  end
  self.fillsParent = true
  self.width, self.height = parent.width, parent.height
end

-- Returns how far the anchor's point is from the drawable's top left corner
---@param anchor string
---@return number x
---@return number y
function Drawable:anchorOffset(anchor)
  if anchor == "topLeft" then
    return 0, 0
  end

  local w, h = self.width, self.height

  if anchor == "topCenter" then
    return w/2, 0
  elseif anchor == "topRight" then
    return w, 0
  elseif anchor == "centerLeft" then
    return 0, h/2
  elseif anchor == "center" then
    return w/2, h/2
  elseif anchor == "centerRight" then
    return w, h/2
  elseif anchor == "bottomLeft" then
    return 0, h
  elseif anchor == "bottomCenter" then
    return w/2, h
  elseif anchor == "bottomRight" then
    return w, h
  else
    return 0, 0
  end
end

-- Returns where the drawable's top left corner is in its parent's space before its rotation and scale, then those
---@return number x
---@return number y
---@return number rotation
---@return number xScale
---@return number yScale
function Drawable:objectTransform()
  local ax, ay = self:anchorOffset(self.anchor)
  return self.x - ax, self.y - ay, self.rotation, self.xScale, self.yScale
end

-- Sets the transform to the drawable's position, anchor, rotation and scale about its pivot, from its parent's space into its own.
-- LÖVE builds it in one call, where translating, rotating and scaling one step at a time would take five.
---@param transform love.Transform
---@return love.Transform transform
function Drawable:writeTransformTo(transform)
  local px, py = self:anchorOffset(self.pivot)
  local wx, wy, wrot, xScale, yScale = self:objectTransform()
  return transform:setTransformation(wx + px, wy + py, wrot, xScale, yScale, px, py)
end

-- Returns whether drawing the drawable into an image ahead of time and drawing that image later looks the same, so AnimationBaker
-- can draw it into a run image
---@return boolean
function Drawable:canBeBaked()
  return false
end

-- Draws the parent's children before the drawable as a mask: every pixel one of them draws
---@param parent Drawable
---@param drawable Drawable
local function drawSiblingsBefore(parent, drawable)
  love.graphics.setShader(alphaDiscardShader)
  for _, sibling in ipairs(parent.children) do
    if sibling == drawable then
      break
    end
    sibling:draw()
  end
  love.graphics.setShader()
end

-- Draws the drawable's own picture in its blend mode, which it resets, only where its siblings before it drew if it uses a stencil,
-- inside any clip already open
---@param drawable Drawable a drawable with a drawSelf
---@param parent Drawable?
local function drawSelfBlendedAndMasked(drawable, parent)
  local usesStencil = drawable.stencil
  local usesBlendAlphaMode = not GraphicsUtil.isDefaultBlendMode(drawable.blendMode, drawable.alphaMode)

  if usesStencil then
    assert(parent, "To use a stencil you need siblings")
    GraphicsUtil.clipStack:pushShape(drawSiblingsBefore, parent, drawable)
  end

  if usesBlendAlphaMode then
    love.graphics.setBlendMode(drawable.blendMode, drawable.alphaMode)
  end

  drawable:drawSelf()

  if usesBlendAlphaMode then
    love.graphics.setBlendMode("alpha", "alphamultiply")
  end

  if usesStencil then
    GraphicsUtil.clipStack:pop()
  end
end

-- Draws the drawable and its children, from the default blend mode and leaving it set.
-- A drawable holding a baked run draws the run's image first, and one whose subtree draws nothing of its own draws nothing else.
---@param parent Drawable? the drawable it is a child of
function Drawable:draw(parent)
  if self.bakedRun then
    -- the run's image holds its parts' color already multiplied by their alpha
    love.graphics.setBlendMode("alpha", "premultiplied")
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.bakedRun.texture, self.bakedRun.transform)
    love.graphics.setBlendMode("alpha", "alphamultiply")
  end
  if self.drawsNothing then
    return
  end

  if self.fillsParent and parent then
    self.width, self.height = parent.width, parent.height
  end

  love.graphics.push()
  love.graphics.applyTransform(self:writeTransformTo(sharedTransform))

  if self.drawSelf then
    drawSelfBlendedAndMasked(self, parent)
  end

  for _, child in ipairs(self.children) do
    child:draw(self)
  end

  love.graphics.pop()
end

return Drawable
