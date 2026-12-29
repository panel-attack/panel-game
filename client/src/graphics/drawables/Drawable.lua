local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local tableUtils = require("common.lib.tableUtils")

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

local placeFromParentAnchor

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
---@field x number where its anchor is from its origin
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
---@field originX number how far right in its parent's space its position is measured from: the parent's left unless it has a parent anchor
---@field originY number how far down in its parent's space its position is measured from: the parent's top unless it has a parent anchor
---@field parentAnchorX number? the point across its parent its position is measured from, as a fraction of the parent's width. A
---drawable with a parent anchor takes its origin, and its size if it fills its parent, from its parent's each time it is drawn
---@field parentAnchorY number? the point down its parent its position is measured from, as a fraction of the parent's height
---@field fillsParent boolean? whether its size is its parent's less its inset on every side; set by fillParentUnlessSized
---@field inset number? how far inside its parent's sides a drawable filling its parent stays, or outside them when negative
---@field drawSelf (fun(self: Drawable))? draws its own picture at its origin and sets the color for it; a container has none
---@field alpha number? how opaque its own picture is, from 0 to 1, set by readDrawingFields
---@field blendMode string? the LÖVE blend mode its own picture is drawn in, set by readDrawingFields
---@field alphaMode string? the LÖVE alpha mode of its blend mode, set by readDrawingFields
---@field stencil boolean? whether its own picture is drawn only where its siblings before it drew, set by readDrawingFields
---@field texture love.Texture? the image a class that draws one draws, or its atlas page; nil once drawn into a run image
---@field quad love.Quad? the part of the texture a class that draws an image draws, its region of an atlas page for one
---@field bakedRun {texture: love.Texture, transform: love.Transform}? the image of a run of still parts AnimationBaker has it draw first
---@field drawsNothing boolean? set by AnimationBaker when neither it nor anything under it draws any more
---@field super Drawable? the class its class extends, nil for Drawable itself
---@field refusals string[]? what is wrong with its node, each a problem the loader adds; a drawable with any isn't drawn
---@overload fun(data: table, parent: Drawable?): Drawable
local Drawable = class(
---@param self Drawable
---@param data table the node as the animation file writes it, with no ref left to resolve
---@param parent Drawable? the drawable it is a child of
function(self, data, parent)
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
  self.originX, self.originY = 0, 0
  if data.parentAnchor ~= nil then
    placeFromParentAnchor(self, data.parentAnchor, parent)
  end
end)

