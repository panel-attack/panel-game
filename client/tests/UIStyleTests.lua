local class = require("common.lib.class")
local consts = require("common.engine.consts")
local UIStyle = require("client.src.ui.UIStyle")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")

local TEST_DATA = "client/tests/UIStyleTestData/"
-- files whose root the layout can't size and place, outside any theme
local REFUSED_ROOTS = TEST_DATA .. "RefusedRoots/"

local assertEqual = TestUtils.assertEqual
local assertPixel = TestUtils.assertPixel

-- An element whose class names a UI style file
local TestElement = class(function(self, options)
end, UIElement)
TestElement.uiStyle = "TestElement"

-- Runs the test with the test default theme in the default theme's place, and the theme that has its own files selected and a
-- theme without any registered, putting the real themes back afterwards
local function withTestThemes(test)
  local originalTheme = config.theme
  local originalDefaultTheme = themes[consts.DEFAULT_THEME_ID]
  local originalDefaultThemePath = Theme.defaultThemeDirectoryPath
  Theme.defaultThemeDirectoryPath = TEST_DATA .. "DefaultTheme"
  themes[consts.DEFAULT_THEME_ID] = Theme(TEST_DATA .. "DefaultTheme", consts.DEFAULT_THEME_ID)
  themes.UIStyleOwnTheme = Theme(TEST_DATA .. "OwnTheme", "UIStyleOwnTheme")
  themes.UIStylePlainTheme = Theme(TEST_DATA .. "PlainTheme", "UIStylePlainTheme")
  config.theme = "UIStyleOwnTheme"
  local ok, err = pcall(test)
  config.theme = originalTheme
  Theme.defaultThemeDirectoryPath = originalDefaultThemePath
  themes[consts.DEFAULT_THEME_ID] = originalDefaultTheme
  themes.UIStyleOwnTheme = nil
  themes.UIStylePlainTheme = nil
  if not ok then
    error(err, 0)
  end
end

