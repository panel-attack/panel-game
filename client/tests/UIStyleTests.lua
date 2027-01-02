local class = require("common.lib.class")
local consts = require("common.engine.consts")
local UIStyle = require("client.src.ui.UIStyle")
local UIElement = require("client.src.ui.UIElement")
local MenuItem = require("client.src.ui.MenuItem")
local ButtonMenuItem = require("client.src.ui.ButtonMenuItem")
local ButtonGroupMenuItem = require("client.src.ui.ButtonGroupMenuItem")
local SliderMenuItem = require("client.src.ui.SliderMenuItem")
local SwitchMenuItem = require("client.src.ui.SwitchMenuItem")
local KeyBindingMenuItem = require("client.src.ui.KeyBindingMenuItem")
local Button = require("client.src.ui.Button")
local ButtonGroup = require("client.src.ui.ButtonGroup")
local ImageButton = require("client.src.ui.ImageButton")
local ui = require("client.src.ui")
local tableUtils = require("common.lib.tableUtils")
local fileUtils = require("client.src.FileUtils")
local Layout = require("client.src.ui.Layout")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local Theme = require("client.src.mods.Theme")
local TestUtils = require("common.tests.TestUtils")

local TEST_DATA = "client/tests/UIStyleTestData/"
-- files that fail to read, for a root the layout can't size and place or a state that can't be built, outside any theme
local REFUSED_FILES = TEST_DATA .. "RefusedFiles/"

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

  assertEqual(ids(assert(style.root).children), "OwnFill,OwnImage", "Only the theme's own drawables should be loaded")
end

-- A theme without a file for an element draws the default theme's
local function testThemeWithoutTheFileGetsTheDefaultThemes()
  config.theme = "UIStylePlainTheme"

  local style = loadedStyle("TestElement")

  assertEqual(ids(assert(style.root).children), "DefaultFill,DefaultDot", "The default theme's drawables should be loaded")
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

  local root = assert(style.root)
  assertEqual(ids(root.children), "DefaultsImage,DefaultsParts", "The theme's own drawables should be loaded")
  assert(root.children[1].texture, "The image should be the default theme's")
  assertEqual(ids(root.children[2].children), "PartDot", "The import should be the default theme's file")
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

-- A theme's file of a name the default theme has no file of is no element's, so the theme can't be used, and says which file it is
local function testThemeWithAFileTheDefaultThemeLacksIsInvalid()
  local theme = Theme(TEST_DATA .. "ExtraFileTheme", "UIStyleExtraFileTheme")

  local isValid, reason = theme:validate()

  assertEqual(isValid, false, "The theme should be invalid")
  assert(tostring(reason):find("NotInDefault.json", 1, true), "The reason should name the file, it is: " .. tostring(reason))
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

  assertEqual(assert(style.root).width .. "x" .. assert(style.root).height, "20x10", "The root's size when it is loaded")
  style:resize(32, 12)
  style:update(0, 32, 12)

  local root = assert(style.root)
  assertEqual(root.width .. "x" .. root.height, "32x12", "The root's size after the rect was resized")
  assert(style.drawables == drawables, "Resizing the rect should not reload the file")
end

-- Returns the problems validating the refused file of the name finds
---@param name string
---@return string[]
local function problemsOfRefusedFile(name)
  local problems = {}
  UIStyle.validateFile({REFUSED_FILES}, REFUSED_FILES .. name .. ".json", problems)
  return problems
end

-- Asserts that validating the file finds a problem naming the file and holding the reason
local function assertRefused(name, reason)
  local described = table.concat(problemsOfRefusedFile(name), "\n")
  assert(described:find(name .. ".json", 1, true), "The problem should name the file, it is: " .. described)
  assert(described:find(reason, 1, true), "The problem should say " .. reason .. ", it is: " .. described)
end

