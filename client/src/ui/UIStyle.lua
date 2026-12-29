local class = require("common.lib.class")
local AnimationLoader = require("client.src.graphics.AnimationLoader")
local Animator = require("client.src.graphics.Animator")
local SharedImages = require("client.src.graphics.SharedImages")
local tableUtils = require("common.lib.tableUtils")

-- the drawables of a state the file has none for, shared by every such state and never changed
local NO_DRAWABLES = {}

-- A UI style file as its theme read it, shared by every style built from it
---@class UIStyleFile
---@field path string the file's path
---@field data table the file's animation data, every ref resolved and only its root in drawables, which each style builds a copy of
---@field states table<string, table[]> the drawables the file's root has for each state, as the file writes them with every ref resolved
---@field rootFolders string[] the folders its image paths and refs are written from, each tried in order
---@field images SharedImages the images the file draws, loaded when it was read
---@field size {width: number, height: number}? the size its root gives, for a file of UIStyle.SIZED_FILE_NAMES

-- Defines how an element looks by loading a style animation file from the theme and drawing it over the element's layout rect based
-- on the current state.
---@class UIStyle
---@field name string the file's name without its extension
---@field states string[] the states the element can be in
---@field state string? the state the element is in, nil until it is first set
---@field stateDrawables Drawable[] the drawables of the state the element is in, which are the last of the root's children
---@field drawablesByState table<string, Drawable[]>? the drawables of each state the file has, built with the root
---@field animator Animator its own animator the file's tracks run on, so they move only while its element is updated and end with it
---@field file UIStyleFile? the file the drawables were built from
---@field drawables Drawable[]? the drawables built from the file, nil until the style is first updated
---@field root Drawable? the one top-level drawable, which has the size of the element's layout rect
---@field themePath string? the path of the theme that was current when the file was loaded
---@field width number the width of the element's layout rect, as its last update or resize gave it
---@field height number the height of the element's layout rect
---@overload fun(name: string, states: string[]?): UIStyle
local UIStyle = class(
---@param self UIStyle
---@param name string the file's name without its extension
---@param states string[]? the states the element can be in, none for an element whose file has no states
function(self, name, states)
  self.name = name
  self.states = states or {}
  self.stateDrawables = NO_DRAWABLES
  self.animator = Animator()
  self.width, self.height = 0, 0
end)

-- the folder inside a theme holding its UI style files
UIStyle.FOLDER = "UIStyles"

UIStyle.SIZED_FILE_NAMES = {"TitleLogo"}

-- Returns whether the file at the path is one of UIStyle.SIZED_FILE_NAMES, whose root gives its own size: it is laid out at that
-- size and drawn scaled down evenly to fit its element's layout rect, centered in it, but never scaled up
---@param filePath string
---@return boolean
local function isSizedFile(filePath)
  return tableUtils.contains(UIStyle.SIZED_FILE_NAMES, filePath:match("([^/]+)%.json$"))
end

-- The fields a file can't give its root, each with why
local REFUSED_ROOT_FIELDS = {
  {field = "size", reason = "the element's layout sizes it"},
  {field = "position", reason = "the element's layout places it"},
  {field = "parentAnchor", reason = "the element's layout places it"},
  {field = "filePath", reason = "it is a container, so a child draws the image"},
  {field = "type", reason = "it is a container, so a child draws the shape"},
}

