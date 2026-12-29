local class = require("common.lib.class")
local FileUtils = require("client.src.FileUtils")
local TextureAtlas = require("client.src.graphics.TextureAtlas")
local SharedImages = require("client.src.graphics.SharedImages")
local AnimationBaker = require("client.src.graphics.AnimationBaker")
local Drawable = require("client.src.graphics.drawables.Drawable")
local ImageDrawable = require("client.src.graphics.drawables.ImageDrawable")
local RectangleDrawable = require("client.src.graphics.drawables.RectangleDrawable")
local CircleDrawable = require("client.src.graphics.drawables.CircleDrawable")
local SlicedImageDrawable = require("client.src.graphics.drawables.SlicedImageDrawable")
local DashedRectangleDrawable = require("client.src.graphics.drawables.DashedRectangleDrawable")
local tableUtils = require("common.lib.tableUtils")

-- A class that loads a hierarchy of images and animations from an animation file and returns the drawable objects, each built as
-- the class of drawable its node is.
-- Their tracks run on the animator passed in, so they only move while its owner updates it.
---@class AnimationLoader
local AnimationLoader =
  class(
  function(self)
  end
)

-- The classes of drawable a node picks with its type, which is the class's KIND
local TYPED_CLASSES = {RectangleDrawable, CircleDrawable, SlicedImageDrawable, DashedRectangleDrawable}
-- Every class of drawable a node can be built as
local DRAWABLE_CLASSES = {Drawable, ImageDrawable, unpack(TYPED_CLASSES)}

-- The ways a track can repeat once it has played all its steps
local TRACK_REPEATS = {none = true, loop = true, yoyo = true}

-- Returns what is wrong with the track's repeat, or nil if nothing is: it isn't one of TRACK_REPEATS, it still uses the old
-- loopTrack or yoyo booleans, or it repeats without taking any time, which would start it over forever within one update
---@param track table the track as an animation file writes it
---@return string?
local function validateTrackRepeat(track)
  if track.loopTrack ~= nil or track.yoyo ~= nil then
    return "has a track repeating with loopTrack or yoyo, tracks repeat with \"repeat\": \"loop\" or \"yoyo\" instead"
  end
  if track["repeat"] ~= nil and not TRACK_REPEATS[track["repeat"]] then
    return "has a track with the unknown repeat " .. tostring(track["repeat"]) .. ", use \"none\", \"loop\" or \"yoyo\""
  end
  if track["repeat"] == "loop" or track["repeat"] == "yoyo" then
    local seconds = 0
    for _, step in ipairs(track.steps) do
      seconds = seconds + (step.durationSeconds or 0) + (step.delaySeconds or 0)
    end
    if seconds <= 0 then
      return "has a repeating track that takes no time, give one of its steps a duration"
    end
  end
end

-- The flux tween of a step of a track. It holds what the step's callbacks read, so every step shares the same callbacks rather than
-- making its own.
---@class TrackStepTween
---@field obj Drawable the drawable the track animates
---@field track table the track as an animation file writes it
---@field stepIndex integer the step's index in the track
---@field stepAmount integer 1 while the track runs its steps forward, -1 while a yoyo runs them back
---@field animator Animator the animator the step runs on
---@field overshoot number? the time the update that finished the tween ran past its end, set by flux

-- Saves the values the tween's step starts from, which a loop puts back and a yoyo goes back to, into the table it saved them in
-- before
---@param tween TrackStepTween
local function saveStepStartValues(tween)
  local step = tween.track.steps[tween.stepIndex]
  local reverseProperties = step.reverseProperties or {}
  for property in pairs(step.animateProperties) do
    reverseProperties[property] = tween.obj[property]
  end
  step.reverseProperties = reverseProperties
end

local buildTrackStep

-- Starts the step after the tween's: the first again for a loop, the same end step going the other way for a yoyo at either end,
-- nothing after the last step of a track that doesn't repeat
---@param tween TrackStepTween
local function startNextStep(tween)
  local track, target, stepAmount = tween.track, tween.obj, tween.stepAmount
  local nextStep = tween.stepIndex + stepAmount
  if nextStep < 1 or nextStep > #track.steps then
    if track["repeat"] == "yoyo" then
      stepAmount = stepAmount * -1
      nextStep = #track.steps
      if stepAmount > 0 then
        nextStep = 1
      end
    elseif track["repeat"] == "loop" then
      nextStep = 1
      -- Reset to the first properties in reverse order in case some properties aren't covered by all steps
      for stepIndex = #track.steps, 1, -1 do
        for key, value in pairs(track.steps[stepIndex].reverseProperties) do
          target[key] = value
        end
      end
    end
  end

  if nextStep >= 1 and nextStep <= #track.steps then
    buildTrackStep(target, track, nextStep, stepAmount, tween.animator, tween.overshoot)
  end
