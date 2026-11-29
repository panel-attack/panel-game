local class = require("common.lib.class")
local AnimationLoader = require("client.src.graphics.AnimationLoader")
local Animator = require("client.src.graphics.Animator")
local SharedImages = require("client.src.graphics.SharedImages")

-- A UI style file as its theme read it, shared by every style built from it
---@class UIStyleFile
---@field data table the file's animation data, every ref resolved and only its root in drawables, which each style builds a copy of
---@field rootFolders string[] the folders its image paths and refs are written from, each tried in order
---@field images SharedImages the images the file draws, loaded when it was read

-- How one element looks: the drawables of the UI style file its class names, drawn over the element's layout rect.
-- The file is an animation file (see docs/animations.md) the current theme read from its UIStyles folder, or else the default
-- theme's, see Theme:getUIStyleFile, so a theme changes an element's look by having its own file for it, and gets the default
-- theme's look for the rest.
-- A file is for one layout rect. Its one top-level drawable, templates aside, is a container that is that rect: the layout sizes
-- and places it, so the file can't. The file places everything inside it from the rect's top left, and a shape with no size fills
-- the rect.
-- Its element's update loads the file, and loads it again once the theme changed, and its layout resizes the root, so drawing the
-- style only draws it. Its tracks run on its own animator, so they move only while its element is updated and end with it.
-- The drawables aren't baked or packed into an atlas, so nothing in them depends on the canvas's scale.
---@class UIStyle
---@field name string the file's name without its extension
---@field animator Animator the animator the file's tracks run on
---@field file UIStyleFile? the file the drawables were built from
---@field drawables Drawable[]? the drawables built from the file, nil until the style is first updated
---@field root Drawable? the one top-level drawable, which has the size of the element's layout rect
---@field themePath string? the path of the theme that was current when the file was loaded
---@overload fun(name: string): UIStyle
local UIStyle = class(
---@param self UIStyle
---@param name string the file's name without its extension
function(self, name)
  self.name = name
  self.animator = Animator()
end)

-- the folder inside a theme holding its UI style files
UIStyle.FOLDER = "UIStyles"

-- The fields a file can't give its root, each with why
local REFUSED_ROOT_FIELDS = {
  {field = "size", reason = "the element's layout sizes it"},
  {field = "position", reason = "the element's layout places it"},
  {field = "filePath", reason = "it is a container, so a child draws the image"},
  {field = "type", reason = "it is a container, so a child draws the shape"},
}

-- Returns the file's root: its one top-level drawable that is drawn, templates aside. Errors naming the file unless there is
-- exactly one and it is a container the layout can size and place.
---@param data table the file's animation data
---@param filePath string
---@return table root the root as the file writes it
local function rootOf(data, filePath)
  local root
  for _, drawable in ipairs(data.drawables) do
    if not drawable.templateOnly then
      if root then
        error(filePath .. " must have one top-level drawable, the container drawn over the element's layout rect, it has more")
      end
      root = drawable
    end
  end
  if not root then
    error(filePath .. " must have one top-level drawable, the container drawn over the element's layout rect, it has none")
  end
  for _, refused in ipairs(REFUSED_ROOT_FIELDS) do
    if root[refused.field] ~= nil then
      error(filePath .. " gives its top-level drawable a " .. refused.field .. ", but " .. refused.reason)
    end
  end
  return root
end

-- Returns the drawables of the file with its root the given size, its tracks running on the animator
---@param file UIStyleFile
---@param width number
---@param height number
---@param animator Animator
---@return Drawable[]
local function buildDrawables(file, width, height, animator)
  -- the tracks change the data as they run, so each build takes its own copy
  local data = deepcpy(file.data)
  data.drawables[1].size = {width = width, height = height}
  return AnimationLoader.loadFromData(file.rootFolders, data, animator, file.images)
end

-- Returns the UI style file at the path as it is read, drawing its images from the given ones. Errors naming the file for a root
-- the layout can't size and place.
---@param rootFolders string[] the folders its image paths and refs are written from, each tried in order
---@param filePath string
---@param images SharedImages
---@return UIStyleFile
local function readFileWith(rootFolders, filePath, images)
  local data = AnimationLoader.readFile(rootFolders, filePath)
  -- only the root is built, so the templates beside it are dropped once the refs to them are resolved
  data.drawables = {rootOf(data, filePath)}
  return {data = data, rootFolders = rootFolders, images = images}
end

-- Reads the UI style file at the path and builds it once, which loads its images, so every style built from it draws its images
-- from the same textures. Errors as validateFile does, which finds what is wrong without loading them.
---@param rootFolders string[] the folders its image paths and refs are written from, each tried in order
---@param filePath string
---@return UIStyleFile
function UIStyle.readFile(rootFolders, filePath)
  local file = readFileWith(rootFolders, filePath, SharedImages())
  buildDrawables(file, 0, 0, Animator())
  return file
end

-- Reads the UI style file at the path and builds it once as readFile does, but with a stand-in for each image it draws, so it
-- loads no image. Errors for a root the layout can't size and place, naming the file, a drawable that can't be built, or an image
-- that isn't there.
---@param rootFolders string[] the folders its image paths and refs are written from, each tried in order
---@param filePath string
function UIStyle.validateFile(rootFolders, filePath)
  buildDrawables(readFileWith(rootFolders, filePath, SharedImages.standIns()), 0, 0, Animator())
end

-- Loads the current theme's file with its root the given size, stopping the tracks of the drawables it replaces and starting the new
-- ones
---@param width number
---@param height number
function UIStyle:load(width, height)
  if self.drawables then
    AnimationLoader.stopTracks(self.drawables, self.animator)
  end
  self.themePath = themes[config.theme].path
  self.file = themes[config.theme]:getUIStyleFile(self.name)
  self.drawables = buildDrawables(self.file, width, height, self.animator)
  self.root = self.drawables[1]
end

-- Returns whether the style has no file loaded yet, or the theme changed since it loaded it
---@return boolean
function UIStyle:isStale()
  return self.themePath ~= themes[config.theme].path
end

-- Runs the file's tracks on by the given seconds, then loads the file for the current theme with its root the given size if the
-- style is stale
---@param dt number seconds since the last update
---@param width number the width of the element's layout rect
---@param height number the height of the element's layout rect
function UIStyle:update(dt, width, height)
  self.animator:update(dt)
  if self:isStale() then
    self:load(width, height)
  end
end

-- Gives the root the new size of the element's layout rect, once the file is loaded
---@param width number
---@param height number
function UIStyle:resize(width, height)
  if self.root then
    self.root.width, self.root.height = width, height
  end
end

-- Draws the file over the element's layout rect, whose top left is the origin, as the last update and layout left it
function UIStyle:draw()
  AnimationLoader.drawDrawables(self.drawables)
end

return UIStyle