-- Returns the file's root: its first top-level drawable that is drawn, templates aside, without the fields the layout gives it. Adds
-- a problem unless there is exactly one and it is a container the layout can size and place, or the root of a sized file without a
-- size, and returns nil if there is none.
---@param data table the file's animation data
---@param filePath string the file's path, which each problem names
---@param problems string[]
---@return table? root the root as the file writes it
local function rootOf(data, filePath, problems)
  local root
  for _, drawable in ipairs(data.drawables) do
    if not drawable.templateOnly then
      if root then
        problems[#problems + 1] = "The UI style file " .. filePath .. " must have one top-level drawable, the container drawn " ..
          "over the element's layout rect, it has more"
        break
      end
      root = drawable
    end
  end
  if not root then
    problems[#problems + 1] = "The UI style file " .. filePath .. " must have one top-level drawable, the container drawn over " ..
      "the element's layout rect, it has none"
    return nil
  end
  local isSized = isSizedFile(filePath)
  if isSized and not (root.size and root.size.width and root.size.height) then
    problems[#problems + 1] = "The UI style file " .. filePath .. " is drawn at its own size scaled to fit its element, so its " ..
      "top-level drawable needs a size with a width and a height"
  end
  for _, refused in ipairs(REFUSED_ROOT_FIELDS) do
    if root[refused.field] ~= nil and not (isSized and refused.field == "size") then
      problems[#problems + 1] = "The UI style file " .. filePath .. " gives its top-level drawable a " .. refused.field .. ", but " ..
        refused.reason
      root[refused.field] = nil
    end
  end
  return root
end

-- Returns the drawables of the file with its root the given size, or the file's own for a sized file, its tracks running on the
-- animator. They aren't baked or packed into an atlas, so nothing in them depends on the canvas's scale.
---@param file UIStyleFile
---@param width number
---@param height number
---@param animator Animator
---@param problems string[]
---@return Drawable[]
local function buildDrawables(file, width, height, animator, problems)
  -- the tracks change the data as they run, so each build takes its own copy
  local data = deepcpy(file.data)
  data.drawables[1].size = file.size or {width = width, height = height}
  return AnimationLoader.loadFromData(file.rootFolders, data, animator, file.images, problems)
end

-- Returns the UI style file at the path as it is read, drawing its images from the given ones. Adds each problem reading it finds,
-- and returns nil for a file that can't be read or has no root.
---@param rootFolders string[] the folders its image paths and refs are written from, each tried in order
---@param filePath string
---@param images SharedImages
---@param problems string[]
---@return UIStyleFile?
local function readFileWith(rootFolders, filePath, images, problems)
  local data = AnimationLoader.readFile(rootFolders, filePath, problems)
  if not data then
    return nil
  end
  -- only the root is built, so the templates beside it are dropped once the refs to them are resolved
  local root = rootOf(data, filePath, problems)
  if not root then
    return nil
  end
  data.drawables = {root}
  -- a state's drawables are only children of the root while the element is in the state, so they are kept apart from its children
  local states = root.states or {}
  root.states = nil
  local size
  if isSizedFile(filePath) then
    size = root.size
  end
  return {path = filePath, data = data, states = states, rootFolders = rootFolders, images = images, size = size}
end

-- Returns the drawables of each state the file has, built as children of the root but not added to it, their tracks not started.
-- A drawable two states list with the same id is one drawable, which the two states share.
---@param file UIStyleFile
---@param root Drawable the root built from the file
---@param problems string[] the list the problems of the drawables are added to, each one with a problem left out
---@return table<string, Drawable[]>
local function buildStateDrawables(file, root, problems)
  -- the tracks change the data as they run, so each build takes its own copy
  local states = deepcpy(file.states)
  local drawablesByState = {}
  local builtById = {}
  for _, state in ipairs(tableUtils.getKeys(states)) do
    local drawables = {}
    for _, node in ipairs(states[state]) do
      local drawable = node.id and builtById[node.id]
      if not drawable then
        drawable = AnimationLoader.buildChild(file.rootFolders, root, node, file.images, problems)
      end
      if drawable then
        drawables[#drawables + 1] = drawable
        if node.id then
          builtById[node.id] = drawable
        end
      end
    end
    drawablesByState[state] = drawables
  end
  return drawablesByState
end

-- Builds the file once with each of its states, which gets every image it draws, adding each problem building it finds
---@param file UIStyleFile
---@param problems string[]
local function buildEveryState(file, problems)
  local root = buildDrawables(file, 0, 0, Animator(), problems)[1]
  if root then
    buildStateDrawables(file, root, problems)
  end
end

-- Reads the UI style file at the path and builds it once with each of its states, which loads its images, so every style built
-- from it draws its images from the same textures. The file's theme was validated, see validateFile, so it errors listing the
-- file's problems if it has any.
---@param rootFolders string[] the folders its image paths and refs are written from, each tried in order
---@param filePath string
---@return UIStyleFile
function UIStyle.readFile(rootFolders, filePath)
  local problems = {}
  local file = readFileWith(rootFolders, filePath, SharedImages(), problems)
  if file then
    buildEveryState(file, problems)
  end
  AnimationLoader.assertNoProblems(problems, filePath)
  return assert(file, "A file that can't be read adds a problem")
end

-- Reads the UI style file at the path and builds it once with each of its states as readFile does, but with a stand-in for each
-- image it draws, so it loads no image. Adds each problem it finds, each naming the file once: a file that can't be read, a root the
-- layout can't size and place, a drawable that can't be built, or an image that isn't there.
---@param rootFolders string[] the folders its image paths and refs are written from, each tried in order
---@param filePath string
---@param problems string[]
function UIStyle.validateFile(rootFolders, filePath, problems)
  local file = readFileWith(rootFolders, filePath, SharedImages.standIns(), problems)
  if file then
    local problemsNotNamingTheFile = {}
    buildEveryState(file, problemsNotNamingTheFile)
    for _, problem in ipairs(problemsNotNamingTheFile) do
      problems[#problems + 1] = "The UI style file " .. filePath .. ": " .. problem
    end
  end
end

-- Errors naming the file and the state if the file has drawables for a state that isn't among the given ones
---@param file UIStyleFile
---@param states string[] the states the element can be in
local function validateStates(file, states)
  for _, state in ipairs(tableUtils.getKeys(file.states)) do
    if not tableUtils.contains(states, state) then
      error(file.path .. " has drawables for the state " .. state .. ", which its element is never in. Its states are: " ..
              table.concat(states, ", "))
    end
  end
end

-- Puts the drawables of the state the element is in as the last of the root's children, in place of those of the state it was in.
-- A drawable both states share stays with its tracks running on; the others of the state it was in stop their tracks, and the
-- others of the new state start theirs over.
---@param root Drawable
---@param drawablesByState table<string, Drawable[]>
function UIStyle:replaceStateDrawables(root, drawablesByState)
  local children = root.children
  local leftDrawables = self.stateDrawables
  local stateDrawables = drawablesByState[self.state] or NO_DRAWABLES
  for _ = 1, #leftDrawables do
    children[#children] = nil
  end
  for _, drawable in ipairs(leftDrawables) do
    if not tableUtils.indexOf(stateDrawables, drawable) then
      AnimationLoader.stopTracks(drawable, self.animator)
    end
  end
  for _, drawable in ipairs(stateDrawables) do
    if not tableUtils.indexOf(leftDrawables, drawable) then
      AnimationLoader.startTracks(drawable, self.animator)
    end
    children[#children + 1] = drawable
  end
  self.stateDrawables = stateDrawables
end

-- Loads the current theme's file with its root the given size, stopping the tracks of the drawables it replaces and starting the new
-- ones. The element stays in the state it is in.
---@param width number
---@param height number
function UIStyle:load(width, height)
  if self.root then
    AnimationLoader.stopTracks(self.root, self.animator)
  end
  self.themePath = themes[config.theme].path
  local file = themes[config.theme]:getUIStyleFile(self.name)
  self.file = file
  validateStates(file, self.states)
  local problems = {}
  local drawables = buildDrawables(file, width, height, self.animator, problems)
  local root = drawables[1]
  local drawablesByState = buildStateDrawables(file, root, problems)
  self.drawables, self.root, self.drawablesByState = drawables, root, drawablesByState
  AnimationLoader.assertNoProblems(problems, file.path)
  self.stateDrawables = NO_DRAWABLES
  if self.state then
    self:replaceStateDrawables(root, drawablesByState)
  end
end

-- Puts the element in the given state: drops the drawables of the state it was in that the new state doesn't share and adds the new
-- state's. Does nothing if the element is in the state already, so a state's tracks keep running for as long as the element is in
-- it. Errors for a state the element can't be in.
---@param state string
function UIStyle:setState(state)
  if state == self.state then
    return
  end
  if not tableUtils.contains(self.states, state) then
    error("The UI style " .. self.name .. " can't be in the state " .. tostring(state) .. ", its element's states are: " ..
            table.concat(self.states, ", "))
  end
  self.state = state
  local root, drawablesByState = self.root, self.drawablesByState
  if root and drawablesByState then
    self:replaceStateDrawables(root, drawablesByState)
  end
end

-- Returns whether the style has no file loaded yet, or the theme changed since it loaded it
---@return boolean
function UIStyle:isStale()
  return self.themePath ~= themes[config.theme].path
end

-- Runs the file's tracks on by the given seconds, then puts the element in the given state and loads the file for the current theme
-- with its root the given size if the style is stale
---@param dt number seconds since the last update
---@param width number the width of the element's layout rect
---@param height number the height of the element's layout rect
---@param state string? the state the element is in, for an element that has states
function UIStyle:update(dt, width, height, state)
  self.animator:update(dt)
  self.width, self.height = width, height
  if state then
    self:setState(state)
  end
  if self:isStale() then
    self:load(width, height)
  end
end

-- Gives the root the new size of the element's layout rect once the file is loaded, unless the file is sized and keeps its own
---@param width number
---@param height number
function UIStyle:resize(width, height)
  self.width, self.height = width, height
  local root, file = self.root, self.file
  if root and file and not file.size then
    root.width, root.height = width, height
  end
end

-- Returns where in the element's layout rect a sized file is drawn and its scale: as large as fits the rect up to its own size,
-- centered in it
---@param size {width: number, height: number} the file's own size
---@return number x
---@return number y
---@return number scale
function UIStyle:getSizedFilePlacement(size)
  local scale = math.min(1, self.width / size.width, self.height / size.height)
  return (self.width - size.width * scale) / 2, (self.height - size.height * scale) / 2, scale
end

-- Draws the file over the element's layout rect, whose top left is the origin, with the drawables of the state the element is in,
-- as the last update and layout left it. A sized file is drawn scaled to fit the rect, see getSizedFilePlacement.
function UIStyle:draw()
  local file = self.file
  local size = file and file.size
  if size then
    local x, y, scale = self:getSizedFilePlacement(size)
    love.graphics.push()
    love.graphics.translate(x, y)
    love.graphics.scale(scale)
    AnimationLoader.drawDrawables(self.drawables)
    love.graphics.pop()
  else
    AnimationLoader.drawDrawables(self.drawables)
  end
end

return UIStyle
