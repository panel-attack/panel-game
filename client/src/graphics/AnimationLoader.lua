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

-- Errors if the track's repeat isn't one of TRACK_REPEATS, it still uses the old loopTrack or yoyo booleans,
-- or it repeats without taking any time, which would start it over forever within one update
local function validateTrackRepeat(track)
  if track.loopTrack ~= nil or track.yoyo ~= nil then
    error("Animation tracks repeat with \"repeat\": \"loop\" or \"yoyo\" instead of loopTrack or yoyo")
  end
  if track["repeat"] ~= nil and not TRACK_REPEATS[track["repeat"]] then
    error("Unknown track repeat " .. tostring(track["repeat"]) .. ", use \"none\", \"loop\" or \"yoyo\"")
  end
  if track["repeat"] == "loop" or track["repeat"] == "yoyo" then
    local seconds = 0
    for _, step in ipairs(track.steps) do
      seconds = seconds + (step.durationSeconds or 0) + (step.delaySeconds or 0)
    end
    if seconds <= 0 then
      error("A repeating animation track takes no time, give one of its steps a duration")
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

-- Errors if a step of the track animates a property the target has no number for, as nothing would be drawn with it
---@param target Drawable
---@param track table the track as an animation file writes it
local function validateTrackProperties(target, track)
  for _, step in ipairs(track.steps) do
    for _, property in ipairs(tableUtils.getKeys(step.animateProperties)) do
      if type(target[property]) ~= "number" then
        target:refuse("has a track animating " .. tostring(property) .. ", which it doesn't have")
      end
    end
  end
end

-- Starts the track on the target in the animator, from its first step
---@param target Drawable the drawable whose properties the track changes
---@param track table the track as an animation file writes it
---@param animator Animator
function AnimationLoader.playTrack(target, track, animator)
  validateTrackRepeat(track)
  validateTrackProperties(target, track)
  buildTrackStep(target, track, 1, 1, animator)
end

-- Errors if the drawable's tracks can't run, and records the value its node gives each property they animate, which startTracks puts
-- back each time it starts them
---@param drawable Drawable
local function prepareTracks(drawable)
  if #drawable.animationTracks == 0 then
    return
  end
  drawable.trackStartValues = {}
  for _, track in ipairs(drawable.animationTracks) do
    validateTrackRepeat(track)
    validateTrackProperties(drawable, track)
    for _, step in ipairs(track.steps) do
      for property in pairs(step.animateProperties) do
        drawable.trackStartValues[property] = drawable[property]
      end
    end
  end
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

-- Returns the image the node draws, loaded if it gives a file path, or nil for a node that draws no image
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param animationData table the node as the animation file writes it
---@param images SharedImages the images the builds sharing it loaded so far
---@return love.Texture?
local function imageOf(rootFolders, animationData, images)
  if animationData.filePath then
    return images:get(rootFolders, animationData.filePath, animationData.wrap or "clamp")
  end
  local texture = animationData.texture
  if texture and animationData.wrap == "repeat" then
    texture:setWrap("repeat", "repeat")
  end
  return texture
end

-- Returns whether the class of drawable takes the field of a node, itself or through a class it extends
---@param drawableClass Drawable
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

-- Errors if the node has a field its class of drawable doesn't take, which would change nothing drawn
---@param animationData table the node as the animation file writes it
---@param drawableClass Drawable
local function validateFields(animationData, drawableClass)
  for _, field in ipairs(tableUtils.getKeys(animationData)) do
    if not takesField(drawableClass, field) then
      local kinds = kindsTaking(field)
      local has = "The " .. Drawable.nameOf(drawableClass.KIND, animationData.id) .. " has the field " .. tostring(field)
      error(has .. (kinds == "" and ", which no drawable has" or ", which only " .. kinds .. " has"))
    end
  end
end

-- Returns the class of drawable the node is built as: the one its type names, or with no type an image if it has one, or else a
-- container. Errors if no class has its type.
---@param animationData table the node as the animation file writes it
---@return Drawable drawableClass
local function classOf(animationData)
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
  error("The drawable " .. tostring(animationData.id) .. " has the unknown type " .. tostring(typeName) .. ", use " ..
          listedWithOr(typeNames) .. ", or no type for an image or a container")
end

