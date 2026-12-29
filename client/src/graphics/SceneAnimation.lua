local class = require("common.lib.class")
local AnimationLoader = require("client.src.graphics.AnimationLoader")
local Theme = require("client.src.mods.Theme")
local fileUtils = require("client.src.FileUtils")
local consts = require("common.engine.consts")

-- An animation file from a folder, such as a stage's, or else from the current theme's scenes folder, its tracks
-- running on an animator. It reloads itself when the canvas's density or its theme changes, and without the file
-- draws its fallback image, if it was given one.
---@class SceneAnimation
---@field fileName string the animation file inside its folder
---@field folder string? the folder holding the file, nil for the current theme's scenes folder
---@field drawables Drawable[] the drawables loaded from the file
---@field animator Animator the animator running the drawables' tracks
---@field themePath string? the path of the theme the drawables were loaded from, nil when it has its own folder
---@field drawScale number the canvas's snapped scale the drawables were loaded for, see GAME:newCanvasSnappedScale
---@field fallbackImage UpdatingImage? the image drawn in place of a missing file
---@overload fun(fileName: string, folder: string?, animator: Animator, fallbackImage: UpdatingImage?): SceneAnimation
local SceneAnimation = class(
---@param self SceneAnimation
---@param fileName string
---@param folder string? the folder holding the file, nil for the current theme's scenes folder
---@param animator Animator the animator its tracks run on
---@param fallbackImage UpdatingImage? the image drawn in place of a missing file
function(self, fileName, folder, animator, fallbackImage)
  self.fileName = fileName
  self.folder = folder
  self.fallbackImage = fallbackImage
  self:load(animator)
end)

-- Errors naming the file unless its drawables are one container the canvas's size at the canvas's origin, unscaled and unrotated
---@param drawables Drawable[]
---@param filePath string
local function assertCanvasContainer(drawables, filePath)
  local container = drawables[1]
  local isCanvas = #drawables == 1 and container.drawSelf == nil
    and container.width == consts.CANVAS_WIDTH and container.height == consts.CANVAS_HEIGHT
    and container.x == 0 and container.y == 0 and container.anchor == "topLeft"
    and container.xScale == 1 and container.yScale == 1 and container.rotation == 0
  if not isCanvas then
    error(filePath .. " must have one top-level drawable: a container sized "
      .. consts.CANVAS_WIDTH .. "x" .. consts.CANVAS_HEIGHT
      .. " at 0,0, anchored at its top left, with no scale or rotation, holding the scene")
  end
end

-- Loads the drawables for the canvas's current snapped scale, from the current theme if it has no folder, their tracks starting on
-- the animator, and frees the images of the drawables it replaces
---@param animator Animator
function SceneAnimation:load(animator)
  if self.drawables then
    AnimationLoader.releaseImages(self.drawables)
  end
  self.drawScale = GAME:newCanvasSnappedScale()
  self.animator = animator
  local rootFolder, filePath
  if self.folder then
    rootFolder = self.folder .. "/"
    filePath = rootFolder .. self.fileName
  else
    self.themePath = themes[config.theme].path
    rootFolder = self.themePath .. "/"
    filePath = rootFolder .. Theme.SCENES_FOLDER .. "/" .. self.fileName
  end
  if fileUtils.exists(filePath) then
    self.drawables = AnimationLoader.loadFromFile({rootFolder}, filePath, animator, self.drawScale)
    assertCanvasContainer(self.drawables, filePath)
  else
    self.drawables = {}
  end
end

-- Returns whether the canvas's snapped scale, or the theme it was loaded from, changed since the drawables were loaded
---@return boolean
function SceneAnimation:isStale()
  if self.folder == nil and self.themePath ~= themes[config.theme].path then
    return true
  end
  return self.drawScale ~= GAME:newCanvasSnappedScale()
end

-- Returns the fallback image while the file is missing, nil when the file was found or it has no fallback image
---@return UpdatingImage?
function SceneAnimation:getFallbackImage()
  if #self.drawables == 0 then
    return self.fallbackImage
  end
end

-- Runs the tracks on the animator, reloading the drawables when they are stale or ran on another animator, so their tracks start over,
-- or the fallback image's scroll when the file is missing
---@param animator Animator
function SceneAnimation:play(animator)
  if self.animator ~= animator or self:isStale() then
    for _, drawable in ipairs(self.drawables) do
      AnimationLoader.stopTracks(drawable, self.animator)
    end
    self:load(animator)
  end
  local fallbackImage = self:getFallbackImage()
  if fallbackImage then
    fallbackImage:play(animator)
  end
end

-- Draws the image in place of a missing file from now on, stopping the scroll of the image it replaces, which would otherwise
-- run on the animator unseen
---@param fallbackImage UpdatingImage?
function SceneAnimation:setFallbackImage(fallbackImage)
  if self.fallbackImage ~= fallbackImage then
    local previousImage = self.fallbackImage
    if previousImage then
      previousImage:stop()
    end
    self.fallbackImage = fallbackImage
  end
end

-- Draws the scene
function SceneAnimation:draw()
  local fallbackImage = self:getFallbackImage()
  if fallbackImage then
    fallbackImage:draw()
  else
    AnimationLoader.drawDrawables(self.drawables)
  end
end

return SceneAnimation