end

-- Builds the given track step on the target in the given animator, as a TrackStepTween
---@param animator Animator the animator the step runs on
---@param carriedSeconds number? the time the previous step's last update ran past its end, which this step spends on that same update
function buildTrackStep(target, track, currentStep, stepAmount, animator, carriedSeconds)
  local step = track.steps[currentStep]
  local targetProperties
  if stepAmount > 0 then
    targetProperties = step.animateProperties
  else
    targetProperties = step.reverseProperties
  end
  local tween = animator:to(target, step.durationSeconds, targetProperties)
  tween.track = track
  tween.stepIndex = currentStep
  tween.stepAmount = stepAmount
  tween.animator = animator

  -- Save off the previous properties on the track in case they are needed for looping or yoyo
  if stepAmount > 0 then
    tween:onstart(saveStepStartValues)
  end

  tween:ease(step.easeType):delay(step.delaySeconds or 0)
  tween:oncomplete(startNextStep)

  if carriedSeconds then
    animator:advance(tween, carriedSeconds)
  end
end

-- Returns what is wrong with the track on the target, or nil if nothing is: its repeat, see validateTrackRepeat, or a step animating a
-- property the target has no number for, as nothing would be drawn with it
---@param target Drawable
---@param track table the track as an animation file writes it
---@return string?
local function validateTrack(target, track)
  local repeatProblem = validateTrackRepeat(track)
  if repeatProblem then
    return repeatProblem
  end
  for _, step in ipairs(track.steps) do
    for _, property in ipairs(tableUtils.getKeys(step.animateProperties)) do
      if type(target[property]) ~= "number" then
        return "has a track animating " .. tostring(property) .. ", which it doesn't have"
      end
    end
  end
end

-- Starts the track on the target in the animator, from its first step. Errors for a track that can't run, as code made it.
---@param target Drawable the drawable whose properties the track changes
---@param track table the track as code made it
---@param animator Animator
function AnimationLoader.playTrack(target, track, animator)
  local problem = validateTrack(target, track)
  if problem then
    error("The " .. target:describe() .. " " .. problem)
  end
  buildTrackStep(target, track, 1, 1, animator)
end