-- Loads one drawable from the given animation data, as the class of drawable the node is, its tracks checked but not started.
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param images SharedImages the images the builds sharing it loaded so far
---@param parent Drawable? the drawable the node is a child of
---@return Drawable? drawable nil if it didn't need to be loaded
local function loadDrawables(rootFolders, animationData, images, parent)
  if animationData.ref == nil and animationData.templateOnly then
    return nil
  end

  local size = animationData.size
  if size and size.width ~= nil and animationData.xScale ~= nil then
    error("Node has both xScale and width set, pick only one way to specify the width")
  end
  if size and size.height ~= nil and animationData.yScale ~= nil then
    error("Node has both yScale and height set, pick only one way to specify the height")
  end
  if animationData.states then
    error("The drawable " .. tostring(animationData.id) .. " has states, which only the top-level drawable of a UI style file has")
  end
  local drawableClass = classOf(animationData)
  validateFields(animationData, drawableClass)
  local obj = drawableClass(animationData, parent, imageOf(rootFolders, animationData, images))

  -- a drawable filling its parent has the parent's size, which can be nothing
  local hasSize = obj.fillsParent or (obj.width or 0) > 0 and (obj.height or 0) > 0
  if obj.anchor ~= "topLeft" and not hasSize then
    error("Objects must have width and height if you have a non top left anchor")
  end
  if obj.pivot ~= "topLeft" and not hasSize then
    error("Objects must have width and height if you have a non top left pivot")
  end

  prepareTracks(obj)
  for _, childData in ipairs(animationData.children or {}) do
    local drawable = loadDrawables(rootFolders, childData, images, obj)
    if drawable then
      obj.children[#obj.children+1] = drawable
    end
  end

  return obj
end

function AnimationLoader.applyOverridesRecursively(destinationTable, overridesTable)
    for key, overrideValue in pairs(overridesTable) do
        local destinationValue = destinationTable[key]

        if type(overrideValue) == "table"
        and type(destinationValue) == "table" then
            AnimationLoader.applyOverridesRecursively(destinationValue, overrideValue)
        else
            destinationTable[key] = overrideValue
        end
    end
end

function AnimationLoader.cloneNodeWithOverrides(sourceNode, overridesTable)
    assert(sourceNode and sourceNode.id)
    local clonedNode = deepcpy(sourceNode)

    if overridesTable ~= nil then
        AnimationLoader.applyOverridesRecursively(clonedNode, overridesTable)
    end

    return clonedNode
end

-- Returns the path of the file a ref imports in the first of the root folders that has it, refs are written from the root folders
-- like image file paths
---@param rootFolders string[] each tried in order
---@param ref string
---@param filePath string the path of the file the ref is in
---@return string
local function referencedFilePath(rootFolders, ref, filePath)
    if ref:find("..", 1, true) then
      error("The ref " .. ref .. " in " .. filePath .. " steps up a folder, refs are written from the root folder")
    end
    local writtenPath = ref:match("(.*%.json)")
    for _, rootFolder in ipairs(rootFolders) do
      if FileUtils.exists(rootFolder .. writtenPath) then
        return rootFolder .. writtenPath
      end
    end
    error("The ref " .. ref .. " in " .. filePath .. " names a file in none of " .. table.concat(rootFolders, " or "))
end

-- Calls fn with each node the node holds: its children, then the drawables of each of its states, the states in name order
---@param nodeTable table a node as an animation file writes it
---@param fn fun(heldNode: table)
local function forEachHeldNode(nodeTable, fn)
  for _, childNode in ipairs(nodeTable.children or {}) do
    fn(childNode)
  end
  if nodeTable.states then
    for _, stateName in ipairs(tableUtils.getKeys(nodeTable.states)) do
      for _, stateNode in ipairs(nodeTable.states[stateName]) do
        fn(stateNode)
      end
    end
  end
end

-- Indexes the drawables of each of the node's states, the states in name order. A drawable at the top of a state's list may have
-- the id of one at the top of another state's list when it is written the same, as it is one drawable the two states share (see
-- UIStyle), so it is indexed once. Errors naming the file, the id and the states for a shared id written differently.
---@param rootFolders string[]
---@param nodeTable table a node as an animation file writes it
---@param filePath string the path of the file the node is in
---@param idLookupTable table<string, table>
---@param loadedFileTables table<string, table>
local function indexStateNodes(rootFolders, nodeTable, filePath, idLookupTable, loadedFileTables)
  if not nodeTable.states then
    return
  end
  local sharedNodes = {}
  for _, stateName in ipairs(tableUtils.getKeys(nodeTable.states)) do
    for _, stateNode in ipairs(nodeTable.states[stateName]) do
      local shared = stateNode.id and sharedNodes[stateNode.id]
      if shared and shared.stateName ~= stateName then
        if not tableUtils.deep_content_equal(shared.node, stateNode) then
          error(filePath .. " has the id " .. stateNode.id .. " in the states " .. shared.stateName .. " and " .. stateName ..
                  " written differently, but two states share a drawable only by writing it the same in both")
        end
      else
        if stateNode.id then
          sharedNodes[stateNode.id] = {node = stateNode, stateName = stateName}
        end
        AnimationLoader.indexNodesRecursively(rootFolders, stateNode, filePath, idLookupTable, loadedFileTables)
      end
    end
  end
