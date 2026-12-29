local AnimationLoader = require("client.src.graphics.AnimationLoader")
local Animator = require("client.src.graphics.Animator")
local ImageDrawable = require("client.src.graphics.drawables.ImageDrawable")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local TestUtils = require("common.tests.TestUtils")

local assertEqual = TestUtils.assertEqual
-- the density files are loaded for, the canvas's at its smallest
local DRAW_SCALE = 1

-- Helper function to check if a value is approximately equal (for floating point comparisons)
local function assertApproxEqual(actual, expected, tolerance, message)
  tolerance = tolerance or 0.001
  if math.abs(actual - expected) > tolerance then
    error(string.format("%s: Expected %f (±%f), got %f", message or "Approximation failed", expected, tolerance, actual))
  end
end

-- Test basic JSON loading
local function testBasicJSONLoading()
  print("Testing basic JSON loading...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "basic.json", Animator(), DRAW_SCALE)
  
  assertEqual(#results, 1, "Should load exactly one drawable")
  
  local drawable = results[1]
  assertEqual(drawable.id, "BasicElement", "ID should match")
  assertEqual(drawable.x, 100, "X position should match")
  assertEqual(drawable.y, 200, "Y position should match")
  assertApproxEqual(drawable.alpha, 0.8, nil, "Alpha should match")
  assertEqual(drawable.anchor, "center", "Anchor should match")
  assertEqual(drawable.pivot, "center", "Pivot should match")
  assertApproxEqual(drawable.rotation, 0.5, nil, "Rotation should match")
  assertApproxEqual(drawable.xScale, 0.781, nil, "X scale should match")
  assertApproxEqual(drawable.yScale, 1.171875, nil, "Y scale should match")
  assertEqual(drawable.blendMode, "add", "Blend mode should match")
  assertEqual(drawable.alphaMode, "premultiplied", "Alpha mode should match")
  
  print("✓ Basic JSON loading test passed")
end

-- Test loading a reference
local function testLoadingRef()
  print("Testing loading with reference...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "withRef.json", Animator(), DRAW_SCALE)
  
  assertEqual(#results, 2, "Should load exactly two drawables")
  
  local original = results[1]
  local referenced = results[2]
  
  assertEqual(original.id, "OriginalElement", "Original ID should match")
  assertEqual(referenced.originalRef, "OriginalElement", "Referenced element should have ref property")
  
  -- Both should have the same properties (reference should be resolved)
  assertEqual(original.x, referenced.x, "X positions should match")
  assertEqual(original.y, referenced.y, "Y positions should match")
  assertEqual(original.width, referenced.width, "Widths should match")
  assertEqual(original.height, referenced.height, "Heights should match")
  
  print("✓ Reference loading test passed")
end

-- Test loading a reference with overrides
local function testLoadingRefWithOverrides()
  print("Testing loading reference with overrides...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "withRefOverrides.json", Animator(), DRAW_SCALE)
  
  assertEqual(#results, 2, "Should load exactly two drawables")
  
  local base = results[1]
  local overridden = results[2]
  
  assertEqual(base.id, "BaseElement", "Base ID should match")
  assertEqual(overridden.originalRef, "BaseElement", "Overridden element should have ref property")
  
  -- Check that overrides were applied
  assertEqual(overridden.x, 200, "Overridden X position should match")
  assertEqual(overridden.y, 300, "Overridden Y position should match")
  assertApproxEqual(overridden.rotation, 1.57, nil, "Overridden rotation should match")
  
  -- Check that non-overridden properties remain the same
  assertEqual(overridden.width, base.width, "Non-overridden width should match base")
  assertEqual(overridden.height, base.height, "Non-overridden height should match base")
  
  -- Check that animation tracks were overridden
  assertEqual(#overridden.animationTracks, 1, "Should have one animation track")
  assertEqual(overridden.animationTracks[1]["repeat"], "yoyo", "Animation should be yoyo")
  assertEqual(overridden.animationTracks[1].steps[1].durationSeconds, 2.0, "Animation duration should be overridden")
  
  print("✓ Reference with overrides test passed")
end

-- Test loading a reference to one element in a different file
local function testLoadingRefToElementInDifferentFile()
  print("Testing loading reference to element in different file...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "externalRefToElement.json", Animator(), DRAW_SCALE)
  
  assertEqual(#results, 1)
  
  local localElement = results[1]
  assertEqual(localElement.originalRef, "ExternalElement")
  
  print("✓ Reference to element in different file test passed")
end

-- Test loading a reference that references a different file
local function testLoadingRefToDifferentFile()
  print("Testing loading reference to different file...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "withFileRef.json", Animator(), DRAW_SCALE)
  
  -- Should load local element + all elements from externalRef.json + overridden external element
  assertEqual(#results, 3, "Should load three drawables")
  
  local localElement = results[1]
  local externalFileRef = results[2]
  local overriddenExternal = results[3]
  
  assertEqual(localElement.id, "LocalElement", "Local element ID should match")
  
  -- The file reference should import all drawables from the external file as children
  assertEqual(#externalFileRef.children, 1, "File reference should have children from external file")
  assertEqual(externalFileRef.children[1].id, "ExternalElement", "Child should be the external element")
  
  -- Check that the overridden external element has the correct properties
  assertEqual(overriddenExternal.originalRef, "ExternalElement", "Should reference ExternalElement")
  assertEqual(overriddenExternal.x, 300, "Overridden X should match")
  assertEqual(overriddenExternal.y, 400, "Overridden Y should match")
  
  print("✓ Reference to different file test passed")
end

-- Test loading a reference to a file while loading from another file (nested file references)
local function testLoadingNestedFileReferences()
  print("Testing loading nested file references...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "nestedFileRef.json", Animator(), DRAW_SCALE)
  
  -- Should load nested element + all elements from withFileRef.json (which includes externalRef.json)
  assertEqual(#results, 2, "Should load two top-level drawables")
  
  local nestedElement = results[1]
  local fileRef = results[2]
  
  assertEqual(nestedElement.id, "NestedElement", "Nested element ID should match")
  
  -- The file reference should contain all the drawables from withFileRef.json
  assertEqual(#fileRef.children, 3, "File reference should have all children from withFileRef.json")
  
  -- Check that nested file references are properly resolved
  local localElement = fileRef.children[1]
  local externalFileRef = fileRef.children[2]
  local overriddenExternal = fileRef.children[3]
  
  assertEqual(localElement.id, "LocalElement", "Nested local element should be present")
  assertEqual(#externalFileRef.children, 1, "Nested external file ref should have children")
  assertEqual(externalFileRef.children[1].id, "ExternalElement", "Deeply nested element should be present")
  assertEqual(overriddenExternal.originalRef, "ExternalElement", "Nested override should reference correct element")
  
  print("✓ Nested file references test passed")
end

-- Test templateOnly property
local function testTemplateOnly()
  print("Testing templateOnly property...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "templateOnly.json", Animator(), DRAW_SCALE)
  
  -- Should only load 2 drawables: NormalElement and the referenced Template
  -- The Template itself should not be loaded directly because templateOnly=true
  assertEqual(#results, 2, "Should load exactly two drawables (normal element + referenced template)")
  
  local normalElement = results[1]
  local referencedTemplate = results[2]
  
  -- First drawable should be the normal element (not template-only)
  assertEqual(normalElement.id, "NormalElement", "First element should be NormalElement")
  assertEqual(normalElement.x, 200, "Normal element X should match")
  assertEqual(normalElement.y, 200, "Normal element Y should match")
  assertEqual(normalElement.width, 64, "Normal element width should match")
  assertEqual(normalElement.height, 64, "Normal element height should match")
  
  -- Check children of normal element - should only have 2 children (NormalChild + referenced ChildTemplate)
  -- ChildTemplate itself should not be loaded because templateOnly=true
  assertEqual(#normalElement.children, 2, "Normal element should have 2 children (normal child + referenced child template)")
  
  local normalChild = normalElement.children[1]
  local referencedChildTemplate = normalElement.children[2]
  
  assertEqual(normalChild.id, "NormalChild", "First child should be NormalChild")
  assertEqual(normalChild.x, 20, "Normal child X should match")
  assertEqual(normalChild.y, 20, "Normal child Y should match")
  
  assertEqual(referencedChildTemplate.originalRef, "ChildTemplate", "Second child should reference ChildTemplate")
  assertEqual(referencedChildTemplate.x, 30, "Referenced child template X should be overridden")
  assertEqual(referencedChildTemplate.y, 30, "Referenced child template Y should be overridden")
  
  -- Second drawable should be the referenced template with overrides applied
  assertEqual(referencedTemplate.originalRef, "Template", "Second element should reference Template")
  assertEqual(referencedTemplate.x, 300, "Referenced template X should be overridden")
  assertEqual(referencedTemplate.y, 300, "Referenced template Y should be overridden")
  assertApproxEqual(referencedTemplate.alpha, 0.8, nil, "Referenced template alpha should match template")
  
  print("✓ TemplateOnly test passed")
end

-- Test that anchor is preserved when overriding x position of a template
local function testAnchorPreservationWithXOverride()
  print("Testing anchor preservation with x position override...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "anchorOverrideTest.json", Animator(), DRAW_SCALE)
  
  -- Should load exactly two drawables (the referenced templates with overrides)
  -- The template itself should not be loaded because templateOnly=true
  assertEqual(#results, 2, "Should load exactly two drawables (referenced templates)")
  
  local firstOverride = results[1]
  local secondOverride = results[2]
  
  -- Test first override: only x position changed
  assertEqual(firstOverride.originalRef, "CenterAnchorTemplate", "First should reference CenterAnchorTemplate")
  assertEqual(firstOverride.x, 250, "X position should be overridden to 250")
  assertEqual(firstOverride.y, 100, "Y position should remain 100 (not overridden)")
  assertEqual(firstOverride.width, 64, "Width should match template")
  assertEqual(firstOverride.height, 64, "Height should match template")
  assertEqual(firstOverride.anchor, "center", "Anchor should remain 'center' from template")
  assertApproxEqual(firstOverride.alpha, 0.9, nil, "Alpha should match template")
  
  -- Verify that the anchor offset calculation works correctly with the new x position
  local anchorOffsetX, anchorOffsetY = firstOverride:anchorOffset(firstOverride.anchor)
  assertEqual(anchorOffsetX, 32, "Anchor offset X should be width/2 for center anchor")
  assertEqual(anchorOffsetY, 32, "Anchor offset Y should be height/2 for center anchor")
  
  -- Verify that the object transform calculation uses the correct anchor with the new x position
  local transformX, transformY = firstOverride:objectTransform()
  assertEqual(transformX, 218, "Transform X should be x - anchorOffsetX (250 - 32)")
  assertEqual(transformY, 68, "Transform Y should be y - anchorOffsetY (100 - 32)")
  
  -- Test second override: both position and size changed (like the Windows.json case)
  assertEqual(secondOverride.originalRef, "CenterAnchorTemplate", "Second should reference CenterAnchorTemplate")
  assertEqual(secondOverride.x, 0, "X position should be overridden to 0")
  assertEqual(secondOverride.y, 216, "Y position should be overridden to 216")
  assertEqual(secondOverride.anchor, "center", "Anchor should remain 'center' from template")
  assertApproxEqual(secondOverride.alpha, 0.9, nil, "Alpha should match template")
  
  -- Verify that the anchor offset calculation works correctly with the new size
  local anchorOffsetX2, anchorOffsetY2 = secondOverride:anchorOffset(secondOverride.anchor)
  assertApproxEqual(anchorOffsetX2, 32, nil, "Anchor offset X should be width/2 for center anchor (64/2)")
  assertApproxEqual(anchorOffsetY2, 32, nil, "Anchor offset Y should be height/2 for center anchor (64/2)")
  
  -- Verify that the object transform calculation uses the correct anchor with the new position and size
  local transformX2, transformY2 = secondOverride:objectTransform()
  assertApproxEqual(transformX2, -32, nil, "Transform X should be x - anchorOffsetX (0 - 32)")
  assertApproxEqual(transformY2, 184, nil, "Transform Y should be y - anchorOffsetY (216 - 32)")
  
  print("✓ Anchor preservation with x position override test passed")
end


-- Test that anchor is preserved when overriding x position of a template
local function testLoadingReferenceToReference()
  print("Testing reference to a reference...")
  
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "referenceToReferenceTest.json", Animator(), DRAW_SCALE)
  
  -- Should load exactly two drawables (the referenced templates with overrides)
  -- The template itself should not be loaded because templateOnly=true
  assertEqual(#results, 3, "Should load exactly 3 drawables")
  
  local drawable = results[1]
  local firstOverride = results[2]
  local secondOverride = results[3]
  
  assertEqual(drawable.id, "Element")
  assertEqual(drawable.originalRef, nil)
  assertEqual(drawable.x, 100)
  assertEqual(drawable.y, 100)

  assertEqual(firstOverride.id, "Element2")
  assertEqual(firstOverride.originalRef, "Element")
  assertEqual(firstOverride.x, 200)
  assertEqual(firstOverride.y, 100)
  
  assertEqual(secondOverride.id, nil)
  assertEqual(secondOverride.originalRef, "Element2")
  assertEqual(secondOverride.x, 200)
  assertEqual(secondOverride.y, 200)

  print("✓ Testing reference to a reference")
end

-- Tracks animate only when the animator they were loaded onto is updated
local function testTracksAnimateOnTheGivenAnimator()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local animator = Animator()
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "withRefOverrides.json", animator, DRAW_SCALE)
  local drawable = results[1]

  animator:update(0.5)
  assertApproxEqual(drawable.alpha, 0.75, nil, "The given animator should animate the drawable")
end

-- Nodes drawing the same file share one image so LÖVE can batch their draws
local function testNodesSharingAFileShareOneImage()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "withRefOverrides.json", Animator(), DRAW_SCALE)

  assertEqual(results[1].texture, results[2].texture, "Both nodes should draw the same image")
end

-- Nodes drawing different files draw from one atlas page, so LÖVE can batch them too
local function testNodesDrawingDifferentFilesShareOnePage()
  if not love.graphics.isActive() then
    -- without a window there is no atlas to draw into
    return
  end
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "twoImages.json", Animator(), DRAW_SCALE)

  assertEqual(results[1].texture, results[2].texture, "Both nodes should draw from the same page")
  assertEqual(results[2].width .. "x" .. results[2].height, "64x64", "The node should keep its image's size")
end

-- A repeated image scrolls across its whole texture, so it keeps a texture of its own
local function testRepeatedImageKeepsItsOwnTexture()
  if not love.graphics.isActive() then
    -- without a window there is no atlas to draw into
    return
  end
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "twoImages.json", Animator(), DRAW_SCALE)

  assert(results[3].texture ~= results[1].texture, "The repeated image should not draw from the page")
  assertEqual(assert(results[3].texture):getWrap(), "repeat", "The repeated image's texture should repeat")
end

-- Wrap is set on the shared image, so one file can't be both repeated and clamped
local function testOneFileCannotBeBothRepeatedAndClamped()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local loaded = pcall(AnimationLoader.loadFromFile, {testPath}, testPath .. "mixedWrap.json", Animator(), DRAW_SCALE)

  assertEqual(loaded, false, "Loading a file used with two wrap modes should fail")
end

-- A repeated image tiles over its size instead of stretching to it
local function testRepeatedImageTilesOverItsSize()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local drawable = AnimationLoader.loadFromFile({testPath}, testPath .. "repeatTiled.json", Animator(), DRAW_SCALE)[1]

  assertEqual(drawable.width, 128, "The tiled image should be as wide as its size")
  assertEqual(drawable.height, 96, "The tiled image should be as tall as its size")
  assertEqual(drawable.xScale, 1, "The tiled image should not be stretched across")
  assertEqual(drawable.yScale, 1, "The tiled image should not be stretched down")
end

-- A repeated image scrolls by whole pixels so its edges stay sharp
local function testRepeatedImageScrollsByWholePixels()
  if not love.graphics.isActive() then
    -- without a window nothing is drawn
    return
  end
  local testPath = "client/tests/AnimationLoaderTestData/"
  local image = ImageDrawable({wrap = "repeat"}, nil, love.graphics.newImage(testPath .. "test_image.png"))
  image.scrollX = 10.7
  image.scrollY = -3.2

  AnimationLoader.drawDrawables({image})

  local x, y = assert(image.quad):getViewport()
  assertEqual(x, 10, "The image should scroll across by whole pixels")
  assertEqual(y, -4, "The image should scroll down by whole pixels")
end

-- Animation data made in code can give an image that's already loaded instead of a file path
local function testLoadsDataWithALoadedImage()
  local image = love.graphics.newImage("client/tests/AnimationLoaderTestData/test_image.png")
  local data = {drawables = {{texture = image, size = {width = 128, height = 32}}}}

  local drawable = AnimationLoader.loadFromData({}, data, Animator())[1]

  assertEqual(drawable.texture, image, "The drawable should draw the given image")
  assertEqual(drawable.xScale, 2, "The image should be stretched across to its size")
  assertEqual(drawable.yScale, 0.5, "The image should be squashed down to its size")
end

-- An image given to the data can change after loading, as UpdatingImage's do, so data made in code draws each part on its own
local function testGivenImagesAreNotBaked()
  if not love.graphics.isActive() then
    -- without a window there is nothing to bake into
    return
  end
  local testPath = "client/tests/AnimationLoaderTestData/"
  local image = love.graphics.newImage(testPath .. "test_image.png")
  local otherImage = love.graphics.newImage(testPath .. "second_image.png")
  local data = {drawables = {{texture = image}, {texture = otherImage}}}

  local results = AnimationLoader.loadFromData({testPath}, data, Animator())

  assertEqual(results[1].bakedRun, nil, "The given images should not be baked")
  assertEqual(results[1].texture, image, "The given image should still draw itself")
end

-- Drawing a scene's drawables leaves the colour as it was for whatever draws next
local function testDrawDrawablesRestoresTheColour()
  if not love.graphics.isActive() then
    -- without a window there is no graphics state to check
    return
  end
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "withRefOverrides.json", Animator(), DRAW_SCALE)
  local canvas = love.graphics.newCanvas(64, 64)

  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.setColor(0.25, 0.5, 0.75, 1)
  AnimationLoader.drawDrawables(results)
  local r, g, b, a = love.graphics.getColor()
  love.graphics.pop()

  assertApproxEqual(r, 0.25, nil, "Red should be restored")
  assertApproxEqual(g, 0.5, nil, "Green should be restored")
  assertApproxEqual(b, 0.75, nil, "Blue should be restored")
  assertApproxEqual(a, 1, nil, "Alpha should be restored")
end

-- A node with the default blend mode draws with it even when the caller left a different one set
local function testDrawDrawablesDrawsWithTheDefaultBlendMode()
  if not love.graphics.isActive() then
    -- without a window there is no graphics state to check
    return
  end
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "withRef.json", Animator(), DRAW_SCALE)
  local canvas = love.graphics.newCanvas(64, 64)
  local blendModes = {}
  local originalDraw = love.graphics.draw
  love.graphics.draw = function(...)
    blendModes[#blendModes + 1] = love.graphics.getBlendMode()
    originalDraw(...)
  end

  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.setBlendMode("add")
  local ok, err = pcall(AnimationLoader.drawDrawables, results)
  love.graphics.pop()
  love.graphics.draw = originalDraw
  assert(ok, err)

  assert(#blendModes > 0, "Something should have been drawn")
  for _, blendMode in ipairs(blendModes) do
    assertEqual(blendMode, "alpha", "Nodes with the default blend mode should draw with alpha")
  end
end

-- A missing animation file fails with its path instead of a nil index
local function testMissingFileErrorsWithItsPath()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local loaded, err = pcall(AnimationLoader.loadFromFile, {testPath}, testPath .. "missing.json", Animator(), DRAW_SCALE)

  assertEqual(loaded, false, "Loading a missing file should fail")
  assert(tostring(err):find("missing.json", 1, true), "The error should name the file, got: " .. tostring(err))
end

-- Importing the same file twice under one parent is not a circular reference
local function testSameFileImportedTwiceUnderOneParent()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "twiceImported.json", Animator(), DRAW_SCALE)

  assertEqual(#results[1].children, 2, "Both imports should load")
  assertEqual(#results[1].children[1].children, 1, "The first import should hold the file's drawable")
  assertEqual(#results[1].children[2].children, 1, "The second import should hold the file's drawable")
end

-- Each import of a file gets its own track data, so one instance's tween state can't leak into another
local function testEachImportOwnsItsTracks()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "importedAtTwoRoots.json", Animator(), DRAW_SCALE)

  local firstTracks = results[1].children[1].animationTracks
  local secondTracks = results[2].children[1].animationTracks
  assert(firstTracks ~= secondTracks, "The two imports should not share their track tables")
end

-- A file in a subfolder writes its imports from the root folder, like image file paths
local function testImportsResolveFromTheRootFolder()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local results = AnimationLoader.loadFromFile({testPath}, testPath .. "subfolderImport.json", Animator(), DRAW_SCALE)

  local middle = results[1].children[1]
  assertEqual(middle.children[1].id, "Leaf", "parts/middle.json should import parts/leaf.json")
end

-- A ref that steps up a folder fails naming the ref and the file it is written in
local function testRefWithParentFolderErrors()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local loaded, err = pcall(AnimationLoader.loadFromFile, {testPath}, testPath .. "refWithParentFolder.json", Animator(), DRAW_SCALE)

  assertEqual(loaded, false, "Loading a ref with .. should fail")
  assert(tostring(err):find("parts/../externalRef.json", 1, true), "The error should name the ref, got: " .. tostring(err))
  assert(tostring(err):find("refWithParentFolder.json", 1, true), "The error should name the file, got: " .. tostring(err))
end

-- Returns the data of a node drawing a solid image of the given size and color, for drawing tests that don't need a file
local function solidNode(width, height, color, x, y, stencil)
  return {position = {x = x, y = y}, pivot = "topLeft", stencil = stencil, texture = TestUtils.solidImage(width, height, color)}
end

-- A masked node only draws where its own earlier siblings drew, not where an earlier masked node's siblings did
local function testStencilMasksDontLeakIntoLaterMasks()
  if not love.graphics.isActive() then
    -- without a window there is nothing to draw on
    return
  end
  local white, red, green = {1, 1, 1}, {1, 0, 0}, {0, 1, 0}
  local first = {children = {solidNode(2, 2, white, 0, 0, false), solidNode(1, 1, red, 0, 0, true)}}
  local second = {children = {solidNode(1, 1, white, 3, 3, false), solidNode(4, 4, green, 0, 0, true)}}
  local drawables = AnimationLoader.loadFromData({}, {drawables = {first, second}})
  local canvas = love.graphics.newCanvas(4, 4)

  love.graphics.push("all")
  love.graphics.setCanvas({canvas, stencil = true})
  love.graphics.clear(0, 0, 0, 1)
  AnimationLoader.drawDrawables(drawables)
  love.graphics.pop()
  local pixels = GraphicsUtil.readbackTexture(canvas)

  local r, g, b = pixels:getPixel(3, 3)
  assertEqual(r .. "," .. g .. "," .. b, "0,1,0", "The second masked node should draw inside its own mask")
  r, g, b = pixels:getPixel(1, 1)
  assertEqual(r .. "," .. g .. "," .. b, "1,1,1", "The second masked node should not draw inside the first node's mask")
end

-- A masked node that is placed away from its siblings still draws only where they drew
local function testStencilMaskStaysWhereTheSiblingsAre()
  if not love.graphics.isActive() then
    return
  end
  local group = {children = {solidNode(2, 2, {1, 1, 1}, 0, 0, false), solidNode(4, 4, {1, 0, 0}, 1, 1, true)}}
  local drawables = AnimationLoader.loadFromData({}, {drawables = {group}})

  local pixels = TestUtils.pixelsDrawnBy(4, 4, function()
    AnimationLoader.drawDrawables(drawables)
  end)

  TestUtils.assertPixel(pixels, 0, 0, {1, 1, 1}, "The mask left of the masked node")
  TestUtils.assertPixel(pixels, 1, 1, {1, 0, 0}, "The masked node inside the mask")
  TestUtils.assertPixel(pixels, 2, 2, TestUtils.BLACK, "The masked node outside the mask")
end

-- Run all tests
-- Returns the alpha of a node whose track fades it from 0 to 1 over a second, a quarter second after the track's first pass ends
local function alphaAfterOneTrackPass(fileName)
  local testPath = "client/tests/AnimationLoaderTestData/"
  local animator = Animator()
  local drawable = AnimationLoader.loadFromFile({testPath}, testPath .. fileName, animator, DRAW_SCALE)[1]
  animator:update(1)
  animator:update(0.25)
  return drawable.alpha
end

-- A track without repeat plays once and stays at its end
local function testTrackWithoutRepeatPlaysOnce()
  assertApproxEqual(alphaAfterOneTrackPass("repeatNone.json"), 1, nil, "The track should stay at its end")
end

-- A track that repeats with loop starts over from its first step
local function testRepeatLoopStartsOver()
  assertApproxEqual(alphaAfterOneTrackPass("repeatLoop.json"), 0.25, nil, "The track should start over")
end

-- A track that repeats with yoyo plays its steps backwards
local function testRepeatYoyoPlaysBackwards()
  assertApproxEqual(alphaAfterOneTrackPass("repeatYoyo.json"), 0.75, nil, "The track should play backwards")
end

-- Returns the alpha of a node fading from 0 to 1 over a second, after an update that ends half a second past the track's first pass
-- and a quarter second more
local function alphaAfterAnUpdatePastTheTrackEnd(fileName)
  local testPath = "client/tests/AnimationLoaderTestData/"
  local animator = Animator()
  local drawable = AnimationLoader.loadFromFile({testPath}, testPath .. fileName, animator, DRAW_SCALE)[1]
  animator:update(0.5)
  animator:update(1)
  animator:update(0.25)
  return drawable.alpha
end

-- A loop keeps the time an update ran past its end, so a looping track doesn't fall behind
local function testRepeatLoopKeepsTheTimePastItsEnd()
  assertApproxEqual(alphaAfterAnUpdatePastTheTrackEnd("repeatLoop.json"), 0.75, nil, "The loop should be three quarters through")
end

-- A yoyo keeps the time an update ran past its end, so it turns back on time
local function testRepeatYoyoKeepsTheTimePastItsEnd()
  assertApproxEqual(alphaAfterAnUpdatePastTheTrackEnd("repeatYoyo.json"), 0.25, nil, "The yoyo should be three quarters back")
end

-- The update that runs past a loop's end already shows the loop that far into its next pass
local function testRepeatLoopShowsTheTimePastItsEndOnTheSameUpdate()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local animator = Animator()
  local drawable = AnimationLoader.loadFromFile({testPath}, testPath .. "repeatLoop.json", animator, DRAW_SCALE)[1]
  animator:update(0.5)
  animator:update(0.75)
  assertApproxEqual(drawable.alpha, 0.25, nil, "The loop should be a quarter into its next pass")
end

-- A step keeps the time an update ran past its delay, so a delayed step starts on time
local function testDelayKeepsTheTimePastIt()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local animator = Animator()
  local drawable = AnimationLoader.loadFromFile({testPath}, testPath .. "repeatLoopDelayed.json", animator, DRAW_SCALE)[1]
  animator:update(0.25)
  animator:update(0.5)
  assertApproxEqual(drawable.alpha, 0.25, nil, "The step should be a quarter in after its delay")
end

-- A menu starts dozens of tracks each time its selection moves, so a step makes its tween and nothing more
local function testATrackStepMakesOnlyItsTween()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local animator = Animator()
  AnimationLoader.loadFromFile({testPath}, testPath .. "repeatLoop.json", animator, DRAW_SCALE)
  -- each update runs one pass of the loop's one second step
  local bytesPerStep = TestUtils.kilobytesAllocatedBy(10000, function()
    animator:update(1)
  end) * 1024 / 10000
  -- the tween and its tables of the values it goes between are about 670 bytes. A step that also made its own callbacks and
  -- table of its start values made about 1380
  assert(bytesPerStep < 1000, "a step made " .. bytesPerStep .. " bytes")
end

-- A repeating track that takes no time would start over forever within one update, so it fails instead
local function testRepeatingTrackWithoutLengthErrors()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local loaded, err = pcall(AnimationLoader.loadFromFile, {testPath}, testPath .. "repeatLoopWithoutLength.json", Animator(), DRAW_SCALE)

  assertEqual(loaded, false, "Loading a repeating track that takes no time should fail")
  assert(tostring(err):find("takes no time", 1, true), "The error should say why, got: " .. tostring(err))
end

-- An unknown repeat fails naming the value
local function testUnknownRepeatErrors()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local loaded, err = pcall(AnimationLoader.loadFromFile, {testPath}, testPath .. "repeatUnknown.json", Animator(), DRAW_SCALE)

  assertEqual(loaded, false, "Loading an unknown repeat should fail")
  assert(tostring(err):find("bounce", 1, true), "The error should name the value, got: " .. tostring(err))
end

-- The old loopTrack and yoyo booleans fail pointing at repeat instead of silently playing once
local function testOldRepeatBooleansError()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local loaded, err = pcall(AnimationLoader.loadFromFile, {testPath}, testPath .. "repeatOldLoopTrack.json", Animator(), DRAW_SCALE)

  assertEqual(loaded, false, "Loading loopTrack should fail")
  assert(tostring(err):find("repeat", 1, true), "The error should point at repeat, got: " .. tostring(err))
end

-- Returns the problems building the data finds, and the drawables built without the parts that have them
---@param data table animation data with no refs
---@param animator Animator?
---@return string[] problems
---@return Drawable[] drawables
local function problemsBuilding(data, animator)
  local problems = {}
  local drawables = AnimationLoader.loadFromData({}, data, animator, nil, problems)
  return problems, drawables
end

-- Asserts that building the data finds a problem, described with every one of the parts
---@param data table animation data with no refs
---@param animator Animator?
---@param problemParts string[]
local function assertDataHasAProblem(data, animator, problemParts)
  local problems = problemsBuilding(data, animator)

  local described = table.concat(problems, "\n")
  assert(#problems > 0, "The data should have a problem")
  for _, part in ipairs(problemParts) do
    assert(described:find(part, 1, true), "The problem should say " .. part .. ", got: " .. described)
  end
end

local function testFieldOnlyAnotherDrawableHasErrors()
  local data = {drawables = {{id = "Group", tint = {1, 0, 0}, children = {}}}}

  assertDataHasAProblem(data, nil, {"container Group", "tint", "an image"})
end

local function testFieldNoDrawableHasErrors()
  local data = {drawables = {{id = "Group", colour = {1, 0, 0}}}}

  assertDataHasAProblem(data, nil, {"container Group", "colour", "no drawable"})
end

local function testTrackOnAPropertyTheDrawableLacksErrors()
  local track = {steps = {{animateProperties = {alpha = 1}, durationSeconds = 1, easeType = "linear"}}}
  local data = {drawables = {{id = "Group", animationTracks = {track}}}}

  assertDataHasAProblem(data, Animator(), {"container Group", "alpha"})
end

-- Adds the paths of the animation files in the folder and the folders under it to the paths, in name order
---@param folder string
---@param paths string[]
local function collectAnimationFiles(folder, paths)
  for _, item in ipairs(love.filesystem.getDirectoryItems(folder)) do
    local path = folder .. "/" .. item
    if love.filesystem.getInfo(path, "directory") then
      collectAnimationFiles(path, paths)
    elseif item:match("%.json$") and item ~= "config.json" then
      paths[#paths + 1] = path
    end
  end
end

-- The files the game ships hold no field or track their drawables refuse
local function testShippedAnimationFilesLoad()
  local rootFolders = {
    {root = "client/assets/themes/Panel Attack Modern", files = "client/assets/themes/Panel Attack Modern/scenes"},
    {root = "client/assets/default_data/stages/Esme Terrace", files = "client/assets/default_data/stages/Esme Terrace"},
  }
  for _, folder in ipairs(rootFolders) do
    local paths = {}
    collectAnimationFiles(folder.files, paths)
    assert(#paths > 0, "There should be animation files in " .. folder.files)
    for _, path in ipairs(paths) do
      local loaded, result = pcall(AnimationLoader.loadFromFile, {folder.root .. "/"}, path, Animator(), DRAW_SCALE)
      assert(loaded, path .. " should load, got: " .. tostring(result))
      AnimationLoader.releaseImages(result)
    end
  end
end

-- Draws the drawables onto a black canvas of the given size, one pixel a unit, and returns its pixels
local function drawnPixels(drawables, width, height)
  return TestUtils.pixelsDrawnBy(width, height, function()
    AnimationLoader.drawDrawables(drawables)
  end)
end

local assertPixel = TestUtils.assertPixel

local BLACK = TestUtils.BLACK

-- Returns the drawables of shape data made in code
local function loadShapes(drawables)
  return AnimationLoader.loadFromData({}, {drawables = drawables})
end

-- A rectangle fills its size in its color and alpha
local function testRectangleFillsItsSizeInItsColorAndAlpha()
  local size = {width = 4, height = 3}
  local shapes = loadShapes({{type = "Rectangle", position = {x = 2, y = 1}, size = size, color = {1, 0, 0}, alpha = 0.5}})

  local pixels = drawnPixels(shapes, 8, 8)

  assertPixel(pixels, 2, 1, {0.5, 0, 0}, "The rectangle's first pixel")
  assertPixel(pixels, 5, 3, {0.5, 0, 0}, "The rectangle's last pixel")
  assertPixel(pixels, 6, 3, BLACK, "Right of the rectangle")
  assertPixel(pixels, 5, 4, BLACK, "Below the rectangle")
  assertPixel(pixels, 1, 1, BLACK, "Left of the rectangle")
end

-- A shape given no color is white
local function testShapeWithoutAColorIsWhite()
  local shapes = loadShapes({{type = "Rectangle", size = {width = 4, height = 4}}})

  assertPixel(drawnPixels(shapes, 4, 4), 2, 2, {1, 1, 1}, "The middle of the rectangle")
end

-- A rectangle with a line width draws only its outline
local function testRectangleWithALineWidthDrawsItsOutline()
  local size = {width = 10, height = 10}
  local shapes = loadShapes({{type = "Rectangle", position = {x = 4, y = 4}, size = size, lineWidth = 2, color = {0, 1, 0}}})

  local pixels = drawnPixels(shapes, 18, 18)

  assertPixel(pixels, 4, 9, {0, 1, 0}, "The left edge")
  assertPixel(pixels, 9, 13, {0, 1, 0}, "The bottom edge")
  assertPixel(pixels, 9, 9, BLACK, "The middle of an outline")
end

-- A rectangle with a corner radius leaves its corners empty
local function testRectangleWithACornerRadiusRoundsItsCorners()
  local shapes = loadShapes({{type = "Rectangle", size = {width = 12, height = 12}, cornerRadius = 6, color = {0, 0, 1}}})

  local pixels = drawnPixels(shapes, 12, 12)

  assertPixel(pixels, 0, 0, BLACK, "The rounded corner")
  assertPixel(pixels, 6, 0, {0, 0, 1}, "The middle of the top edge")
  assertPixel(pixels, 6, 6, {0, 0, 1}, "The middle")
end

-- Returns the lines drawing the shapes drew, each its points written as numbers rounded to hundredths with spaces between them
local function linesDrawnBy(shapes)
  local lines = {}
  local line = love.graphics.line
  love.graphics.line = function(points)
    local numbers = {}
    for i, number in ipairs(points) do
      numbers[i] = string.format("%g", math.floor(number * 100 + 0.5) / 100)
    end
    lines[#lines + 1] = table.concat(numbers, " ")
  end
  local ok, err = pcall(AnimationLoader.drawDrawables, shapes)
  love.graphics.line = line
  assert(ok, err)
  return lines
end

-- A dashed rectangle's dashes share its outline evenly from its top left, each a line through points along it that turns a corner
local function testDashedRectangleDrawsItsOutlineInDashes()
  local shapes = loadShapes({{type = "DashedRectangle", size = {width = 20, height = 10}, lineWidth = 1, dashLength = 4,
                              gapLength = 2}})

  local lines = linesDrawnBy(shapes)

  assertEqual(#lines, 10, "The dashes of a 60 long outline in dashes of 4 and gaps of 2")
  assertEqual(lines[1], "0 0 2 0 4 0", "The first dash, along the top from the corner")
  assertEqual(lines[4], "18 0 20 0 20 2", "The dash turning the top right corner")
end

-- A rounded dashed rectangle's dashes bend around its corners, stretched so a whole number of them share its outline
local function testRoundedDashedRectangleIsDashedAroundItsCorners()
  local shapes = loadShapes({{type = "DashedRectangle", size = {width = 40, height = 20}, lineWidth = 1, cornerRadius = 5,
                              dashLength = 4, gapLength = 2}})

  local lines = linesDrawnBy(shapes)

  local outlineLength = 2 * 30 + 2 * 10 + 2 * math.pi * 5
  assertEqual(#lines, math.floor(outlineLength / 6 + 0.5), "The dashes sharing the outline")
  assert(lines[1]:find("^5 0 "), "The first dash should start where the top edge leaves the corner, it is " .. lines[1])
  for _, line in ipairs(lines) do
    for number in line:gmatch("%S+") do
      local value = tonumber(number)
      assert(value and value >= 0 and value <= 40, "Every point should lie inside the size, a dash is " .. line)
    end
  end
end

-- A dashed rectangle draws its dashes in its color and alpha and leaves the gaps between them empty
local function testDashedRectangleLeavesItsGapsEmpty()
  local shapes = loadShapes({{type = "DashedRectangle", position = {x = 4, y = 4}, size = {width = 24, height = 12}, lineWidth = 2,
                              dashLength = 6, gapLength = 6, color = {0, 1, 0}, alpha = 0.5}})

  local pixels = drawnPixels(shapes, 32, 20)

  assertPixel(pixels, 7, 4, {0, 0.5, 0}, "The middle of the first dash")
  assertPixel(pixels, 13, 4, BLACK, "The middle of the gap after it")
  assertPixel(pixels, 16, 10, BLACK, "The middle of the rectangle")
end

-- A circle fills the middle of its size and leaves the corners empty
local function testCircleFillsItsSizeButNotTheCorners()
  local shapes = loadShapes({{type = "Circle", position = {x = 2, y = 2}, size = {width = 12, height = 12}, color = {1, 1, 0}}})

  local pixels = drawnPixels(shapes, 16, 16)

  assertPixel(pixels, 8, 8, {1, 1, 0}, "The middle of the circle")
  assertPixel(pixels, 3, 8, {1, 1, 0}, "Just inside the circle's left")
  assertPixel(pixels, 2, 2, BLACK, "The corner of the circle's size")
  assertPixel(pixels, 15, 8, BLACK, "Right of the circle")
end

-- A shape without a size fills its parent, and follows the parent's size when that changes
local function testShapeWithoutASizeFillsItsParent()
  local shapes = loadShapes({{
    position = {x = 2, y = 2}, size = {width = 8, height = 6},
    children = {{type = "Rectangle", color = {1, 0, 0}}}
  }})

  local pixels = drawnPixels(shapes, 12, 12)
  assertPixel(pixels, 2, 2, {1, 0, 0}, "The parent's first pixel")
  assertPixel(pixels, 9, 7, {1, 0, 0}, "The parent's last pixel")
  assertPixel(pixels, 10, 7, BLACK, "Right of the parent")

  shapes[1].width = 4
  pixels = drawnPixels(shapes, 12, 12)
  assertPixel(pixels, 5, 7, {1, 0, 0}, "The narrowed parent's last pixel")
  assertPixel(pixels, 6, 7, BLACK, "Right of the narrowed parent")
end

-- Asserts that building the node finds a problem, described with every one of the parts
---@param node table a node of animation data with no refs
---@param problemParts string[]
local function assertNodeHasAProblem(node, problemParts)
  assertDataHasAProblem({drawables = {node}}, nil, problemParts)
end

-- A shape without a size has nothing to fill unless its parent has one
local function testShapeWithoutASizeNeedsASizedParent()
  assertNodeHasAProblem({id = "Lost", type = "Rectangle"}, {"Rectangle Lost", "parent"})
  assertNodeHasAProblem({children = {{id = "Unsized", type = "Circle"}}}, {"Circle Unsized", "parent"})
end

-- A type is the name of a kind of drawable as it is written, so any other fails naming the types there are
local function testUnknownTypeErrors()
  local size = {width = 4, height = 4}

  assertNodeHasAProblem({id = "Odd", type = "Triangle", size = size},
                        {"Odd", "Triangle", "\"Rectangle\", \"Circle\", \"SlicedImage\" or \"DashedRectangle\""})
  assertNodeHasAProblem({id = "Small", type = "rectangle", size = size}, {"Small", "rectangle", "\"Rectangle\""})
end

-- A dashed rectangle is an outline, so it needs the width of its dashes, and lengths above 0 for its dashes and gaps
local function testDashedRectangleNeedsALineWidthAndItsLengths()
  local size = {width = 4, height = 4}

  assertNodeHasAProblem({id = "Edge", type = "DashedRectangle", size = size, dashLength = 2, gapLength = 2},
                        {"DashedRectangle Edge", "lineWidth"})
  assertNodeHasAProblem({id = "Edge", type = "DashedRectangle", size = size, lineWidth = 1, gapLength = 2},
                        {"DashedRectangle Edge", "dashLength", "above 0"})
  assertNodeHasAProblem({id = "Edge", type = "DashedRectangle", size = size, lineWidth = 1, dashLength = 2, gapLength = 0},
                        {"DashedRectangle Edge", "gapLength", "above 0"})
  assertNodeHasAProblem({id = "Edge", type = "Rectangle", size = size, lineWidth = 1, dashLength = 2},
                        {"Rectangle Edge", "dashLength", "a DashedRectangle"})
end

-- Only the root of a UI style file has states, which its style builds, so states anywhere else would never be drawn
local function testStatesOnADrawableError()
  assertNodeHasAProblem({id = "Stateful", states = {default = {}}}, {"Stateful", "states", "UI style file"})
end

-- Every problem of the data is found in one build, so whoever wrote it can fix them all at once, and the drawables without a problem
-- are still built
local function testEveryProblemIsFoundAndTheRestIsBuilt()
  local size = {width = 4, height = 4}
  local problems, drawables = problemsBuilding({drawables = {
    {id = "Wide", size = size, xScale = 2},
    {id = "Fine", size = size},
    {id = "Box", type = "Rectangle", size = size, color = "red", children = {{id = "Inside", size = size}}},
  }})

  assertEqual(#problems, 2, "Each broken drawable should have one problem, got: " .. table.concat(problems, "; "))
  assert(problems[1]:find("Wide", 1, true) and problems[2]:find("Rectangle Box", 1, true), table.concat(problems, "; "))
  assertEqual(#drawables, 1, "Only the drawable without a problem should be built")
  assertEqual(drawables[1].id, "Fine", "The drawable built")
end

-- Every ref of a file that can't be resolved is a problem of its own, and the drawables around them are still built
local function testEveryRefThatCantBeResolvedIsFound()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local problems = {}

  local drawables = AnimationLoader.loadFromFile({testPath}, testPath .. "brokenRefs.json", Animator(), DRAW_SCALE, problems)

  local described = table.concat(problems, "; ")
  assertEqual(#problems, 2, "Both refs should have a problem, got: " .. described)
  assert(described:find("NoSuchId", 1, true) and described:find("tint", 1, true), described)
  assertEqual(#drawables[1].children, 1, "The holder should keep only the drawable that isn't a broken ref")
  assertEqual(drawables[1].children[1].id, "Kept", "The drawable kept")
end

-- A drawable has only the fields it draws with: a shape has a color and no image or tint, an image or a sliced image a tint and
-- no color, and only a rectangle a line width or corner radius
local function testFieldsOfAnotherTypeError()
  local size = {width = 4, height = 4}
  local image = TestUtils.solidImage(2, 2, {1, 1, 1})

  assertNodeHasAProblem({id = "Box", type = "Rectangle", size = size, tint = {1, 0, 0}},
                        {"Rectangle Box", "tint", "an image or a SlicedImage"})
  assertNodeHasAProblem({id = "Box", type = "Rectangle", size = size, filePath = "test_image"}, {"Rectangle Box", "filePath"})
  assertNodeHasAProblem({id = "Picture", texture = image, color = {1, 0, 0}},
                        {"image Picture", "color", "a Rectangle, a Circle or a DashedRectangle"})
  assertNodeHasAProblem({id = "Dot", type = "Circle", size = size, lineWidth = 2},
                        {"Circle Dot", "lineWidth", "a Rectangle or a DashedRectangle"})
  assertNodeHasAProblem({id = "Dot", type = "Circle", size = size, cornerRadius = 2}, {"Circle Dot", "cornerRadius"})
  assertNodeHasAProblem({id = "Group", size = size, lineWidth = 2}, {"container Group", "lineWidth"})
end

-- A color is its red, green and blue, with how opaque it is in alpha
local function testShapeColorIsThreeNumbers()
  local size = {width = 4, height = 4}

  assertNodeHasAProblem({id = "Box", type = "Rectangle", size = size, color = {1, 0, 0, 0.5}}, {"Rectangle Box", "color"})
  assertNodeHasAProblem({id = "Box", type = "Rectangle", size = size, color = "red"}, {"Rectangle Box", "color"})
end

-- A shape is drawn over a width and a height, so a size giving only one of them says which one is missing
local function testShapeSizeNeedsAWidthAndAHeight()
  assertNodeHasAProblem({id = "Thin", type = "Rectangle", size = {width = 4}}, {"Rectangle Thin", "height"})
end

local RED = {1, 0, 0}
local GREEN = {0, 1, 0}
local BLUE = {0, 0, 1}
local TWO_FROM_EACH_SIDE = {2, 2, 2, 2}

-- Returns a 6 by 6 image with red corners 2 pixels square, green edges and a blue middle, its pixels drawn unblended
local function cornersEdgesAndMiddleImage()
  local pixels = love.image.newImageData(6, 6)
  pixels:mapPixel(function(x, y)
    local isInSideColumn = x < 2 or x >= 4
    local isInEndRow = y < 2 or y >= 4
    if isInSideColumn and isInEndRow then
      return 1, 0, 0, 1
    elseif isInSideColumn or isInEndRow then
      return 0, 1, 0, 1
    end
    return 0, 0, 1, 1
  end)
  local image = love.graphics.newImage(pixels)
  image:setFilter("nearest", "nearest")
  return image
end

-- A sliced image without a size fills its parent: its corners keep their size, its edges stretch along the parent's sides and its
-- middle fills the rest, and it follows the parent's size when that changes
local function testSlicedImageWithoutASizeFillsItsParentKeepingItsCorners()
  local drawables = loadShapes({{
    size = {width = 12, height = 8},
    children = {{type = "SlicedImage", texture = cornersEdgesAndMiddleImage(), slice = TWO_FROM_EACH_SIDE}}
  }})

  local pixels = drawnPixels(drawables, 14, 10)
  assertPixel(pixels, 0, 0, RED, "The top left corner's first pixel")
  assertPixel(pixels, 1, 1, RED, "The top left corner's last pixel")
  assertPixel(pixels, 2, 0, GREEN, "The start of the top edge")
  assertPixel(pixels, 9, 1, GREEN, "The end of the top edge")
  assertPixel(pixels, 10, 0, RED, "The top right corner")
  assertPixel(pixels, 0, 2, GREEN, "The start of the left edge")
  assertPixel(pixels, 1, 5, GREEN, "The end of the left edge")
  assertPixel(pixels, 2, 2, BLUE, "The middle's first pixel")
  assertPixel(pixels, 9, 5, BLUE, "The middle's last pixel")
  assertPixel(pixels, 11, 7, RED, "The bottom right corner's last pixel")
  assertPixel(pixels, 12, 7, BLACK, "Right of the parent")
  assertPixel(pixels, 11, 8, BLACK, "Below the parent")

  drawables[1].width = 8
  pixels = drawnPixels(drawables, 14, 10)
  assertPixel(pixels, 5, 0, GREEN, "The end of the narrowed parent's top edge")
  assertPixel(pixels, 6, 0, RED, "The narrowed parent's top right corner")
  assertPixel(pixels, 8, 0, BLACK, "Right of the narrowed parent")
end

-- A sliced image with a size is drawn over that size at its position, in its tint and alpha
local function testSlicedImageWithASizeIsDrawnOverItInItsTintAndAlpha()
  local drawables = loadShapes({{
    type = "SlicedImage", texture = cornersEdgesAndMiddleImage(), slice = TWO_FROM_EACH_SIDE,
    position = {x = 1, y = 1}, size = {width = 8, height = 6}, alpha = 0.5
  }})

  local pixels = drawnPixels(drawables, 10, 8)

  assertPixel(pixels, 1, 1, {0.5, 0, 0}, "The top left corner")
  assertPixel(pixels, 4, 3, {0, 0, 0.5}, "The middle")
  assertPixel(pixels, 8, 6, {0.5, 0, 0}, "The bottom right corner's last pixel")
  assertPixel(pixels, 9, 6, BLACK, "Right of its size")
  assertPixel(pixels, 0, 1, BLACK, "Left of its position")

  local tinted = loadShapes({{
    type = "SlicedImage", texture = cornersEdgesAndMiddleImage(), slice = TWO_FROM_EACH_SIDE, size = {width = 8, height = 6},
    tint = {0, 0, 1}
  }})
  pixels = drawnPixels(tinted, 8, 6)
  assertPixel(pixels, 3, 2, BLUE, "The blue middle, tinted blue")
  assertPixel(pixels, 0, 0, BLACK, "The red corner, tinted blue")
end

-- An image is drawn in its tint
local function testImageIsDrawnInItsTint()
  local testPath = "client/tests/AnimationLoaderTestData/"
  local drawables = AnimationLoader.loadFromData({testPath}, {drawables = {
    {filePath = "test_image", tint = {1, 0.5, 0}}
  }})

  assertPixel(drawnPixels(drawables, 64, 64), 32, 32, {1, 0.5, 0}, "The middle of the white image")
end

-- Over a size too small for its corners, they shrink together and keep their shape
local function testSlicedImageCornersShrinkOverASizeTooSmallForThem()
  local drawables = loadShapes({{
    type = "SlicedImage", texture = cornersEdgesAndMiddleImage(), slice = TWO_FROM_EACH_SIDE, size = {width = 2, height = 4}
  }})

  local pixels = drawnPixels(drawables, 4, 6)

  assertPixel(pixels, 0, 0, RED, "The top left corner, half its size")
  assertPixel(pixels, 1, 0, RED, "The top right corner, half its size")
  assertPixel(pixels, 0, 1, GREEN, "The left edge under the shrunk corner")
  assertPixel(pixels, 1, 2, GREEN, "The right edge above the shrunk corner")
  assertPixel(pixels, 0, 3, RED, "The bottom left corner, half its size")
  assertPixel(pixels, 2, 0, BLACK, "Right of its size")
end

-- A sliced image is an image and a slice of four distances. It stretches over its size, so it has no wrap, and no other drawable
-- has a slice
local function testSlicedImageNeedsAnImageAndASlice()
  local size = {width = 8, height = 8}
  local image = TestUtils.solidImage(6, 6, {1, 1, 1})

  assertNodeHasAProblem({id = "Plate", type = "SlicedImage", texture = image, size = size}, {"SlicedImage Plate", "slice"})
  assertNodeHasAProblem({id = "Plate", type = "SlicedImage", texture = image, size = size, slice = {2, 2}}, {"SlicedImage Plate", "slice"})
  assertNodeHasAProblem({id = "Plate", type = "SlicedImage", texture = image, size = size, slice = {2, -1, 2, 2}},
                        {"SlicedImage Plate", "-1", "slice"})
  assertNodeHasAProblem({id = "Plate", type = "SlicedImage", size = size, slice = TWO_FROM_EACH_SIDE}, {"SlicedImage Plate", "filePath"})
  assertNodeHasAProblem({id = "Plate", type = "SlicedImage", texture = image, size = size, slice = TWO_FROM_EACH_SIDE, wrap = "repeat"},
                        {"SlicedImage Plate", "wrap", "an image"})
  assertNodeHasAProblem({id = "Picture", texture = image, slice = TWO_FROM_EACH_SIDE}, {"image Picture", "slice", "a SlicedImage"})
  assertNodeHasAProblem({id = "Box", type = "Rectangle", size = size, slice = TWO_FROM_EACH_SIDE}, {"Rectangle Box", "slice"})
end

-- A sliced image without a size has nothing to fill unless its parent has one, and with a size needs both its width and height
local function testSlicedImageWithoutASizeNeedsASizedParent()
  local image = TestUtils.solidImage(6, 6, {1, 1, 1})

  assertNodeHasAProblem({id = "Plate", type = "SlicedImage", texture = image, slice = TWO_FROM_EACH_SIDE}, {"SlicedImage Plate", "parent"})
  assertNodeHasAProblem({id = "Plate", type = "SlicedImage", texture = image, slice = TWO_FROM_EACH_SIDE, size = {height = 4}},
                        {"SlicedImage Plate", "width"})
end

-- A drawable with a parent anchor has its position measured from that point of its parent's size, and follows the parent's size when
-- that changes
local function testParentAnchorPlacesADrawableFromAPointOfItsParent()
  local drawables = loadShapes({{
    position = {x = 2, y = 2}, size = {width = 12, height = 8},
    children = {
      {type = "Rectangle", parentAnchor = {1, 0.5}, anchor = "center", size = {width = 4, height = 4}, color = RED},
      {type = "Rectangle", parentAnchor = {0.5, 1}, position = {x = -1, y = -3}, size = {width = 2, height = 2}, color = GREEN}
    }
  }})

  local pixels = drawnPixels(drawables, 20, 14)
  assertPixel(pixels, 12, 4, RED, "The first pixel of the square centered on the parent's right middle")
  assertPixel(pixels, 15, 7, RED, "The last pixel of the square centered on the parent's right middle")
  assertPixel(pixels, 11, 4, BLACK, "Left of the square on the parent's right middle")
  assertPixel(pixels, 16, 7, BLACK, "Right of the square on the parent's right middle")
  assertPixel(pixels, 7, 7, GREEN, "The first pixel of the square 1 left of and 3 above the parent's bottom middle")
  assertPixel(pixels, 8, 8, GREEN, "The last pixel of the square 1 left of and 3 above the parent's bottom middle")
  assertPixel(pixels, 9, 8, BLACK, "Right of the square near the parent's bottom middle")

  drawables[1].width = 8
  pixels = drawnPixels(drawables, 20, 14)
  assertPixel(pixels, 8, 4, RED, "The first pixel of the square on the narrowed parent's right middle")
  assertPixel(pixels, 12, 4, BLACK, "Right of the square on the narrowed parent's right middle")
  assertPixel(pixels, 5, 7, GREEN, "The first pixel of the square near the narrowed parent's bottom middle")
  assertPixel(pixels, 7, 7, BLACK, "Right of the square near the narrowed parent's bottom middle")
end

-- A drawable filling its parent with an inset stays that far inside the parent's sides, or outside them when the inset is negative,
-- and follows the parent's size when that changes
local function testInsetKeepsAFillingDrawableInsideOrOutsideItsParent()
  local drawables = loadShapes({{
    position = {x = 4, y = 4}, size = {width = 10, height = 6},
    children = {
      {type = "Rectangle", inset = -2, color = RED},
      {type = "Rectangle", inset = 2, color = GREEN}
    }
  }})

  local pixels = drawnPixels(drawables, 20, 14)
  assertPixel(pixels, 2, 2, RED, "The first pixel of the rectangle 2 outside the parent")
  assertPixel(pixels, 15, 11, RED, "The last pixel of the rectangle 2 outside the parent")
  assertPixel(pixels, 1, 2, BLACK, "Left of the rectangle 2 outside the parent")
  assertPixel(pixels, 16, 11, BLACK, "Right of the rectangle 2 outside the parent")
  assertPixel(pixels, 6, 6, GREEN, "The first pixel of the rectangle 2 inside the parent")
  assertPixel(pixels, 11, 7, GREEN, "The last pixel of the rectangle 2 inside the parent")
  assertPixel(pixels, 12, 7, RED, "Right of the rectangle 2 inside the parent")
  assertPixel(pixels, 6, 8, RED, "Below the rectangle 2 inside the parent")

  drawables[1].width = 6
  pixels = drawnPixels(drawables, 20, 14)
  assertPixel(pixels, 11, 2, RED, "The last column of the rectangle 2 outside the narrowed parent")
  assertPixel(pixels, 12, 2, BLACK, "Right of the rectangle 2 outside the narrowed parent")
  assertPixel(pixels, 7, 6, GREEN, "The last column of the rectangle 2 inside the narrowed parent")
  assertPixel(pixels, 8, 6, RED, "Right of the rectangle 2 inside the narrowed parent")
end

-- A sliced image with a negative inset frames its parent from outside, its corners unstretched
local function testSlicedImageWithANegativeInsetFramesItsParent()
  local drawables = loadShapes({{
    position = {x = 2, y = 2}, size = {width = 6, height = 4},
    children = {{type = "SlicedImage", texture = cornersEdgesAndMiddleImage(), slice = TWO_FROM_EACH_SIDE, inset = -2}}
  }})

  local pixels = drawnPixels(drawables, 12, 10)

  assertPixel(pixels, 0, 0, RED, "The top left corner, outside the parent")
  assertPixel(pixels, 2, 1, GREEN, "The top edge, above the parent")
  assertPixel(pixels, 2, 2, BLUE, "The middle, over the parent's first pixel")
  assertPixel(pixels, 7, 5, BLUE, "The middle, over the parent's last pixel")
  assertPixel(pixels, 9, 7, RED, "The bottom right corner's last pixel")
  assertPixel(pixels, 10, 7, BLACK, "Right of the frame")
end

-- An inset deeper than half its parent leaves the drawable no area, which is nothing to draw and not a mistake in the file, as the
-- parent may only be that small for a moment
local function testInsetDeeperThanItsParentLeavesNothingToDraw()
  local drawables = loadShapes({{size = {width = 6, height = 2}, children = {{type = "Rectangle", inset = 2}}}})

  local filling = drawables[1].children[1]
  assertEqual(filling.width .. "x" .. filling.height, "2x0", "The size left inside a 6 by 2 parent 2 from each side")
end

-- Returns a container 8 by 8 holding the child, for children that need a parent with a size
local function inASizedParent(child)
  return {size = {width = 8, height = 8}, children = {child}}
end

-- A parent anchor is two fractions of a parent's size, so its drawable needs a parent with a size
local function testParentAnchorNeedsTwoFractionsAndASizedParent()
  local size = {width = 2, height = 2}
  local errorParts = {"Rectangle Gear", "parentAnchor"}

  assertNodeHasAProblem({id = "Gear", type = "Rectangle", size = size, parentAnchor = {1, 0.5}}, errorParts)
  assertNodeHasAProblem({children = {{id = "Gear", type = "Rectangle", size = size, parentAnchor = {1, 0.5}}}}, errorParts)
  assertNodeHasAProblem(inASizedParent({id = "Gear", type = "Rectangle", size = size, parentAnchor = {1}}), errorParts)
  assertNodeHasAProblem(inASizedParent({id = "Gear", type = "Rectangle", size = size, parentAnchor = "center"}), errorParts)
end

-- An inset is one distance from the parent's sides, so only a drawable that fills its parent has one
local function testInsetIsOneDistanceOnADrawableFillingItsParent()
  local size = {width = 2, height = 2}
  local image = TestUtils.solidImage(2, 2, {1, 1, 1})

  assertNodeHasAProblem(inASizedParent({id = "Frame", type = "Rectangle", size = size, inset = 2}), {"Rectangle Frame", "inset", "size"})
  assertNodeHasAProblem(inASizedParent({id = "Frame", type = "Rectangle", inset = {2, 2, 2, 2}}),
                        {"Rectangle Frame", "inset", "one number"})
  assertNodeHasAProblem(inASizedParent({id = "Frame", texture = image, inset = 2}),
                        {"image Frame", "inset", "a Rectangle, a Circle, a SlicedImage or a DashedRectangle"})
  assertNodeHasAProblem(inASizedParent({id = "Frame", size = size, inset = 2}), {"container Frame", "inset"})
end

-- Shapes and images made in code need a window to draw on
local function runShapeDrawingTests()
  if not love.graphics.isActive() then
    return
  end
  testRectangleFillsItsSizeInItsColorAndAlpha()
  testShapeWithoutAColorIsWhite()
  testRectangleWithALineWidthDrawsItsOutline()
  testRectangleWithACornerRadiusRoundsItsCorners()
  testCircleFillsItsSizeButNotTheCorners()
  testDashedRectangleLeavesItsGapsEmpty()
  testShapeWithoutASizeFillsItsParent()
  testSlicedImageWithoutASizeFillsItsParentKeepingItsCorners()
  testImageIsDrawnInItsTint()
  testSlicedImageWithASizeIsDrawnOverItInItsTintAndAlpha()
  testSlicedImageCornersShrinkOverASizeTooSmallForThem()
  testParentAnchorPlacesADrawableFromAPointOfItsParent()
  testInsetKeepsAFillingDrawableInsideOrOutsideItsParent()
  testSlicedImageWithANegativeInsetFramesItsParent()
end

local function runAllTests()
  print("Running AnimationLoader tests...")

  testBasicJSONLoading()
  testLoadingRef()
  testLoadingRefWithOverrides()
  testLoadingRefToElementInDifferentFile()
  testLoadingRefToDifferentFile()
  testLoadingNestedFileReferences()
  testTemplateOnly()
  testAnchorPreservationWithXOverride()
  testLoadingReferenceToReference()
  testTracksAnimateOnTheGivenAnimator()
  testNodesSharingAFileShareOneImage()
  testNodesDrawingDifferentFilesShareOnePage()
  testRepeatedImageKeepsItsOwnTexture()
  testOneFileCannotBeBothRepeatedAndClamped()
  testRepeatedImageTilesOverItsSize()
  testRepeatedImageScrollsByWholePixels()
  testLoadsDataWithALoadedImage()
  testGivenImagesAreNotBaked()
  testDrawDrawablesRestoresTheColour()
  testDrawDrawablesDrawsWithTheDefaultBlendMode()
  testMissingFileErrorsWithItsPath()
  testSameFileImportedTwiceUnderOneParent()
  testEachImportOwnsItsTracks()
  testRefWithParentFolderErrors()
  testImportsResolveFromTheRootFolder()
  testStencilMasksDontLeakIntoLaterMasks()
  testStencilMaskStaysWhereTheSiblingsAre()
  testTrackWithoutRepeatPlaysOnce()
  testRepeatLoopStartsOver()
  testRepeatYoyoPlaysBackwards()
  testRepeatLoopKeepsTheTimePastItsEnd()
  testRepeatYoyoKeepsTheTimePastItsEnd()
  testRepeatLoopShowsTheTimePastItsEndOnTheSameUpdate()
  testDelayKeepsTheTimePastIt()
  testATrackStepMakesOnlyItsTween()
  testRepeatingTrackWithoutLengthErrors()
  testUnknownRepeatErrors()
  testOldRepeatBooleansError()
  testFieldOnlyAnotherDrawableHasErrors()
  testFieldNoDrawableHasErrors()
  testTrackOnAPropertyTheDrawableLacksErrors()
  testShippedAnimationFilesLoad()
  runShapeDrawingTests()
  testShapeWithoutASizeNeedsASizedParent()
  testUnknownTypeErrors()
  testFieldsOfAnotherTypeError()
  testShapeColorIsThreeNumbers()
  testShapeSizeNeedsAWidthAndAHeight()
  testDashedRectangleNeedsALineWidthAndItsLengths()
  testDashedRectangleDrawsItsOutlineInDashes()
  testRoundedDashedRectangleIsDashedAroundItsCorners()
  testSlicedImageNeedsAnImageAndASlice()
  testSlicedImageWithoutASizeNeedsASizedParent()
  testParentAnchorNeedsTwoFractionsAndASizedParent()
  testInsetIsOneDistanceOnADrawableFillingItsParent()
  testInsetDeeperThanItsParentLeavesNothingToDraw()
  testStatesOnADrawableError()
  testEveryProblemIsFoundAndTheRestIsBuilt()
  testEveryRefThatCantBeResolvedIsFound()

  print("✓ All AnimationLoader tests passed!")
end

runAllTests()