Drawable.KIND = "container"
-- originalRef is written by the loader, on a node it resolved from a ref
Drawable.FIELDS = {
  "id", "position", "parentAnchor", "size", "rotation", "xScale", "yScale", "anchor", "pivot", "animationTracks", "children",
  "originalRef"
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

-- Returns what a problem calls the drawable
---@return string
function Drawable:describe()
  return Drawable.nameOf(self.KIND, self.id)
end

-- Records what is wrong with the drawable's node in its refusals, after "The" and what a problem calls the drawable, so the loader
-- adds it to the file's problems and leaves the drawable out. The constructor that refuses stops reading what the description is
-- about.
---@param description string what is wrong with the drawable, written after its name
function Drawable:refuse(description)
  local refusals = self.refusals or {}
  self.refusals = refusals
  refusals[#refusals + 1] = "The " .. self:describe() .. " " .. description
end

-- Reads what every drawable with a drawSelf takes from its node: how opaque it is, how it blends and whether its siblings mask it
---@param data table the node as the animation file writes it
function Drawable:readDrawingFields(data)
  self.alpha = data.alpha or 1
  self.blendMode = data.blendMode or "alpha"
  self.alphaMode = data.alphaMode or "alphamultiply"
  self.stencil = data.stencil == true
end

-- Returns whether the parent has a size for a drawable to follow
---@param parent Drawable
---@return boolean
local function hasSize(parent)
  return parent.width ~= nil and parent.height ~= nil
end

-- Takes from the parent's size as it is now what a drawable following it needs: the point its position is measured from, and its
-- own size if it fills the parent
---@param drawable Drawable a drawable with a parent anchor
---@param parent Drawable the drawable it is a child of, which has a size
local function followParent(drawable, parent)
  local inset = 0
  if drawable.fillsParent then
    inset = drawable.inset
    drawable.width = math.max(0, parent.width - 2 * inset)
    drawable.height = math.max(0, parent.height - 2 * inset)
  end
  drawable.originX = drawable.parentAnchorX * parent.width + inset
  drawable.originY = drawable.parentAnchorY * parent.height + inset
end

-- Measures the drawable's position from the parent anchor's point of its parent from now on, following the parent's size when
-- that changes. Refuses a parent anchor that isn't two numbers or a drawable with no parent with a size.
---@param drawable Drawable
---@param parentAnchor any the parentAnchor as the drawable's node writes it
---@param parent Drawable? the drawable it is a child of
function placeFromParentAnchor(drawable, parentAnchor, parent)
  if not tableUtils.isNumbers(parentAnchor, 2) then
    drawable:refuse("needs a parentAnchor of two numbers: the point of its parent its position is measured from, as " ..
                      "fractions of the parent's width and height")
    return
  end
  if not parent or not hasSize(parent) then
    drawable:refuse("has a parentAnchor, so it is placed in its parent's size, but it has no parent with a size")
    return
  end
  drawable.parentAnchorX, drawable.parentAnchorY = parentAnchor[1], parentAnchor[2]
  followParent(drawable, parent)
end

-- Refuses a node whose size lacks a width or a height, or that has an inset, which only a drawable filling its parent has
---@param drawable Drawable
---@param data table the node as the animation file writes it
local function validateOwnSize(drawable, data)
  if not (data.size.width and data.size.height) then
    local missing = data.size.width and "height" or "width"
    drawable:refuse("has a size without a " .. missing .. ", give both or no size to fill its parent")
  end
  if data.inset ~= nil then
    drawable:refuse("has an inset and a size, and only one with no size has an inset, as it fills its parent")
  end
end

-- For a drawable drawn over its size: with no size on its node it fills its parent from now on, less its inset on every side, and
-- follows the parent's size when that changes. Refuses a size that lacks a width or a height or comes with an inset, an inset that
-- isn't a number, or no size and no parent with one.
---@param data table the node as the animation file writes it
---@param parent Drawable? the drawable it is a child of
function Drawable:fillParentUnlessSized(data, parent)
  if data.size then
    validateOwnSize(self, data)
    return
  end
  if data.inset ~= nil and type(data.inset) ~= "number" then
    self:refuse("needs an inset of one number: how far inside its parent's sides it stays, or outside them when negative")
    return
  end
  if not parent or not hasSize(parent) then
    self:refuse("has no size, so it fills its parent, but it has no parent with a size")
    return
  end
  self.fillsParent = true
  self.inset = data.inset or 0
  self.parentAnchorX, self.parentAnchorY = self.parentAnchorX or 0, self.parentAnchorY or 0
  followParent(self, parent)
end

-- Returns how far the anchor's point is from the drawable's top left corner, nothing for a container without a size
---@param anchor string
---@return number x
---@return number y
function Drawable:anchorOffset(anchor)
  local w, h = self.width, self.height
  if anchor == "topLeft" or not w or not h then
    return 0, 0
  end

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

-- Returns where the drawable's top left corner is in its parent's space before its rotation and scale, then those. A drawable
-- following its parent has what followParent last took from the parent's size.
---@return number x
---@return number y
---@return number rotation
---@return number xScale
---@return number yScale
function Drawable:objectTransform()
  local ax, ay = self:anchorOffset(self.anchor)
  return self.originX + self.x - ax, self.originY + self.y - ay, self.rotation, self.xScale, self.yScale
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

-- Draws the drawable's own picture in its blend mode, which it resets
---@param drawable Drawable
---@param drawSelf fun(self: Drawable) the drawable's
local function drawSelfBlended(drawable, drawSelf)
  local usesBlendAlphaMode = not GraphicsUtil.isDefaultBlendMode(drawable.blendMode, drawable.alphaMode)
  if usesBlendAlphaMode then
    love.graphics.setBlendMode(drawable.blendMode, drawable.alphaMode)
  end
  drawSelf(drawable)
  if usesBlendAlphaMode then
    love.graphics.setBlendMode("alpha", "alphamultiply")
  end
end

-- Draws the drawable's own picture only where its siblings before it drew, inside any clip already open. It runs in the parent's
-- space, which the siblings are placed in, so the mask stays where they are while the drawable moves.
---@param drawable Drawable
---@param drawSelf fun(self: Drawable) the drawable's
---@param parent Drawable
local function drawSelfMasked(drawable, drawSelf, parent)
  GraphicsUtil.clipStack:pushShape(drawSiblingsBefore, parent, drawable)
  love.graphics.push()
  love.graphics.applyTransform(drawable:writeTransformTo(sharedTransform))
  drawSelfBlended(drawable, drawSelf)
  love.graphics.pop()
  GraphicsUtil.clipStack:pop()
end

-- Draws the drawable and its children, from the default blend mode and leaving it set.
-- A drawable holding a baked run draws the run's image first, and one whose subtree draws nothing of its own draws nothing else.
---@param parent Drawable? the drawable it is a child of
function Drawable:draw(parent)
  local bakedRun = self.bakedRun
  if bakedRun then
    -- the run's image holds its parts' color already multiplied by their alpha
    love.graphics.setBlendMode("alpha", "premultiplied")
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(bakedRun.texture, bakedRun.transform)
    love.graphics.setBlendMode("alpha", "alphamultiply")
  end
  if self.drawsNothing then
    return
  end

  if self.parentAnchorX and parent then
    followParent(self, parent)
  end

  local drawSelf = self.drawSelf
  if drawSelf and self.stencil then
    drawSelfMasked(self, drawSelf, assert(parent, "To use a stencil you need siblings"))
  end

  love.graphics.push()
  love.graphics.applyTransform(self:writeTransformTo(sharedTransform))

  if drawSelf and not self.stencil then
    drawSelfBlended(self, drawSelf)
  end

  for _, child in ipairs(self.children) do
    child:draw(self)
  end

  love.graphics.pop()
end

return Drawable