end

-- Loads all files referenced and records a map of ID's to their nodes
function AnimationLoader.indexNodesRecursively(rootFolders, nodeTable, filePath, idLookupTable, loadedFileTables)
    if nodeTable.ref ~= nil and nodeTable.ref:match("(.*%.json)#?") then
      local referencedPath = referencedFilePath(rootFolders, nodeTable.ref, filePath)
      AnimationLoader.readFileAndCollectIdsRecursively(rootFolders, referencedPath, loadedFileTables, idLookupTable)
    end
    if nodeTable.id ~= nil then
        local qualifiedId = nodeTable.id

        if idLookupTable[qualifiedId] ~= nil then
            error("Duplicate id detected: " .. qualifiedId)
        end

        idLookupTable[qualifiedId] = nodeTable
    end

    for _, childNode in ipairs(nodeTable.children or {}) do
        AnimationLoader.indexNodesRecursively(rootFolders, childNode, filePath, idLookupTable, loadedFileTables)
    end
    indexStateNodes(rootFolders, nodeTable, filePath, idLookupTable, loadedFileTables)
end

function AnimationLoader.readFileAndCollectIdsRecursively(rootFolders, filePath, loadedFileTables, idLookupTable)
    if loadedFileTables[filePath] ~= nil then
        return
    end

    local sceneTable, failure, decodeError = FileUtils.readJsonFile(filePath)
    if failure == "decode" then
      error(filePath .. " isn't valid JSON: " .. decodeError, 0)
    elseif sceneTable == nil then
      error("Couldn't read the animation file " .. filePath, 0)
    end

    sceneTable.filePath = filePath
    loadedFileTables[filePath] = sceneTable

    if sceneTable.drawables ~= nil then
        for _, drawableNode in ipairs(sceneTable.drawables) do
            AnimationLoader.indexNodesRecursively(rootFolders, drawableNode, filePath, idLookupTable, loadedFileTables)
        end
    end
end

-- Changes the nodeTable so it has all the same properties as the reference with overrides applied. Recursive.
function AnimationLoader.resolveNodeReference(nodeTable, idLookupTable)
    if nodeTable.ref == nil then
      return
    end

    local originalRef = nodeTable.ref:match("#(.+)$")

    if originalRef == nil then
      originalRef = nodeTable.ref
    end
    assert(originalRef ~= nil)
    local sourceNode = idLookupTable[originalRef]
    
    if sourceNode == nil then
        error("Unknown ref: " .. tostring(originalRef))
    end

    -- Validate the reference doesn't have invalid keys, the user likely intended overrides.
    for key in pairs(nodeTable) do
      if key ~= "id" and key ~= "ref" and key ~= "overrides" and key ~= "templateOnly" then
        error("Reference has unexpected key " .. key .. " did you mean to override instead?")
      end
    end

    if sourceNode.ref then
      AnimationLoader.resolveNodeReference(sourceNode, idLookupTable)
    end

    local clonedNode = AnimationLoader.cloneNodeWithOverrides(
        sourceNode,
        nodeTable.overrides
    )
    clonedNode.id = nodeTable.id

    for key, value in pairs(clonedNode) do
      if key ~= "templateOnly" then
        nodeTable[key] = value
      end
    end
    nodeTable.overrides = nil
    nodeTable.ref = nil
    nodeTable.originalRef = originalRef
    
end

-- Resolves the refs in the node and its children
---@param filePath string the path of the file the node is in
function AnimationLoader.resolveRefsRecursively(rootFolders, nodeTable, filePath, loadedFileTables, idLookupTable, visitedTables)
    if type(nodeTable) ~= "table" then
        return
    end

    if visitedTables[nodeTable] ~= nil then
        error("Circular ref detected at " .. tostring(nodeTable.ref))
    end

    visitedTables[nodeTable] = true

    if nodeTable.ref ~= nil then

        if nodeTable.ref:match("%.json$") then
            local referencedFileTable = loadedFileTables[referencedFilePath(rootFolders, nodeTable.ref, filePath)]

            nodeTable.ref = nil
            -- every import gets its own copy, so importing a file twice neither shares nodes nor looks circular
            nodeTable.children = deepcpy(referencedFileTable.drawables)
        else
            AnimationLoader.resolveNodeReference(nodeTable, idLookupTable)
        end
    end

    forEachHeldNode(nodeTable, function(heldNode)
        AnimationLoader.resolveRefsRecursively(rootFolders, heldNode, filePath, loadedFileTables, idLookupTable, visitedTables)
    end)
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