-- Every problem of a file is found, each naming the file
local function testEveryProblemOfAFileIsFound()
  local problems = problemsOfRefusedFile("TwoProblems")

  assertEqual(#problems, 2, "The root's size and the rectangle's color should each be a problem, got: " .. table.concat(problems, "; "))
  for _, problem in ipairs(problems) do
    assert(problem:find("TwoProblems.json", 1, true), "Each problem should name the file, it is: " .. problem)
  end
end

-- Each problem names its file once, whether reading, laying out or building the file found it
local function testEachProblemNamesItsFileOnce()
  for _, name in ipairs({"NotJson", "SharedIdWrittenDifferently", "TwoRoots", "SizedRoot", "TwoProblems"}) do
    local problems = problemsOfRefusedFile(name)
    assert(#problems > 0, name .. ".json should have a problem")
    for _, problem in ipairs(problems) do
      local _, timesNamed = problem:gsub(name .. "%.json", "")
      assertEqual(timesNamed, 1, "How many times the problem names " .. name .. ".json: " .. problem)
    end
  end
  assertRefused("NotJson", "isn't valid JSON")
end

-- The layout sizes and places the root, so a file can't, and the root is one container
local function testRootTheLayoutCantSizeAndPlaceIsRefused()
  assertRefused("SizedRoot", "size")
  assertRefused("MovedRoot", "position")
  assertRefused("AnchoredRoot", "the element's layout places it")
  assertRefused("ShapeRoot", "type")
  assertRefused("TwoRoots", "one top-level drawable")
end

-- A template isn't drawn, so it can sit beside the root for the root's drawables to place copies of
local function testTemplateBesideTheRootIsPlacedByRef()
  local style = loadedStyle("TemplateBesideRoot")

  assertEqual(#style.drawables, 1, "Only the root should be built")
  local root = assert(style.root)
  assertEqual(root.width .. "x" .. root.height, "20x10", "The root's size")
  assertEqual(ids(root.children), "FirstDot,SecondDot", "The root's children should be the two copies")
  assertEqual(root.children[2].x, 6, "The second copy should be where its overrides place it")
end

-- A style loaded for one theme loads the new theme's file once the theme changed
local function testReloadsFromTheNewThemeAfterTheThemeChanged()
  local style = loadedStyle("TestElement")

  config.theme = "UIStylePlainTheme"
  style:update(0, 20, 10)

  assertEqual(ids(assert(style.root).children), "DefaultFill,DefaultDot", "The drawables should come from the new theme")
end

-- The file's tracks run when the style is updated, on its own animator
local function testTracksRunWhenTheStyleIsUpdated()
  local style = loadedStyle("TestElement")

  style:update(0.5, 20, 10)

  local alpha = assert(style.root).children[1].alpha
  assert(math.abs(alpha - 0.5) < 0.001, "The fill should be half faded, its alpha is " .. alpha)
end

-- Two elements drawing with one file each run its tracks on their own, and draw its images from the same texture
local function testStylesOfOneFileShareImagesButNotTracks()
  local first = loadedStyle("TestElement")
  local second = loadedStyle("TestElement")

  first:update(0.5, 20, 10)

  local root = assert(second.root)
  assertEqual(root.children[1].alpha, 1, "The other style's fill should not have faded")
  assert(assert(first.root).children[2].texture == root.children[2].texture, "Both styles should draw the same texture")
end

local pixelsDrawnBy = TestUtils.pixelsDrawnBy

-- Draws the element tree into a new canvas of the given size and returns the pixels
local function drawnPixels(root, width, height)
  return pixelsDrawnBy(width, height, function()
    root:draw()
  end)
end

-- Runs a frame of the element tree as the game does: updates it by the given seconds, lays it out and draws it into a new canvas of
-- the given size, and returns the pixels
local function pixelsOfFrame(root, width, height, dt)
  root:update(dt or 0)
  root:layOut()
  return drawnPixels(root, width, height)
end

local BLACK = TestUtils.BLACK

-- Updates the style for a rect of the given size and resizes it to that size, as an element's update and layout do, then draws it
-- over the rect, whose top left is at 4, 4 of a black canvas 24 by 16, and returns the pixels
local function pixelsOfStyleDrawnOver(style, width, height)
  style:update(0, width, height)
  style:resize(width, height)
  return pixelsDrawnBy(24, 16, function()
    love.graphics.translate(4, 4)
    style:draw()
  end)
end

-- A file's drawables placed from a point of the rect, or a distance outside its sides, follow the rect's size each time it is
-- resized
local function testDrawablesPlacedFromTheRectFollowItsSize()
  local style = UIStyle("Decorated")

  local pixels = pixelsOfStyleDrawnOver(style, 12, 8)
  assertPixel(pixels, 2, 2, {0, 0, 1}, "The first pixel of the frame 2 outside the rect")
  assertPixel(pixels, 17, 13, {0, 0, 1}, "The last pixel of the frame 2 outside the rect")
  assertPixel(pixels, 18, 13, BLACK, "Right of the frame")
  assertPixel(pixels, 14, 6, {1, 0, 0}, "The first pixel of the pin centered on the rect's right middle")
  assertPixel(pixels, 17, 9, {1, 0, 0}, "The last pixel of the pin centered on the rect's right middle")
  assertPixel(pixels, 13, 6, {0, 0, 1}, "Left of the pin")

  pixels = pixelsOfStyleDrawnOver(style, 8, 8)
  assertPixel(pixels, 13, 13, {0, 0, 1}, "The last pixel of the frame 2 outside the narrowed rect")
  assertPixel(pixels, 14, 13, BLACK, "Right of the frame around the narrowed rect")
  assertPixel(pixels, 10, 6, {1, 0, 0}, "The first pixel of the pin on the narrowed rect's right middle")
  assertPixel(pixels, 14, 6, BLACK, "Right of the pin on the narrowed rect's right middle")
end

-- Runs the test with the given names among the files whose root gives its own size, putting the list back afterwards
---@param names string[]
---@param test function
local function withSizedFileNames(names, test)
  local sizedFileNames = UIStyle.SIZED_FILE_NAMES
  UIStyle.SIZED_FILE_NAMES = {}
  tableUtils.appendToList(UIStyle.SIZED_FILE_NAMES, sizedFileNames)
  tableUtils.appendToList(UIStyle.SIZED_FILE_NAMES, names)
  local ok, err = pcall(test)
  UIStyle.SIZED_FILE_NAMES = sizedFileNames
  if not ok then
    error(err, 0)
  end
end

-- A file named as sized is laid out at its root's size and drawn scaled down evenly to fit the rect, centered in it, and never
-- scaled up past its size
local function testSizedFileIsDrawnScaledDownToFitTheRect()
  withSizedFileNames({"SizedElement"}, function()
    local style = UIStyle("SizedElement")

    local pixels = pixelsOfStyleDrawnOver(style, 12, 12)
    local root = assert(style.root)
    assertEqual(root.width .. "x" .. root.height, "20x10", "The root keeps the file's size")
    assertPixel(pixels, 4, 7, {1, 0, 0}, "The first pixel of the file scaled to 12x6, centered down the rect")
    assertPixel(pixels, 4, 6, BLACK, "Above the scaled file")
    assertPixel(pixels, 15, 12, {1, 0, 0}, "The last pixel of the scaled file")
    assertPixel(pixels, 15, 13, BLACK, "Below the scaled file")

    style:update(0, 22, 12)
    style:resize(22, 12)
    pixels = pixelsDrawnBy(24, 16, function()
      love.graphics.translate(1, 2)
      style:draw()
    end)
    assertPixel(pixels, 2, 3, {1, 0, 0}, "The first pixel of the file at its own size, centered in the larger rect")
    assertPixel(pixels, 1, 3, BLACK, "Left of the file at its own size")
    assertPixel(pixels, 21, 12, {1, 0, 0}, "The last pixel of the file at its own size")
    assertPixel(pixels, 22, 12, BLACK, "Right of the file at its own size")
  end)
end

-- Only a file named as sized gives its root a size, and such a file must
local function testOnlyAFileNamedAsSizedGivesItsRootASize()
  withSizedFileNames({"UnsizedSizedElement"}, function()
    assertRefused("SizedRoot", "the element's layout sizes it")
    assertRefused("UnsizedSizedElement", "needs a size")
  end)
end

local STATES = {"default", "selected", "pressed"}

-- Returns the style with states after its first update, which loads it for an element whose layout rect is 20 by 10, for an element
-- that can show the given states, in the given state
local function loadedStatefulStyle(states, state)
  local style = UIStyle("StatefulElement", states)
  style:update(0, 20, 10, state)
  return style
end

-- The root draws its children in every state, and after them the drawables of the one state it is in
local function testOnlyTheCurrentStatesDrawablesFollowTheChildren()
  local style = loadedStatefulStyle(STATES, "default")
  assertEqual(ids(assert(style.root).children), "Always,DefaultFill", "The drawables in the default state")

  style:update(0, 20, 10, "selected")

  local root = assert(style.root)
  assertEqual(ids(root.children), "Always,SelectedFill,SelectedGlow", "The drawables in the selected state")
  assertEqual(root.children[2].width, 20, "A shape of a state should fill the root")
end

-- A state the file has no drawables for draws only the children
local function testStateWithoutDrawablesDrawsOnlyTheChildren()
  local style = loadedStatefulStyle(STATES, "pressed")

  assertEqual(ids(assert(style.root).children), "Always", "The drawables in the pressed state")
end

-- A state's tracks start when it is entered, so they start over when it is entered again
local function testStatesTracksStartOverWhenItIsEnteredAgain()
  local style = loadedStatefulStyle(STATES, "selected")
  style:update(0.5, 20, 10, "selected")
  assert(math.abs(assert(style.root).children[2].alpha - 0.5) < 0.001, "The selected fill should be half faded before the state is left")

  style:update(0, 20, 10, "default")
  style:update(0, 20, 10, "selected")

  assertEqual(assert(style.root).children[2].alpha, 1, "The selected fill should start over")
end

-- A drawable two states list with the same id is kept when the element changes between them, so its tracks run on
local function testDrawableTwoStatesShareKeepsItsTracksRunning()
  local style = UIStyle("SharedStateElement", STATES)
  style:update(0, 20, 10, "selected")
  style:update(0.5, 20, 10, "selected")
  local fade = assert(style.root).children[1]

  style:update(0, 20, 10, "pressed")
  assertEqual(ids(assert(style.root).children), "SharedFade,PressedFill", "The drawables in the pressed state")
  assert(assert(style.root).children[1] == fade, "The pressed state should keep the selected state's fade")
  style:update(0.25, 20, 10, "pressed")
  style:update(0, 20, 10, "selected")

  local root = assert(style.root)
  assertEqual(ids(root.children), "SharedFade", "The drawables back in the selected state")
  assert(root.children[1] == fade, "The selected state should keep the pressed state's fade")
  assert(math.abs(fade.alpha - 0.25) < 0.001, "The fade should have run on through both states, its alpha is " .. fade.alpha)
end

-- A state's drawables are built once, when the style loads, so entering a state again draws the drawables it drew before
local function testStatesDrawablesAreBuiltOnceWhenTheStyleLoads()
  local style = loadedStatefulStyle(STATES, "selected")
  local fill = assert(style.root).children[2]

  style:update(0, 20, 10, "default")
  style:update(0, 20, 10, "selected")

  assert(assert(style.root).children[2] == fill, "Entering the selected state again should draw the fill it drew before")
end

-- Changing state only swaps drawables already built, so a change that starts no track allocates nothing
local function testChangingStateAllocatesNothingWhenNoTrackStarts()
  local style = UIStyle("SharedStateElement", STATES)
  style:update(0, 20, 10, "selected")
  local grownKilobytes = TestUtils.kilobytesAllocatedBy(10000, function()
    style:update(0, 20, 10, "pressed")
    style:update(0, 20, 10, "selected")
  end)

  -- a drawable built on each change is hundreds of bytes, over a megabyte in the 10000 rounds
  assert(grownKilobytes < 100, "changing state 20000 times allocated " .. grownKilobytes .. " kilobytes")
end

-- Two states share a drawable only by writing it the same in both, so a file can't give it a look one of them never draws
local function testSharedIdWrittenDifferentlyIsRefused()
  assertRefused("SharedIdWrittenDifferently", "written differently")
end

-- A file is validated with each of its states, so an image a state draws that isn't there is found when its theme is validated
local function testStatesImageThatIsntThereIsRefused()
  assertRefused("StateImageMissing", "noSuchImage")
end

-- A file with drawables for a state its element never shows has a mistake in it, such as a misspelled state
local function testFileWithAStateItsElementDoesNotHaveErrors()
  local loaded, message = pcall(loadedStatefulStyle, {"default"}, "default")

  assertEqual(loaded, false, "A file with a state its element doesn't have should fail")
  assert(tostring(message):find("StatefulElement.json", 1, true) and tostring(message):find("selected", 1, true),
    "The error should name the file and the state, it is: " .. tostring(message))
end

-- An element can only be in a state it listed
local function testStateTheElementDidNotListErrors()
  local style = loadedStatefulStyle(STATES, "default")

  local entered, message = pcall(style.update, style, 0, 20, 10, "hovered")

  assertEqual(entered, false, "Entering a state the element didn't list should fail")
  assert(tostring(message):find("hovered", 1, true), "The error should name the state, it is: " .. tostring(message))
end

-- A style reloaded for a new theme is still in its state, with the new theme's drawables for it
local function testStateIsKeptWhenTheThemeChanges()
  local style = loadedStatefulStyle(STATES, "selected")

  config.theme = "UIStylePlainTheme"
  style:update(0, 20, 10, "selected")

  assertEqual(ids(assert(style.root).children), "DefaultThemeSelected", "The drawables should be the new theme's for the state")
end

-- An element that is selected or not, drawing with the file with states
local StatefulElement = class(function(self, options)
  self.isSelected = false
end, UIElement)
StatefulElement.uiStyle = "StatefulElement"

function StatefulElement:getAllDrawStates()
  return {"default", "selected"}
end

function StatefulElement:getCurrentDrawState()
  return self.isSelected and "selected" or "default"
end

-- An element's update puts its style in the state its class decides it is in
local function testElementsUpdatePutsItsStyleInItsState()
  local element = StatefulElement({layoutRules = {sizing = Layout.fixedSize(20, 12)}})
  element:update(0)

  element.isSelected = true
  element:update(0)

  assertEqual(element.loadedUIStyle.state, "selected", "The style's state after the element was selected and updated")
end

-- An element is drawn in the state its last update found it in, so drawing only draws
local function testElementIsDrawnInTheStateItsLastUpdateFoundItIn()
  local element = StatefulElement({layoutRules = {sizing = Layout.fixedSize(20, 12)}})
  assertPixel(pixelsOfFrame(element, 20, 12), 10, 6, {0, 1, 0}, "The default state's fill")

  element.isSelected = true
  assertPixel(drawnPixels(element, 20, 12), 10, 6, {0, 1, 0}, "The default state's fill until the element is next updated")

  assertPixel(pixelsOfFrame(element, 20, 12), 10, 6, {1, 0, 0}, "The selected state's fill once it was updated")
end

-- An element whose class decides no states is in the default one
local function testElementIsInTheDefaultStateUnlessItsClassDecides()
  assertEqual(UIElement({}):getCurrentDrawState(), "default", "A plain element's state")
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

-- Drawing only draws, so an element drawn before the update or layout that loads its file is drawn out of order
local function testElementDrawnBeforeItsFirstUpdateAndLayoutErrors()
  local _, element = rootWithACenteredTestElement()

  local drawn, message = pcall(element.drawSelf, element)

  assertEqual(drawn, false, "Drawing an element before its first update and layout should fail")
  assert(tostring(message):find("before its first update and layout", 1, true), "The error should say why, it is: " .. tostring(message))
end

-- An element added once its parent had its update, as by an element updated later, is drawn the same frame, as the layout in between
-- loads its file
local function testAnElementAddedAfterTheUpdateIsDrawnTheSameFrame()
  local root = UIElement({layoutRules = {sizing = Layout.fixedSize(40, 24)}})
  root:update(0)
  root:addChild(TestElement({layoutRules = {sizing = Layout.fixedSize(20, 12), floating = Layout.floatAt("centerCenter", 0, 0)}}))
  root:layOut()

  root:draw()
end

-- An element hidden for every update so far is drawn the same frame it is shown after the update
local function testAnElementShownAfterTheUpdateIsDrawnTheSameFrame()
  local root, element = rootWithACenteredTestElement()
  element:setVisibility(false)
  root:update(0)
  root:layOut()
  root:update(0)

  element:setVisibility(true)
  root:layOut()

  root:draw()
end

-- Updating an element runs its file's tracks, so they move only while the element is updated
local function testUpdatingAnElementRunsItsFilesTracks()
  local root = rootWithACenteredTestElement()
  pixelsOfFrame(root, 40, 24)

  assertPixel(pixelsOfFrame(root, 40, 24, 0.5), 10, 6, {0.5, 0, 0}, "The half faded fill")
end

-- Runs the test with the game's real default theme and the given theme selected, which can be the theme without UI style files
local function withRealDefaultTheme(selectedTheme, test)
  local originalTheme = config.theme
  themes.UIStylePlainTheme = Theme(TEST_DATA .. "PlainTheme", "UIStylePlainTheme")
  config.theme = selectedTheme
  local ok, err = pcall(test)
  config.theme = originalTheme
  themes.UIStylePlainTheme = nil
  if not ok then
    error(err, 0)
  end
end

-- Returns the states the UI style file has drawables for, after the default state, in which one without states draws
---@param file UIStyleFile
---@return string[]
local function statesOfFile(file)
  local states = {}
  for state in pairs(file.states) do
    if state ~= "default" then
      states[#states + 1] = state
    end
  end
  table.sort(states)
  table.insert(states, 1, "default")
  return states
end

-- Returns whether anything was drawn on the black pixels
---@param pixels love.ImageData
---@return boolean
local function isAnythingDrawn(pixels)
  for y = 0, pixels:getHeight() - 1 do
    for x = 0, pixels:getWidth() - 1 do
      local r, g, b = pixels:getPixel(x, y)
      if r + g + b > 0.05 then
        return true
      end
    end
  end
  return false
end

-- Every UI style file of the default theme loads and draws over a rect in each state it has drawables for, whatever its art is,
-- and draws something in one of them at least, once a second passed for art that draws itself in. A state can draw nothing, as a
-- choice that isn't picked shows its group's well.
local function testEveryDefaultThemeFileDrawsInEachOfItsStates()
  local fileNames = love.filesystem.getDirectoryItems(Theme.defaultThemeDirectoryPath .. "/" .. UIStyle.FOLDER)
  table.sort(fileNames)
  for _, fileName in ipairs(fileNames) do
    local name = fileName:match("^(.+)%.json$")
    if name then
      local states = statesOfFile(themes[config.theme]:getUIStyleFile(name))
      local style = UIStyle(name, states)
      local drawsSomething = false
      for _, state in ipairs(states) do
        style:update(0, 120, 40, state)
        style:resize(120, 40)
        style:update(1, 120, 40, state)
        local pixels = pixelsDrawnBy(120, 40, function()
          style:draw()
        end)
        drawsSomething = drawsSomething or isAnythingDrawn(pixels)
      end
      assert(drawsSomething, fileName .. " should draw something in one of its states at least")
    end
  end
end

local FILES_WITH_FULLY_ROUND_SHAPES = {"ChallengeStagePip.json", "ModMenuItemGrip.json", "ReadyCheck.json"}
local FILES_OF_THIN_BARS = {"BarPart.json"}
local FILES_OF_BUTTONS = {"ButtonMenuItem.json", "HintButton.json", "LeaderboardMenuItem.json", "ModTile.json", "PillMenuItem.json",
                          "ReadyMenuItem.json", "RoundIconButton.json"}
local ROUNDER_ART = {"menu/Row", "UIStyles/ButtonMenuItem.json#Plate"}

-- Asserts that no box of the drawable data or of any inside it has other corners than Layout.CORNER_RADIUS less its inset. A filled
-- one has to be a picture, as a drawn one's corners aren't smooth.
---@param data table
---@param fileName string
local function assertBoxCorners(data, fileName)
  if data.cornerRadius then
    assertEqual(data.cornerRadius, Layout.CORNER_RADIUS - (data.inset or 0), "The corner radius of a drawable of " .. fileName)
    assert(data.lineWidth, "a filled box of " .. fileName .. " is drawn instead of a picture, so its corners aren't smooth")
  end
  assert(not tableUtils.contains(ROUNDER_ART, data.filePath or data.ref), fileName .. " puts a button's art under something else")
  for _, value in pairs(data) do
    if type(value) == "table" then
      assertBoxCorners(value, fileName)
    end
  end
end

-- Every box of the default theme has the same smooth corners, except the rounder buttons and the parts of thin bars. One drawn
-- inside another's edge has corners parallel to them.
local function testEveryBoxOfTheDefaultThemeHasTheSameCorners()
  local folder = Theme.defaultThemeDirectoryPath .. "/" .. UIStyle.FOLDER
  for _, fileName in ipairs(love.filesystem.getDirectoryItems(folder)) do
    local hasOtherCorners = tableUtils.trueForAny({FILES_WITH_FULLY_ROUND_SHAPES, FILES_OF_THIN_BARS, FILES_OF_BUTTONS}, function(files)
      return tableUtils.contains(files, fileName)
    end)
    if not hasOtherCorners then
      assertBoxCorners(assert(fileUtils.readJsonFile(folder .. "/" .. fileName)), fileName)
    end
  end
end

-- The radius of the box's picture is measured where its top edge begins, at half its strength
local function testTheBoxPictureHasTheCornerRadiusOfTheLayout()
  local pixels = love.image.newImageData(Theme.defaultThemeDirectoryPath .. "/menu/Box@2x.png")
  local column = 0
  while select(4, pixels:getPixel(column, 0)) < 0.9 do
    column = column + 1
  end
  assert(math.abs(column / 2 - Layout.CORNER_RADIUS) <= 2.5, "the box's top edge begins " .. column / 2 .. " from its side")
end

-- Returns what the default theme's ready row draws over a rect of the given width in the state, with room around it, the given
-- seconds after it got into the state
---@param width number
---@param state string
---@param seconds number
---@return love.ImageData
local function pixelsOfReadyRow(width, state, seconds)
  local style = UIStyle("ReadyMenuItem", {"default", "selected", "pressed", "ready", "readyPressed"})
  style:update(0, width, 56, state)
  style:resize(width, 56)
  style:update(seconds, width, 56, state)
  return pixelsDrawnBy(800, 96, function()
    love.graphics.translate(80, 20)
    style:draw()
  end)
end

-- Nothing is left of the glint that crosses a row whose player got ready once it has crossed, up to the widest column
local function testReadyGlintLeavesNothing()
  for _, width in ipairs({160, 300, 436}) do
    local selected = pixelsOfReadyRow(width, "selected", 1)
    local difference = TestUtils.largestPixelDifference(pixelsOfReadyRow(width, "ready", 1), selected)
    assert(difference < 0.01, "A ready row " .. width .. " wide still differs by " .. difference .. " once its glint has crossed")
  end
end

-- Every kind of element the UI offers that is drawn from a UI style file can be in each state the default theme's file draws, as
-- a file with a state its element is never in can't be used
local function testEveryElementCanBeInEachStateOfItsDefaultThemeFile()
  local kindNames = tableUtils.getKeys(ui)
  table.sort(kindNames)
  for _, kindName in ipairs(kindNames) do
    local kind = ui[kindName]
    if type(kind) == "table" and kind.uiStyle and kind.getAllDrawStates then
      local elementStates = kind.getAllDrawStates(kind)
      for _, state in ipairs(tableUtils.getKeys(themes[config.theme]:getUIStyleFile(kind.uiStyle).states)) do
        assert(tableUtils.contains(elementStates, state),
               kindName .. " is never in the state " .. state .. " that " .. kind.uiStyle .. ".json draws")
      end
    end
  end
end

-- A menu row drawn from the test themes' file whose pressed state shares a drawable with its selected state
local SharedStateMenuItem = class(function(self, options)
end, MenuItem)
SharedStateMenuItem.uiStyle = "SharedStateElement"

-- Pressing a selected row and letting it go keeps the drawable its selected and pressed states share, its tracks running on
local function testPressedMenuItemKeepsTheDrawableItSharesWithTheSelectedState()
  local menuItem = SharedStateMenuItem({layoutRules = {sizing = Layout.fixedSize(20, 10)}})
  menuItem:layOut()
  menuItem:setSelected(true)
  menuItem:update(0)
  menuItem:update(0.5)
  local fade = menuItem.loadedUIStyle.root.children[1]

  menuItem:setPressed(true)
  menuItem:update(0)
  assertEqual(ids(menuItem.loadedUIStyle.root.children), "SharedFade,PressedFill", "The drawables of the pressed row")
  assert(menuItem.loadedUIStyle.root.children[1] == fade, "The pressed row should keep the selected row's fade")
  menuItem:update(0.25)
  menuItem:setPressed(false)
  menuItem:update(0)

  assert(menuItem.loadedUIStyle.root.children[1] == fade, "The row let go should keep the pressed row's fade")
  assert(math.abs(fade.alpha - 0.25) < 0.001, "The fade should have run on through the press, its alpha is " .. fade.alpha)
end

-- Returns a laid out menu item of no particular kind without parts, so only the item's own drawing shows
local function emptyMenuItem()
  local menuItem = MenuItem({layoutRules = {sizing = Layout.fixedSize(44, 14)}})
  menuItem:layOut()
  return menuItem
end

-- Returns a laid out button row whose title has no text, so only the row's own drawing shows
local function emptyButtonMenuItem()
  local menuItem = ButtonMenuItem({title = "", translate = false}, function() end)
  menuItem:layOut()
  return menuItem
end

-- Returns the pixels the element draws over its rect on black in a frame
local function elementPixels(element)
  return pixelsOfFrame(element, element.layoutRect.width, element.layoutRect.height)
end

-- Errors unless every pixel has the color of the same pixel in expected
local function assertSamePixels(pixels, expected, message)
  for y = 0, expected:getHeight() - 1 do
    for x = 0, expected:getWidth() - 1 do
      local r, g, b = expected:getPixel(x, y)
      assertPixel(pixels, x, y, {r, g, b}, message)
    end
  end
end

-- A menu item of no particular kind draws nothing of its own, selected or not
local function testMenuItemOfNoKindDrawsNothing()
  local menuItem = emptyMenuItem()
  local black = pixelsDrawnBy(menuItem.layoutRect.width, menuItem.layoutRect.height, function() end)
  assertSamePixels(elementPixels(menuItem), black, "A menu item")

  menuItem:setSelected(true)

  assertSamePixels(elementPixels(menuItem), black, "A selected menu item")
end

-- A row is pressed while a touch holds it down, and back in the state it was in once the touch lets go
local function testMenuItemIsPressedWhileATouchHoldsIt()
  local menuItem = MenuItem({})
  menuItem:setSelected(true)
  menuItem:setPressed(true)
  assertEqual(menuItem:getCurrentDrawState(), "pressed", "The state of a held row")

  menuItem:setPressed(false)

  assertEqual(menuItem:getCurrentDrawState(), "selected", "The state of a row let go")
end

-- A row that warns is in the warning state of each state it is in, and back in that state once it stops warning
local function testMenuItemThatWarnsIsInTheWarningStates()
  local menuItem = MenuItem({})
  menuItem:setWarning(true)
  assertEqual(menuItem:getCurrentDrawState(), "warning", "The state of a row that warns")

  menuItem:setSelected(true)
  assertEqual(menuItem:getCurrentDrawState(), "warningSelected", "The state of a selected row that warns")

  menuItem:setPressed(true)
  assertEqual(menuItem:getCurrentDrawState(), "warningPressed", "The state of a held row that warns")

  menuItem:setPressed(false)
  menuItem:setWarning(false)
  assertEqual(menuItem:getCurrentDrawState(), "selected", "The state of a selected row no longer warning")
end

-- A theme with its own button row file shows that and none of the default theme's plate
local function testThemesOwnButtonMenuItemFileReplacesTheDefaultThemes()
  local menuItem = emptyButtonMenuItem()
  local pixels = elementPixels(menuItem)
  assertPixel(pixels, 10, 7, {0, 1, 0}, "The theme's own fill")
  assertPixel(pixels, 10, 0, {0, 1, 0}, "The theme's own fill where the default theme's plate has its edge")

  menuItem:setSelected(true)

  assertPixel(elementPixels(menuItem), 10, 7, {1, 0, 0}, "The theme's own selected fill")
end

-- Each kind of setting row is drawn from a UI style file of its own, named for its kind, so a theme can draw each its own way
local function testEachKindOfSettingRowHasItsOwnFile()
  for _, rowClass in ipairs({ButtonGroupMenuItem, SliderMenuItem, SwitchMenuItem, KeyBindingMenuItem}) do
    assertEqual(rowClass.uiStyle, rowClass.TYPE, "The file a kind of setting row is drawn from")
  end
end

-- Returns a laid out button 40 by 12 with nothing in it
local function emptyButton()
  local button = Button({layoutRules = {sizing = Layout.fixedSize(40, 12)}})
  button:layOut()
  return button
end

-- A button is in its pressed state while a touch holds it down
local function testButtonIsPressedWhileATouchHoldsIt()
  local button = Button({})
  assertEqual(button:getCurrentDrawState(), "default", "The state of a button nothing holds")

  button:setPressed(true)

  assertEqual(button:getCurrentDrawState(), "pressed", "The state of a held button")
end

-- A picked button has states of its own, one for while a touch holds it down
local function testPickedButtonHasItsOwnStatesHeldOrNot()
  local button = Button({})
  button:setPicked(true)
  assertEqual(button:getCurrentDrawState(), "picked", "The state of a picked button nothing holds")

  button:setPressed(true)

  assertEqual(button:getCurrentDrawState(), "pickedPressed", "The state of a held picked button")

  button:setPicked(false)

  assertEqual(button:getCurrentDrawState(), "pressed", "The state of a held button no longer picked")
end

-- A theme with its own button file shows that and none of the default theme's fill or outline
local function testThemesOwnButtonFileReplacesTheDefaultThemes()
  local button = emptyButton()
  local pixels = elementPixels(button)
  assertPixel(pixels, 20, 6, {0, 1, 0}, "The theme's own fill")
  assertPixel(pixels, 20, 0, {0, 1, 0}, "The theme's own fill where the default theme's outline would be")

  button:setPressed(true)

  assertPixel(elementPixels(button), 20, 6, {1, 0, 0}, "The theme's own pressed fill")

  button:setPicked(true)

  assertPixel(elementPixels(button), 20, 6, {1, 1, 0}, "The theme's own picked and pressed fill")

  button:setPressed(false)

  assertPixel(elementPixels(button), 20, 6, {0, 0, 1}, "The theme's own picked fill")
end

-- An image button is drawn from its own file, not the button file, so a theme can draw an image's button apart from a text's
local function testImageButtonIsDrawnFromItsOwnFile()
  local button = ImageButton({
    image = love.graphics.newImage(love.image.newImageData(4, 4)),
    layoutRules = {sizing = Layout.fixedSize(40, 12)},
  })
  button:layOut()

  assertPixel(elementPixels(button), 1, 1, {1, 0, 1}, "The theme's own image button fill beside the image")
end

-- An image button fits its image inside its padding, so what its file draws behind the image shows around it
local function testImageButtonsFillShowsAroundTheImageInsideItsPadding()
  local white = love.image.newImageData(4, 4)
  white:mapPixel(function()
    return 1, 1, 1, 1
  end)
  local button = ImageButton({
    image = love.graphics.newImage(white),
    layoutRules = {sizing = Layout.fixedSize(20, 20), padding = Layout.padding(4)},
  })
  button:layOut()

  local pixels = elementPixels(button)
  assertPixel(pixels, 10, 10, {1, 1, 1}, "The image in the middle of the button")
  assertPixel(pixels, 1, 1, {1, 0, 1}, "The fill in the top left padding")
  assertPixel(pixels, 18, 18, {1, 0, 1}, "The fill in the bottom right padding")
end

-- Errors unless the middle of the button has the color in the pixels its group drew
local function assertButtonMiddle(pixels, button, color, message)
  local rect = button.layoutRect
  assertPixel(pixels, math.floor(rect.x + rect.width / 2), math.floor(rect.y + rect.height / 2), color, message)
end

-- A button group's picked button is drawn in its file's picked state and the others, and a button no longer picked, in the default one
local function testButtonGroupDrawsOnlyItsPickedButtonAsPicked()
  local first = emptyButton()
  local second = emptyButton()
  local group = ButtonGroup({buttons = {first, second}, values = {1, 2}, selectedIndex = 1})
  group:layOut()
  local pixels = elementPixels(group)
  assertButtonMiddle(pixels, first, {0, 0, 1}, "The theme's picked fill on the picked button")
  assertButtonMiddle(pixels, second, {0, 1, 0}, "The theme's fill on the button that isn't picked")

  group:setSelectedIndex(2)

  pixels = elementPixels(group)
  assertButtonMiddle(pixels, first, {0, 1, 0}, "The theme's fill on the button no longer picked")
  assertButtonMiddle(pixels, second, {0, 0, 1}, "The theme's picked fill on the newly picked button")
end

-- Runs the tests that need no window, kept apart from the others as a Lua function can use at most 60 of the file's locals
local function runTestsThatDrawNothing()
  withTestThemes(testThemesOwnFileReplacesTheDefaultThemes)
  withTestThemes(testThemeWithoutTheFileGetsTheDefaultThemes)
  withTestThemes(testFileInNeitherThemeErrors)
  withTestThemes(testThemesOwnFileTakesWhatItLacksFromTheDefaultTheme)
  withTestThemes(testThemesFileTheDefaultThemeLacksIsIgnored)
  withTestThemes(testThemeWithAFileThatCantBeLoadedIsInvalid)
  withTestThemes(testThemeWithAFileTheDefaultThemeLacksIsInvalid)
  withTestThemes(testDefaultThemeWithAFileThatCantBeLoadedErrors)
  withTestThemes(testValidatingAThemeLoadsNoImage)
  withTestThemes(testRootHasTheSizeOfTheElementsLayoutRect)
  testRootTheLayoutCantSizeAndPlaceIsRefused()
  testOnlyAFileNamedAsSizedGivesItsRootASize()
  withTestThemes(testTemplateBesideTheRootIsPlacedByRef)
  withTestThemes(testReloadsFromTheNewThemeAfterTheThemeChanged)
  withTestThemes(testTracksRunWhenTheStyleIsUpdated)
  withTestThemes(testStylesOfOneFileShareImagesButNotTracks)
  withTestThemes(testOnlyTheCurrentStatesDrawablesFollowTheChildren)
  withTestThemes(testStateWithoutDrawablesDrawsOnlyTheChildren)
  withTestThemes(testStatesTracksStartOverWhenItIsEnteredAgain)
  withTestThemes(testDrawableTwoStatesShareKeepsItsTracksRunning)
  withTestThemes(testStatesDrawablesAreBuiltOnceWhenTheStyleLoads)
  withTestThemes(testChangingStateAllocatesNothingWhenNoTrackStarts)
  testSharedIdWrittenDifferentlyIsRefused()
  testEveryProblemOfAFileIsFound()
  testEachProblemNamesItsFileOnce()
  testStatesImageThatIsntThereIsRefused()
  withTestThemes(testFileWithAStateItsElementDoesNotHaveErrors)
  withTestThemes(testStateTheElementDidNotListErrors)
  withTestThemes(testStateIsKeptWhenTheThemeChanges)
  withTestThemes(testElementsUpdatePutsItsStyleInItsState)
  testElementIsInTheDefaultStateUnlessItsClassDecides()
  withTestThemes(testElementLoadsItsFileInItsFirstUpdate)
  withTestThemes(testElementLoadsTheNewThemesFileInItsUpdate)
  withTestThemes(testElementDrawnBeforeItsFirstUpdateAndLayoutErrors)
  withTestThemes(testAnElementAddedAfterTheUpdateIsDrawnTheSameFrame)
  withTestThemes(testAnElementShownAfterTheUpdateIsDrawnTheSameFrame)
  testButtonIsPressedWhileATouchHoldsIt()
  testMenuItemIsPressedWhileATouchHoldsIt()
  testMenuItemThatWarnsIsInTheWarningStates()
  testPickedButtonHasItsOwnStatesHeldOrNot()
  testEveryBoxOfTheDefaultThemeHasTheSameCorners()
  testTheBoxPictureHasTheCornerRadiusOfTheLayout()
end

local function runAllTests()
  runTestsThatDrawNothing()
  -- elements need a window to draw on
  withTestThemes(testPressedMenuItemKeepsTheDrawableItSharesWithTheSelectedState)
  testEachKindOfSettingRowHasItsOwnFile()
  if love.graphics.isActive() then
    withRealDefaultTheme(consts.DEFAULT_THEME_ID, testEveryDefaultThemeFileDrawsInEachOfItsStates)
    withRealDefaultTheme("UIStylePlainTheme", testEveryDefaultThemeFileDrawsInEachOfItsStates)
    withRealDefaultTheme(consts.DEFAULT_THEME_ID, testReadyGlintLeavesNothing)
    withRealDefaultTheme(consts.DEFAULT_THEME_ID, testEveryElementCanBeInEachStateOfItsDefaultThemeFile)
    withTestThemes(testDrawablesPlacedFromTheRectFollowItsSize)
    withTestThemes(testSizedFileIsDrawnScaledDownToFitTheRect)
    withTestThemes(testElementDrawsItsFileOverItsLayoutRect)
    withTestThemes(testUpdatingAnElementRunsItsFilesTracks)
    withTestThemes(testElementIsDrawnInTheStateItsLastUpdateFoundItIn)
    withTestThemes(testMenuItemOfNoKindDrawsNothing)
    withRealDefaultTheme(consts.DEFAULT_THEME_ID, testMenuItemOfNoKindDrawsNothing)
    withTestThemes(testThemesOwnButtonMenuItemFileReplacesTheDefaultThemes)
    withTestThemes(testThemesOwnButtonFileReplacesTheDefaultThemes)
    withTestThemes(testImageButtonIsDrawnFromItsOwnFile)
    withTestThemes(testImageButtonsFillShowsAroundTheImageInsideItsPadding)
    withTestThemes(testButtonGroupDrawsOnlyItsPickedButtonAsPicked)
  end
end

runAllTests()