-- Leaves out the drawable's tracks that can't run, adding a problem for each, and records the value its node gives each property the
-- others animate, which startTracks puts back each time it starts them
---@param drawable Drawable
---@param problems string[]
local function prepareTracks(drawable, problems)
  if #drawable.animationTracks == 0 then
    return
  end
  local tracks = {}
  local trackStartValues = {}
  drawable.trackStartValues = trackStartValues
  for _, track in ipairs(drawable.animationTracks) do
    local problem = validateTrack(drawable, track)
    if problem then
      problems[#problems + 1] = "The " .. drawable:describe() .. " " .. problem
    else
      tracks[#tracks + 1] = track
      for _, step in ipairs(track.steps) do
        for property in pairs(step.animateProperties) do
          trackStartValues[property] = drawable[property]
        end
      end
    end
  end
  drawable.animationTracks = tracks
end

-- Starts the tracks of the drawable and its children in the animator from their first steps, each property they animate put back at
-- the value its node gives it first, so tracks that were stopped start over as they did when the drawable was built
---@param drawable Drawable
---@param animator Animator? the animator the tracks run on, needed only when there are tracks
function AnimationLoader.startTracks(drawable, animator)
  if drawable.trackStartValues then
    assert(animator, "Animation tracks need an animator to run on")
    for property, value in pairs(drawable.trackStartValues) do
      drawable[property] = value
    end
    for _, track in ipairs(drawable.animationTracks) do
      buildTrackStep(drawable, track, 1, 1, animator)
    end
  end
  for _, child in ipairs(drawable.children) do
    AnimationLoader.startTracks(child, animator)
  end
end

-- Stops the tracks of the drawable and its children in the animator, for a drawable that is no longer drawn
---@param drawable Drawable
---@param animator Animator
function AnimationLoader.stopTracks(drawable, animator)
  animator:stop(drawable)
  for _, child in ipairs(drawable.children) do
    AnimationLoader.stopTracks(child, animator)
  end
end

-- Returns the image the node draws, loaded if it gives a file path, or nil for a node that draws no image or whose image adds a
-- problem
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param animationData table the node as the animation file writes it
---@param images SharedImages the images the builds sharing it loaded so far
---@param problems string[]
---@return love.Texture?
local function imageOf(rootFolders, animationData, images, problems)
  if animationData.filePath then
    return images:get(rootFolders, animationData.filePath, animationData.wrap or "clamp", problems)
  end
  local texture = animationData.texture
  if texture and animationData.wrap == "repeat" then
    texture:setWrap("repeat", "repeat")
  end
  return texture
end

-- Returns whether the class of drawable takes the field of a node, itself or through a class it extends
---@param drawableClass ClassTable?
---@param field string
---@return boolean
local function takesField(drawableClass, field)
  while drawableClass do
    for _, taken in ipairs(drawableClass.FIELDS) do
      if taken == field then
        return true
      end
    end
    drawableClass = drawableClass.super
  end
  return false
end

-- Returns the choices as an error lists them: commas between them and "or" before the last
---@param choices string[]
---@return string
local function listedWithOr(choices)
  if #choices < 2 then
    return choices[1] or ""
  end
  return table.concat(choices, ", ", 1, #choices - 1) .. " or " .. choices[#choices]
end

-- Returns the kinds of drawable that take the field, each with its article, as an error lists them
---@param field string
---@return string
local function kindsTaking(field)
  local kinds = {}
  for _, drawableClass in ipairs(DRAWABLE_CLASSES) do
    if takesField(drawableClass, field) then
      local kind = drawableClass.KIND
      kinds[#kinds + 1] = (kind:find("^[aeiouAEIOU]") and "an " or "a ") .. kind
    end
  end
  return listedWithOr(kinds)
end

-- Returns a problem for each field of the node its class of drawable doesn't take, which would change nothing drawn
---@param animationData table the node as the animation file writes it
---@param drawableClass ClassTable
---@return string[] problems
local function validateFields(animationData, drawableClass)
  local problems = {}
  for _, field in ipairs(tableUtils.getKeys(animationData)) do
    if not takesField(drawableClass, field) then
      local kinds = kindsTaking(field)
      local has = "The " .. Drawable.nameOf(drawableClass.KIND, animationData.id) .. " has the field " .. tostring(field)
      local whichHaveIt = ", which only " .. kinds .. " has"
      if kinds == "" then
        whichHaveIt = ", which no drawable has"
      end
      problems[#problems + 1] = has .. whichHaveIt
    end
  end
  return problems
end

-- Returns the class of drawable the node is built as: the one its type names, or with no type an image if it has one, or else a
-- container. Adds a problem and returns nil if no class has its type.
---@param animationData table the node as the animation file writes it
---@param problems string[]
---@return ClassTable? drawableClass
local function classOf(animationData, problems)
  local typeName = animationData.type
  if typeName == nil then
    return (animationData.filePath or animationData.texture) and ImageDrawable or Drawable
  end
  local typeNames = {}
  for _, typedClass in ipairs(TYPED_CLASSES) do
    if typedClass.KIND == typeName then
      return typedClass
    end
    typeNames[#typeNames + 1] = "\"" .. typedClass.KIND .. "\""
  end
  problems[#problems + 1] = "The drawable " .. tostring(animationData.id) .. " has the unknown type " .. tostring(typeName) ..
    ", use " .. listedWithOr(typeNames) .. ", or no type for an image or a container"
end

-- Returns a problem for each way the node gives one thing twice or has what only another drawable has, which would leave which one
-- is drawn unclear, before its class is known
---@param animationData table the node as the animation file writes it
---@return string[] problems
local function validateNode(animationData)
  local problems = {}
  local name = "The drawable " .. tostring(animationData.id)
  local size = animationData.size
  if size and size.width ~= nil and animationData.xScale ~= nil then
    problems[#problems + 1] = name .. " has both an xScale and a width, give one of them for its width"
  end
  if size and size.height ~= nil and animationData.yScale ~= nil then
    problems[#problems + 1] = name .. " has both a yScale and a height, give one of them for its height"
  end
  if animationData.states then
    problems[#problems + 1] = name .. " has states, which only the top-level drawable of a UI style file has"
  end
  return problems
end

-- Returns a problem for each point of the drawable its anchor or pivot names that its size can't place, as it has none
---@param drawable Drawable
---@return string[] problems
local function validateSize(drawable)
  local problems = {}
  -- a drawable filling its parent has the parent's size, which can be nothing
  local width = drawable.width or 0
  local height = drawable.height or 0
  local hasArea = width > 0 and height > 0
  local hasSize = drawable.fillsParent or hasArea
  if drawable.anchor ~= "topLeft" and not hasSize then
    problems[#problems + 1] = "The " .. drawable:describe() .. " has the anchor " .. drawable.anchor .. " but no width and height"
  end
  if drawable.pivot ~= "topLeft" and not hasSize then
    problems[#problems + 1] = "The " .. drawable:describe() .. " has the pivot " .. drawable.pivot .. " but no width and height"
  end
  return problems
end

-- Builds one drawable from the given animation data, as the class of drawable the node is, its tracks checked but not started. A node
-- with a problem adds it and is left out with its children; a track with one is left out of its drawable.
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param images SharedImages the images the builds sharing it loaded so far
---@param parent Drawable? the drawable the node is a child of
---@param problems string[]
---@return Drawable? drawable nil for a template, which isn't drawn, or a node with a problem
local function loadDrawables(rootFolders, animationData, images, parent, problems)
  if animationData.ref == nil and animationData.templateOnly then
    return nil
  end

  local problemCount = #problems
  tableUtils.appendToList(problems, validateNode(animationData))
  local drawableClass = classOf(animationData, problems)
  if drawableClass then
    tableUtils.appendToList(problems, validateFields(animationData, drawableClass))
  end
  local texture = imageOf(rootFolders, animationData, images, problems)
  if not drawableClass or #problems > problemCount then
    return nil
  end
  ---@type Drawable
  local obj = drawableClass(animationData, parent, texture)
  if obj.refusals then
    for _, refusal in ipairs(obj.refusals) do
      problems[#problems + 1] = refusal
    end
  end
  tableUtils.appendToList(problems, validateSize(obj))
  if #problems > problemCount then
    return nil
  end

  prepareTracks(obj, problems)
  for _, childData in ipairs(animationData.children or {}) do
    local drawable = loadDrawables(rootFolders, childData, images, obj, problems)
    if drawable then
      obj.children[#obj.children+1] = drawable
    end
  end

  return obj
end

-- Applies the overrides to the destination, going into each table both have
---@param destinationTable table
---@param overridesTable table
local function applyOverridesRecursively(destinationTable, overridesTable)
  for key, overrideValue in pairs(overridesTable) do
    local destinationValue = destinationTable[key]
    if type(overrideValue) == "table" and type(destinationValue) == "table" then
      applyOverridesRecursively(destinationValue, overrideValue)
    else
      destinationTable[key] = overrideValue
    end
  end
end

-- Returns a copy of the node with the overrides applied
---@param sourceNode table
---@param overridesTable table?
---@return table
local function cloneNodeWithOverrides(sourceNode, overridesTable)
  assert(sourceNode and sourceNode.id)
  local clonedNode = deepcpy(sourceNode)
  if overridesTable ~= nil then
    applyOverridesRecursively(clonedNode, overridesTable)
  end
  return clonedNode
end

-- What loading an animation file and the files it refs has found so far
---@class AnimationLoadState
---@field rootFolders string[] the folders image file paths and file refs are written from, each tried in order
---@field files table<string, table|false> each file read by path, false for one that couldn't be read
---@field nodesById table<string, table> each node with an id, the first one read for an id two nodes have
---@field refPaths table<string, string|false> the path of the file each ref naming a file imports, false for one that names none
---@field problems string[]

-- Returns the path of the file a ref imports in the first of the root folders that has it, refs are written from the root folders
-- like image file paths. Adds a problem and returns nil, once for each ref, if it steps up a folder or no root folder has the file.
---@param loadState AnimationLoadState
---@param ref string
---@param filePath string the path of the file the ref is in
---@return string?
local function referencedFilePath(loadState, ref, filePath)
  local known = loadState.refPaths[ref]
  if known ~= nil then
    return known or nil
  end
  local path = false
  if ref:find("..", 1, true) then
    loadState.problems[#loadState.problems + 1] = "The ref " .. ref .. " in " .. filePath ..
      " steps up a folder, refs are written from the root folder"
  else
    local writtenPath = ref:match("(.*%.json)")
    for _, rootFolder in ipairs(loadState.rootFolders) do
      if FileUtils.exists(rootFolder .. writtenPath) then
        path = rootFolder .. writtenPath
        break
      end
    end
    if not path then
      loadState.problems[#loadState.problems + 1] = "The ref " .. ref .. " in " .. filePath .. " names a file in none of " ..
        table.concat(loadState.rootFolders, " or ")
    end
  end
  loadState.refPaths[ref] = path
  return path or nil
end

local indexNodesRecursively

-- Indexes the drawables of each of the node's states, the states in name order. A drawable at the top of a state's list may have
-- the id of one at the top of another state's list when it is written the same, as it is one drawable the two states share (see
-- UIStyle), so it is indexed once. Adds a problem naming the file, the id and the states for a shared id written differently.
---@param loadState AnimationLoadState
---@param nodeTable table a node as an animation file writes it
---@param filePath string the path of the file the node is in
local function indexStateNodes(loadState, nodeTable, filePath)
  if not nodeTable.states then
    return
  end
  local sharedNodes = {}
  for _, stateName in ipairs(tableUtils.getKeys(nodeTable.states)) do
    for _, stateNode in ipairs(nodeTable.states[stateName]) do
      local shared = stateNode.id and sharedNodes[stateNode.id]
      if shared and shared.stateName ~= stateName then
        if not tableUtils.deep_content_equal(shared.node, stateNode) then
          loadState.problems[#loadState.problems + 1] = filePath .. " has the id " .. stateNode.id .. " in the states " ..
            shared.stateName .. " and " .. stateName .. " written differently, but two states share a drawable only by writing it " ..
            "the same in both"
        end
      else
        if stateNode.id then
          sharedNodes[stateNode.id] = {node = stateNode, stateName = stateName}
        end
        indexNodesRecursively(loadState, stateNode, filePath)
      end
    end
  end
end

local readFileAndIndexIds

-- Reads each file the node and the nodes it holds ref, and records each of them with an id by it. Adds a problem for an id read
-- before, keeping the first node of it.
---@param loadState AnimationLoadState
---@param nodeTable table a node as an animation file writes it
---@param filePath string the path of the file the node is in
function indexNodesRecursively(loadState, nodeTable, filePath)
  if nodeTable.ref ~= nil and nodeTable.ref:match("(.*%.json)#?") then
    local referencedPath = referencedFilePath(loadState, nodeTable.ref, filePath)
    if referencedPath then
      readFileAndIndexIds(loadState, referencedPath)
    end
  end
  if nodeTable.id ~= nil then
    if loadState.nodesById[nodeTable.id] ~= nil then
      loadState.problems[#loadState.problems + 1] = filePath .. " has the id " .. nodeTable.id .. ", which another drawable has"
    else
      loadState.nodesById[nodeTable.id] = nodeTable
    end
  end
  for _, childNode in ipairs(nodeTable.children or {}) do
    indexNodesRecursively(loadState, childNode, filePath)
  end
  indexStateNodes(loadState, nodeTable, filePath)
end

-- Reads the file, unless it was read already, and indexes its nodes. Adds a problem for a file that can't be read or has no drawables.
---@param loadState AnimationLoadState
---@param filePath string
function readFileAndIndexIds(loadState, filePath)
  if loadState.files[filePath] ~= nil then
    return
  end
  local fileTable, failure, decodeError = FileUtils.readJsonFile(filePath)
  if failure == "decode" then
    loadState.problems[#loadState.problems + 1] = filePath .. " isn't valid JSON: " .. decodeError
    loadState.files[filePath] = false
    return
  elseif fileTable == nil then
    loadState.problems[#loadState.problems + 1] = "Couldn't read the animation file " .. filePath
    loadState.files[filePath] = false
    return
  end
  if type(fileTable.drawables) ~= "table" then
    loadState.problems[#loadState.problems + 1] = "The animation file " .. filePath .. " has no list of drawables"
    loadState.files[filePath] = false
    return
  end
  loadState.files[filePath] = fileTable
  for _, drawableNode in ipairs(fileTable.drawables) do
    indexNodesRecursively(loadState, drawableNode, filePath)
  end
end

-- Changes the node so it has all the same properties as the node of the id it refs, with its overrides applied, resolving that
-- node's own ref first. Adds a problem and returns false for an id no node has or a field the ref gives of its own.
---@param loadState AnimationLoadState
---@param nodeTable table a node with a ref to a node's id
---@param filePath string the path of the file the node is in
---@return boolean resolved
local function resolveNodeReference(loadState, nodeTable, filePath)
  local originalRef = nodeTable.ref:match("#(.+)$") or nodeTable.ref
  local sourceNode = loadState.nodesById[originalRef]
  if sourceNode == nil then
    loadState.problems[#loadState.problems + 1] = "The ref " .. tostring(nodeTable.ref) .. " in " .. filePath ..
      " names an id no drawable has"
    return false
  end

  local problemCount = #loadState.problems
  for _, key in ipairs(tableUtils.getKeys(nodeTable)) do
    if key ~= "id" and key ~= "ref" and key ~= "overrides" and key ~= "templateOnly" then
      loadState.problems[#loadState.problems + 1] = "The ref " .. nodeTable.ref .. " in " .. filePath .. " has the field " .. key ..
        ", which a ref changes in its overrides"
    end
  end
  if #loadState.problems > problemCount then
    return false
  end

  if sourceNode.ref and not resolveNodeReference(loadState, sourceNode, filePath) then
    return false
  end

  local clonedNode = cloneNodeWithOverrides(sourceNode, nodeTable.overrides)
  clonedNode.id = nodeTable.id

  for key, value in pairs(clonedNode) do
    if key ~= "templateOnly" then
      nodeTable[key] = value
    end
  end
  nodeTable.overrides = nil
  nodeTable.ref = nil
  nodeTable.originalRef = originalRef
  return true
end

local resolveRefsRecursively

-- Returns the nodes whose refs and whose held nodes' refs resolve, each resolved, leaving out each one with a ref that doesn't
---@param loadState AnimationLoadState
---@param nodes table[]
---@param filePath string the path of the file the nodes are in
---@param visitedTables table<table, boolean> the nodes resolved so far under the same top-level node
---@return table[]
local function resolveNodes(loadState, nodes, filePath, visitedTables)
  local resolved = {}
  for _, node in ipairs(nodes) do
    if resolveRefsRecursively(loadState, node, filePath, visitedTables) then
      resolved[#resolved + 1] = node
    end
  end
  return resolved
end

-- Resolves the refs in the node and the nodes it holds, leaving out each held node whose ref doesn't resolve. Returns false if the
-- node's own ref doesn't, adding a problem unless reading the file it names did already.
---@param loadState AnimationLoadState
---@param nodeTable table
---@param filePath string the path of the file the node is in
---@param visitedTables table<table, boolean> the nodes resolved so far under the same top-level node
---@return boolean resolved
function resolveRefsRecursively(loadState, nodeTable, filePath, visitedTables)
  if visitedTables[nodeTable] ~= nil then
    loadState.problems[#loadState.problems + 1] = "The ref " .. tostring(nodeTable.ref) .. " in " .. filePath .. " refs itself"
    return false
  end
  visitedTables[nodeTable] = true

  if nodeTable.ref ~= nil then
    if nodeTable.ref:match("%.json$") then
      local referencedPath = referencedFilePath(loadState, nodeTable.ref, filePath)
      local referencedFileTable = referencedPath and loadState.files[referencedPath]
      if not referencedFileTable then
        return false
      end
      nodeTable.ref = nil
      nodeTable.children = deepcpy(referencedFileTable.drawables)
    elseif not resolveNodeReference(loadState, nodeTable, filePath) then
      return false
    end
  end

  if nodeTable.children then
    nodeTable.children = resolveNodes(loadState, nodeTable.children, filePath, visitedTables)
  end
  if nodeTable.states then
    for _, stateName in ipairs(tableUtils.getKeys(nodeTable.states)) do
      nodeTable.states[stateName] = resolveNodes(loadState, nodeTable.states[stateName], filePath, visitedTables)
    end
  end
  return true
end

-- Calls fn with each node under the nodes and its parent, each before its children, in draw order
---@param nodes Drawable[]
---@param fn fun(node: Drawable, parent: Drawable?)
---@param parent Drawable? the node the nodes are children of
local function forEachNode(nodes, fn, parent)
  for _, node in ipairs(nodes) do
    fn(node, parent)
    forEachNode(node.children, fn, node)
  end
end

-- Returns each node's transform from the scene's origin, as it is when the data loads
---@param drawables Drawable[]
---@return table<Drawable, love.Transform>
local function worldTransforms(drawables)
  local worlds = {}
  local identity = love.math.newTransform()
  local nodeTransform = love.math.newTransform()
  forEachNode(drawables, function(node, parent)
    worlds[node] = (worlds[parent] or identity):clone():apply(node:writeTransformTo(nodeTransform))
  end)
  return worlds
end

-- Returns each image the nodes draw once, in draw order
---@param drawables Drawable[]
---@return love.Texture[]
local function drawnImages(drawables)
  local textures = {}
  local seen = {}
  forEachNode(drawables, function(node)
    if node.texture and not seen[node.texture] then
      seen[node.texture] = true
      textures[#textures + 1] = node.texture
    end
  end)
  return textures
end

-- Packs the images the nodes draw into atlas pages so their draws batch, each node drawing its region
---@param drawables Drawable[] drawables built from a file, whose images only they draw
local function moveOntoAtlas(drawables)
  local regions = TextureAtlas.build(drawnImages(drawables))
  forEachNode(drawables, function(node)
    local region = regions[node.texture]
    if region then
      node.texture = region.texture
      node.quad = region.quad
    end
  end)
end

-- Frees the images the file loaded that no node draws any more, as baking and the atlas took them off their nodes
---@param drawables Drawable[]
---@param images SharedImages the images loaded for the file
local function releaseUndrawnImages(drawables, images)
  local drawn = {}
  for _, texture in ipairs(drawnImages(drawables)) do
    drawn[texture] = true
  end
  for _, loaded in pairs(images.loaded) do
    if not drawn[loaded.texture] then
      loaded.texture:release()
    end
  end
end

-- Errors listing the problems, if there are any, for a caller whose data is made in code or whose files were validated before, so
-- that a problem is a mistake in the game
---@param problems string[]
---@param what string what was loaded, written before the problems
function AnimationLoader.assertNoProblems(problems, what)
  if #problems > 0 then
    error(what .. " has problems:\n" .. table.concat(problems, "\n"), 2)
  end
end

-- Builds the drawables of animation data that has no refs left to resolve and starts their tracks, leaving out each node with a
-- problem, which it adds
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param rootData table the animation data, with its nodes in drawables
---@param animator Animator? the animator the tracks run on, its owner updates it, needed only when the data has tracks
---@param images SharedImages? the images already loaded for the data's file paths, none when left out
---@param problems string[]
---@return Drawable[] drawables
---@return SharedImages images the images loaded for the data's file paths
local function buildDrawables(rootFolders, rootData, animator, images, problems)
  local drawables = {}
  images = images or SharedImages()
  for _, data in ipairs(rootData.drawables) do
    local drawable = loadDrawables(rootFolders, data, images, nil, problems)
    if drawable then
      AnimationLoader.startTracks(drawable, animator)
      drawables[#drawables+1] = drawable
    end
  end
  return drawables, images
end

-- Reads an animation file and the files it refs, and returns its data with every ref resolved, which loadFromData builds. Adds a
-- problem for each thing in the files that can't be read or resolved, leaving out each node with a ref that doesn't resolve, and
-- returns nil if the file itself can't be read.
---@param rootFolders string[] the folders image file paths and file refs are written from, each tried in order
---@param filePath string the full path of the file to read
---@param problems string[]? the list the problems are added to; left out, it errors listing them
---@return table? rootData the animation data, with its nodes in drawables
function AnimationLoader.readFile(rootFolders, filePath, problems)
  ---@type AnimationLoadState
  local loadState = {rootFolders = rootFolders, files = {}, nodesById = {}, refPaths = {}, problems = problems or {}}
  readFileAndIndexIds(loadState, filePath)
  local rootData = loadState.files[filePath]
  if rootData then
    local resolved = {}
    for _, drawable in ipairs(rootData.drawables) do
      if resolveRefsRecursively(loadState, drawable, filePath, {}) then
        resolved[#resolved + 1] = drawable
      end
    end
    rootData.drawables = resolved
  end
  if not problems then
    AnimationLoader.assertNoProblems(loadState.problems, filePath)
  end
  return rootData or nil
end

-- Loads the drawables of an animation file, leaving out each part with a problem, which it adds. With a window, the
-- parts that never change are baked into images at the given density, so the caller reloads the file when that
-- density changes.
---@param rootFolders string[] the folders image file paths and file refs are written from, each tried in order
---@param filePath string the full path of the file to load
---@param animator Animator the animator the tracks run on, its owner updates it
---@param drawScale number the pixel density the drawables are drawn at, GAME:newCanvasSnappedScale() for the canvas
---@param problems string[]? the list the problems are added to; left out, it errors listing them
---@return Drawable[] drawables all the objects with their tracks running
function AnimationLoader.loadFromFile(rootFolders, filePath, animator, drawScale, problems)
  local ownProblems = problems or {}
  local rootData = AnimationLoader.readFile(rootFolders, filePath, ownProblems)
  local drawables, images = {}, nil
  if rootData then
    drawables, images = buildDrawables(rootFolders, rootData, animator, nil, ownProblems)
  end
  if not problems then
    AnimationLoader.assertNoProblems(ownProblems, filePath)
  end
  -- without a window there is nothing to draw run images or pages with
  if images and love.graphics.isActive() then
    AnimationBaker.bake(drawables, worldTransforms(drawables), drawScale)
    moveOntoAtlas(drawables)
    releaseUndrawnImages(drawables, images)
  end
  return drawables
end

-- Frees the images the drawables loadFromFile returned draw, their run images included, once nothing draws them any more.
-- An image holds memory the garbage collector doesn't see, so a caller replacing its drawables frees the old ones at once.
---@param drawables Drawable[] the drawables loadFromFile returned
function AnimationLoader.releaseImages(drawables)
  for _, texture in ipairs(drawnImages(drawables)) do
    texture:release()
  end
  forEachNode(drawables, function(node)
    local bakedRun = node.bakedRun
    if bakedRun then
      bakedRun.texture:release()
    end
  end)
end

-- Loads the drawables of animation data with no refs left to resolve, such as data made in code, leaving out each
-- part with a problem, which it adds. Builds given the same shared images draw each image file from one texture.
---@param rootFolders string[] the folders image file paths are written from, each tried in order, none for data with no file paths
---@param rootData table the animation data, with its nodes in drawables
---@param animator Animator? the animator the tracks run on, its owner updates it, needed only when the data has tracks
---@param images SharedImages? the images the builds sharing it loaded so far; left out, the build loads its own
---@param problems string[]? the list the problems are added to; left out, it errors listing them
---@return Drawable[] drawables
function AnimationLoader.loadFromData(rootFolders, rootData, animator, images, problems)
  local ownProblems = problems or {}
  local drawables = buildDrawables(rootFolders, rootData, animator, images, ownProblems)
  if not problems then
    AnimationLoader.assertNoProblems(ownProblems, "The animation data")
  end
  return drawables
end

-- Builds a node that has no refs left to resolve as a child of a drawable already built, for a caller that adds it to the drawable's
-- children and starts its tracks once it is drawn. Like the drawable's other children, a shape or sliced image with no size fills
-- the drawable.
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param parent Drawable the drawable the node is a child of
---@param node table the node as an animation file writes it
---@param images SharedImages the images the builds sharing it loaded so far, see loadFromData
---@param problems string[] the list the problems of the node are added to
---@return Drawable? child nil for a template, which isn't drawn, or a node with a problem
function AnimationLoader.buildChild(rootFolders, parent, node, images, problems)
  return loadDrawables(rootFolders, node, images, parent, problems)
end

-- Draws a scene's drawables in order, starting from the default blend mode the nodes assume and restoring the graphics state afterwards so their colors don't leak into what draws next.
-- Each node only pushes its transform, saving and restoring the whole state once per scene instead of once per node.
---@param drawables Drawable[] the drawables loadFromFile returned
function AnimationLoader.drawDrawables(drawables)
  love.graphics.push("all")
  love.graphics.setBlendMode("alpha", "alphamultiply")
  for _, drawable in ipairs(drawables) do
    drawable:draw()
  end
  love.graphics.pop()
end

return AnimationLoader