-- Returns the ids of the drawables, joined so they compare as one string
local function ids(drawables)
  local result = {}
  for _, drawable in ipairs(drawables) do
    result[#result + 1] = drawable.id
  end
  return table.concat(result, ",")
end

-- Returns the named style after its first update, which loads it for an element whose layout rect is 20 by 10
local function loadedStyle(name)
  local style = UIStyle(name)
  style:update(0, 20, 10)
  return style
end

-- A theme with its own file for an element draws that file and nothing of the default theme's
local function testThemesOwnFileReplacesTheDefaultThemes()
  local style = loadedStyle("TestElement")

  assertEqual(ids(style.root.children), "OwnFill,OwnImage", "Only the theme's own drawables should be loaded")
  assertEqual(table.concat(style.root.children[1].color, ","), "1,0,0", "The fill should have the theme's own color")
end

-- A theme without a file for an element draws the default theme's
local function testThemeWithoutTheFileGetsTheDefaultThemes()
  config.theme = "UIStylePlainTheme"

  local style = loadedStyle("TestElement")

  assertEqual(ids(style.root.children), "DefaultFill,DefaultDot", "The default theme's drawables should be loaded")
end

-- A style neither the theme nor the default theme has a file for is a mistake in the code naming it
local function testFileInNeitherThemeErrors()
  local loaded, message = pcall(loadedStyle, "NoSuchElement")

  assertEqual(loaded, false, "A style without a file should fail")
  assert(tostring(message):find("NoSuchElement.json", 1, true), "The error should name the file, it is: " .. tostring(message))
end

-- A theme's own file draws an image or imports a file the theme doesn't have from the default theme
local function testThemesOwnFileTakesWhatItLacksFromTheDefaultTheme()
  local style = loadedStyle("FallbackElement")

  assertEqual(ids(style.root.children), "DefaultsImage,DefaultsParts", "The theme's own drawables should be loaded")
  assert(style.root.children[1].texture, "The image should be the default theme's")
  assertEqual(ids(style.root.children[2].children), "PartDot", "The import should be the default theme's file")
end

-- Only the files the default theme has are an element's, so a theme's other files aren't read
local function testThemesFileTheDefaultThemeLacksIsIgnored()
  local loaded, message = pcall(loadedStyle, "NotInDefault")

  assertEqual(loaded, false, "A style only the theme has a file for should fail")
  assert(tostring(message):find("NotInDefault.json", 1, true), "The error should name the file, it is: " .. tostring(message))
end

-- A theme whose own file can't be loaded can't be used, and says which file
local function testThemeWithAFileThatCantBeLoadedIsInvalid()
  local theme = Theme(TEST_DATA .. "BrokenTheme", "UIStyleBrokenTheme")

  local isValid, reason = theme:validate()

  assertEqual(isValid, false, "The theme should be invalid")
  local filePath = TEST_DATA .. "BrokenTheme/UIStyles/TestElement.json"
  assert(tostring(reason):find(filePath, 1, true), "The reason should name the file, it is: " .. tostring(reason))
  assert(tostring(reason):find("size", 1, true), "The reason should say what is wrong, it is: " .. tostring(reason))
end

-- The game ships the default theme, so a default theme whose file can't be loaded stops the game
local function testDefaultThemeWithAFileThatCantBeLoadedErrors()
  Theme.defaultThemeDirectoryPath = TEST_DATA .. "BrokenTheme"

  local found, message = pcall(Theme.findValidThemes)

  assertEqual(found, false, "Finding the themes should fail")
  assert(tostring(message):find("default theme", 1, true), "The error should say it is the default theme, it is: " .. tostring(message))
end

-- Every theme is validated when the game starts and only the current one is drawn, so validating a theme reads its UI style files
-- and finds the images they draw without loading any
local function testValidatingAThemeLoadsNoImage()
  local loadedFiles = {}
  local privateLoadImage = GraphicsUtil.privateLoadImage
  GraphicsUtil.privateLoadImage = function(fileName)
    loadedFiles[#loadedFiles + 1] = fileName
    return privateLoadImage(fileName)
  end

  local ok, isValid, reason = pcall(themes.UIStyleOwnTheme.validate, themes.UIStyleOwnTheme)

  GraphicsUtil.privateLoadImage = privateLoadImage
  if not ok then
    error(isValid, 0)
  end
  assertEqual(isValid, true, "The theme should be valid, but: " .. tostring(reason))
  assertEqual(table.concat(loadedFiles, ", "), "", "Validating should load no image")
end

-- The root is the element's layout rect, so it has the rect's size when it is loaded and each size the layout gives the rect after
local function testRootHasTheSizeOfTheElementsLayoutRect()
  local style = loadedStyle("TestElement")
  local drawables = style.drawables

  assertEqual(style.root.width .. "x" .. style.root.height, "20x10", "The root's size when it is loaded")
  style:resize(32, 12)
  style:update(0, 32, 12)

  assertEqual(style.root.width .. "x" .. style.root.height, "32x12", "The root's size after the rect was resized")
  assert(style.drawables == drawables, "Resizing the rect should not reload the file")
end

-- Asserts that validating the file fails with an error naming it and holding the reason
local function assertRefused(name, reason)
  local isValid, message = pcall(UIStyle.validateFile, {REFUSED_ROOTS}, REFUSED_ROOTS .. name .. ".json")
  assertEqual(isValid, false, name .. " should fail to validate")
  assert(tostring(message):find(name .. ".json", 1, true), "The error should name the file, it is: " .. tostring(message))
  assert(tostring(message):find(reason, 1, true), "The error should say " .. reason .. ", it is: " .. tostring(message))
end

-- The layout sizes and places the root, so a file can't, and the root is one container
local function testRootTheLayoutCantSizeAndPlaceIsRefused()
  assertRefused("SizedRoot", "size")
  assertRefused("MovedRoot", "position")
  assertRefused("ShapeRoot", "type")
  assertRefused("TwoRoots", "one top-level drawable")
end

-- A template isn't drawn, so it can sit beside the root for the root's drawables to place copies of
local function testTemplateBesideTheRootIsPlacedByRef()
  local style = loadedStyle("TemplateBesideRoot")

  assertEqual(#style.drawables, 1, "Only the root should be built")
  assertEqual(style.root.width .. "x" .. style.root.height, "20x10", "The root's size")
  assertEqual(ids(style.root.children), "FirstDot,SecondDot", "The root's children should be the two copies")
  assertEqual(style.root.children[2].x, 6, "The second copy should be where its overrides place it")
end

-- A style loaded for one theme loads the new theme's file once the theme changed
local function testReloadsFromTheNewThemeAfterTheThemeChanged()
  local style = loadedStyle("TestElement")

  config.theme = "UIStylePlainTheme"
  style:update(0, 20, 10)

  assertEqual(ids(style.root.children), "DefaultFill,DefaultDot", "The drawables should come from the new theme")
end

-- The file's tracks run when the style is updated, on its own animator
local function testTracksRunWhenTheStyleIsUpdated()
  local style = loadedStyle("TestElement")

  style:update(0.5, 20, 10)

  local alpha = style.root.children[1].alpha
  assert(math.abs(alpha - 0.5) < 0.001, "The fill should be half faded, its alpha is " .. alpha)
end

-- Two elements drawing with one file each run its tracks on their own, and draw its images from the same texture
local function testStylesOfOneFileShareImagesButNotTracks()
  local first = loadedStyle("TestElement")
  local second = loadedStyle("TestElement")

  first:update(0.5, 20, 10)

  assertEqual(second.root.children[1].alpha, 1, "The other style's fill should not have faded")
  assert(first.root.children[2].texture == second.root.children[2].texture, "Both styles should draw the same texture")
end

-- Draws the element tree into a new canvas of the given size and returns the pixels
local function drawnPixels(root, width, height)
  local canvas = love.graphics.newCanvas(width, height, {dpiscale = 1})
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 1)
  root:draw()
  love.graphics.pop()
  return GraphicsUtil.readbackTexture(canvas)
end

-- Runs a frame of the element tree as the game does: updates it by the given seconds, lays it out and draws it into a new canvas of
-- the given size, and returns the pixels
local function pixelsOfFrame(root, width, height, dt)
  root:update(dt or 0)
  root:layOut()
  return drawnPixels(root, width, height)
end

-- Returns a 40 by 24 root holding a test element 20 by 12 in its middle, so at 10, 6, not laid out yet
local function rootWithACenteredTestElement()
  local root = UIElement({layoutRules = {sizing = Layout.fixedSize(40, 24)}})
  local element = TestElement({layoutRules = {sizing = Layout.fixedSize(20, 12), floating = Layout.floatAt("centerCenter", 0, 0)}})
  root:addChild(element)
  return root, element
end

-- An element loads its file in its first update, so it is ready before the element is first drawn
local function testElementLoadsItsFileInItsFirstUpdate()
  local root, element = rootWithACenteredTestElement()

  root:update(0)

  assert(element.loadedUIStyle and element.loadedUIStyle.root, "The element's file should be loaded by its first update")
  assertEqual(ids(element.loadedUIStyle.root.children), "OwnFill,OwnImage", "The theme's own drawables should be loaded")
end

-- An element loads the new theme's file in its first update after the theme changed
local function testElementLoadsTheNewThemesFileInItsUpdate()
  local root, element = rootWithACenteredTestElement()
  root:update(0)

  config.theme = "UIStylePlainTheme"
  root:update(0)

  assertEqual(ids(element.loadedUIStyle.root.children), "DefaultFill,DefaultDot", "The drawables should come from the new theme")
end

-- An element whose class names a file draws it over its layout rect, where the layout placed it after the update that loaded it
local function testElementDrawsItsFileOverItsLayoutRect()
  local root = rootWithACenteredTestElement()

  local pixels = pixelsOfFrame(root, 40, 24)

  assertPixel(pixels, 10, 6, {1, 0, 0}, "The rect's first pixel")
  assertPixel(pixels, 29, 17, {1, 0, 0}, "The rect's last pixel")
  assertPixel(pixels, 9, 6, {0, 0, 0}, "Left of the rect")
  assertPixel(pixels, 30, 18, {0, 0, 0}, "Past the rect's last pixel")
end

-- Drawing only draws, so an element drawn before the update that loads its file is drawn out of order
local function testElementDrawnBeforeItsFirstUpdateErrors()
  local root, element = rootWithACenteredTestElement()
  root:layOut()

  local drawn, message = pcall(element.drawSelf, element)

  assertEqual(drawn, false, "Drawing an element before its first update should fail")
  assert(tostring(message):find("before its first update", 1, true), "The error should say why, it is: " .. tostring(message))
end

-- Updating an element runs its file's tracks, so they move only while the element is updated
local function testUpdatingAnElementRunsItsFilesTracks()
  local root = rootWithACenteredTestElement()
  pixelsOfFrame(root, 40, 24)

  assertPixel(pixelsOfFrame(root, 40, 24, 0.5), 10, 6, {0.5, 0, 0}, "The half faded fill")
end

local function runAllTests()
  withTestThemes(testThemesOwnFileReplacesTheDefaultThemes)
  withTestThemes(testThemeWithoutTheFileGetsTheDefaultThemes)
  withTestThemes(testFileInNeitherThemeErrors)
  withTestThemes(testThemesOwnFileTakesWhatItLacksFromTheDefaultTheme)
  withTestThemes(testThemesFileTheDefaultThemeLacksIsIgnored)
  withTestThemes(testThemeWithAFileThatCantBeLoadedIsInvalid)
  withTestThemes(testDefaultThemeWithAFileThatCantBeLoadedErrors)
  withTestThemes(testValidatingAThemeLoadsNoImage)
  withTestThemes(testRootHasTheSizeOfTheElementsLayoutRect)
  testRootTheLayoutCantSizeAndPlaceIsRefused()
  withTestThemes(testTemplateBesideTheRootIsPlacedByRef)
  withTestThemes(testReloadsFromTheNewThemeAfterTheThemeChanged)
  withTestThemes(testTracksRunWhenTheStyleIsUpdated)
  withTestThemes(testStylesOfOneFileShareImagesButNotTracks)
  withTestThemes(testElementLoadsItsFileInItsFirstUpdate)
  withTestThemes(testElementLoadsTheNewThemesFileInItsUpdate)
  withTestThemes(testElementDrawnBeforeItsFirstUpdateErrors)
  -- elements need a window to draw on
  if love.graphics.isActive() then
    withTestThemes(testElementDrawsItsFileOverItsLayoutRect)
    withTestThemes(testUpdatingAnElementRunsItsFilesTracks)
  end
end

runAllTests()