-- Builds the drawables of animation data that has no refs left to resolve and starts their tracks
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param rootData table the animation data, with its nodes in drawables
---@param animator Animator? the animator the tracks run on, its owner updates it, needed only when the data has tracks
---@param images SharedImages? the images already loaded for the data's file paths, none when left out
---@return Drawable[] drawables
---@return SharedImages images the images loaded for the data's file paths
local function buildDrawables(rootFolders, rootData, animator, images)
  local drawables = {}
  images = images or SharedImages()
  for _, data in ipairs(rootData.drawables) do
    local drawable = loadDrawables(rootFolders, data, images)
    if drawable then
      AnimationLoader.startTracks(drawable, animator)
      drawables[#drawables+1] = drawable
    end
  end
  return drawables, images
end

-- Reads an animation file and the files it refs, and returns its data with every ref resolved, which loadFromData builds
---@param rootFolders string[] the folders image file paths and file refs are written from, each tried in order
---@param filePath string the full path of the file to read
---@return table rootData the animation data, with its nodes in drawables
function AnimationLoader.readFile(rootFolders, filePath)
  local loadedFileTables = {}   -- filePath → parsed table
  local idLookupTable   = {}    -- "id" → node table

  AnimationLoader.readFileAndCollectIdsRecursively(rootFolders, filePath, loadedFileTables, idLookupTable)

  local rootData = loadedFileTables[filePath]

  for _, drawable in ipairs(rootData.drawables) do
    AnimationLoader.resolveRefsRecursively(rootFolders, drawable, filePath, loadedFileTables, idLookupTable, {})
  end
  return rootData
end

-- Loads all drawables for a animation file.
-- When a window can draw them, the parts that never change are baked into one image per run at the given density, as far as the
-- longer side of the canvas either way it is turned, and the images left are packed into atlas pages, so the caller reloads the file
-- when the density it draws at changes. Only the file's drawables draw its images, so releaseImages can free them.
---@param rootFolders string[] the folders image file paths and file refs are written from, each tried in order
---@param filePath string the full path of the file to load
---@param animator Animator the animator the tracks run on, its owner updates it
---@param drawScale number the pixel density the drawables are drawn at, GAME:newCanvasSnappedScale() for the canvas
---@return Drawable[] drawables all the objects with their tracks running
function AnimationLoader.loadFromFile(rootFolders, filePath, animator, drawScale)
  local rootData = AnimationLoader.readFile(rootFolders, filePath)

  local drawables, images = buildDrawables(rootFolders, rootData, animator)
  -- without a window there is nothing to draw run images or pages with
  if love.graphics.isActive() then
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
    if node.bakedRun then
      node.bakedRun.texture:release()
    end
  end)
end

-- Loads the drawables of animation data that has no refs left to resolve, such as data made in code, drawing each part on its own.
-- Data made in code can give a node a texture, an image that's already loaded, in place of its filePath.
-- Builds given the same shared images draw each image file from one texture, loaded by the first build that needs it; the tracks
-- change the data as they run, so each build takes its own copy of data that has tracks.
---@param rootFolders string[] the folders image file paths are written from, each tried in order, none for data with no file paths
---@param rootData table the animation data, with its nodes in drawables
---@param animator Animator? the animator the tracks run on, its owner updates it, needed only when the data has tracks
---@param images SharedImages? the images the builds sharing it loaded so far; left out, the build loads its own
---@return Drawable[] drawables
function AnimationLoader.loadFromData(rootFolders, rootData, animator, images)
  return (buildDrawables(rootFolders, rootData, animator, images))
end

-- Builds a node that has no refs left to resolve as a child of a drawable already built, for a caller that adds it to the drawable's
-- children and starts its tracks once it is drawn. Like the drawable's other children, a shape or sliced image with no size fills
-- the drawable.
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param parent Drawable the drawable the node is a child of
---@param node table the node as an animation file writes it
---@param images SharedImages the images the builds sharing it loaded so far, see loadFromData
---@return Drawable? child nil for a template, which isn't drawn
function AnimationLoader.buildChild(rootFolders, parent, node, images)
  return loadDrawables(rootFolders, node, images, parent)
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
