local Label = require("client.src.ui.Label")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local LayoutSolver = require("client.src.ui.LayoutSolver")
local Theme = require("client.src.mods.Theme")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local logger = require("common.lib.logger")
local utf8 = require("common.lib.utf8Additions")
local ReleaseBuild = require("client.tests.ReleaseBuild")

local BACKGROUND_GRAY = 0.5
---@type ClassTable Label without its parameter types, for what they refuse
local UncheckedLabel = Label

-- Runs the test, putting the player's language back afterwards
local function keepingTheLanguage(test)
  local language = Localization:get_language()
  local ok, err = pcall(test)
  GAME:setLanguage(language)
  if not ok then
    error(err, 0)
  end
end

local function testALabelWithAFontNameIsWrittenInThatFontOfTheTheme()
  local label = Label({
    text = "Hi",
    translate = false,
    fontSize = 18
  }, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)

  local strongFont = GAME.theme:getFont(Theme.FONT_NAMES.STRONG, 18)
  assert(label.drawable:getFont() == strongFont, "the label should be written in the theme's strong font")
  assert(label.contentHeight == strongFont:getHeight(), "the label should be as high as a line of the font")
  logger.trace("passed test testALabelWithAFontNameIsWrittenInThatFontOfTheTheme")
end

-- At a canvas scale above 1 LÖVE's text is as high as its lines in pixels, which can be a fraction of a point off its font's
-- height, while a label is a whole line of its font high for each of its lines at any scale
local function testALabelIsALineOfItsFontHighForEachLineAtTwiceTheScale()
  local dpiScale = GraphicsUtil.fontDpiScale
  GraphicsUtil.setFontDpiScale(2)
  local ok, err = pcall(function()
    local font = GAME.theme:getFont(Theme.FONT_NAMES.STRONG, 18)
    local function strongLabel(text)
      return Label({text = text, translate = false, fontSize = 18}, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
    end
    assert(font:getDPIScale() == 2, "the font should be made at twice the scale")
    local oneLine = strongLabel("Hi")
    assert(oneLine.contentHeight == font:getHeight(), "a label is a line of its font high, got " .. oneLine.contentHeight
           .. " for a line " .. font:getHeight() .. " high")
    local twoLines = strongLabel("Hi\nHo")
    assert(twoLines.contentHeight == 2 * font:getHeight(), "a label of two lines is two lines of its font high, got "
           .. twoLines.contentHeight)
    -- laid out at its wrap width until a layout gives it another
    local wrapped = Label({text = "Hi " .. string.rep("w", 30), translate = false, fontSize = 18, wrapWidth = 100},
                          Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
    local _, lines = font:getWrap("Hi " .. string.rep("w", 30), 100)
    assert(#lines > 1 and wrapped.contentHeight == #lines * font:getHeight(), "a wrapped label is a line of its font high for each of its "
           .. #lines .. " lines, got " .. wrapped.contentHeight)
  end)
  GraphicsUtil.setFontDpiScale(dpiScale)
  if not ok then
    error(err, 0)
  end
  logger.trace("passed test testALabelIsALineOfItsFontHighForEachLineAtTwiceTheScale")
end

local function testBodyAndDimmedLabelsAreWrittenInTheBodyFontOfTheTheme()
  local body = Label.createBody({text = "Hi", translate = false, fontSize = 18})
  local dimmed = Label.createDimmed({text = "Hi", translate = false, fontSize = 18})

  local bodyFont = GAME.theme:getFont(Theme.FONT_NAMES.BODY, 18)
  assert(body.drawable:getFont() == bodyFont, "a body label should be written in the theme's body font")
  assert(dimmed.drawable:getFont() == bodyFont, "a dimmed label should be written in the theme's body font")
  logger.trace("passed test testBodyAndDimmedLabelsAreWrittenInTheBodyFontOfTheTheme")
end

local function testALabelWithoutAFontNameErrors()
  local ok, err = pcall(function()
    UncheckedLabel({text = "Hi", translate = false}, nil, Theme.TEXT_COLOR_NAMES.NORMAL)
  end)

  assert(not ok and tostring(err):find("fontName", 1, true), "a label without a fontName should be refused, got: " .. tostring(err))
  logger.trace("passed test testALabelWithoutAFontNameErrors")
end

-- A theme font is another font file in a language with its own script, so a label is written again when the language changes,
-- translated or not
local function testALabelWithAFontNameFollowsTheLanguagesFont()
  keepingTheLanguage(function()
    GAME:setLanguage("EN")
    local translated = Label.createBody({text = "LANG", fontSize = 16})
    local untranslated = Label.createBody({text = "Hi", translate = false, fontSize = 16})
    local englishFont = GAME.theme:getFont(Theme.FONT_NAMES.BODY, 16)

    GAME:setLanguage("JP")
    translated:refreshLocalization()
    untranslated:refreshLocalization()

    local japaneseFont = GAME.theme:getFont(Theme.FONT_NAMES.BODY, 16)
    assert(japaneseFont ~= englishFont, "Japanese should have another body font than English")
    assert(translated.drawable:getFont() == japaneseFont, "the translated label should be written in the Japanese body font")
    assert(untranslated.drawable:getFont() == japaneseFont, "the untranslated label should be written in the Japanese body font")
  end)
  logger.trace("passed test testALabelWithAFontNameFollowsTheLanguagesFont")
end

-- Lays the label out, draws it onto a mid gray canvas of its size and returns the pixels
---@param label Label
---@return love.ImageData
local function drawnOnGray(label)
  label:layOut()
  local canvas = love.graphics.newCanvas(label.layoutRect.width, label.layoutRect.height, {dpiscale = 1})
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(BACKGROUND_GRAY, BACKGROUND_GRAY, BACKGROUND_GRAY, 1)
  label:draw()
  love.graphics.pop()
  return GraphicsUtil.readbackTexture(canvas)
end

-- Returns the least and the most any of the pixels has of the channel
---@param pixels love.ImageData
---@param channel integer 1 for red, 2 for green, 3 for blue
---@return number least
---@return number most
local function channelRange(pixels, channel)
  local least, most = 1, 0
  for y = 0, pixels:getHeight() - 1 do
    for x = 0, pixels:getWidth() - 1 do
      local value = select(channel, pixels:getPixel(x, y))
      least, most = math.min(least, value), math.max(most, value)
    end
  end
  return least, most
end

-- Asserts the pixels have text written in pure red on the gray background
---@param pixels love.ImageData
local function assertTextIsRed(pixels)
  local _, mostRed = channelRange(pixels, 1)
  local leastGreen = channelRange(pixels, 2)
  assert(mostRed > 0.9 and leastGreen < 0.1,
         "the text should be written in red, the reddest pixel has red " .. mostRed .. " and the least green is " .. leastGreen)
end

-- Draws the label onto a mid gray canvas while the current text colors are a theme's whose dimmed text is pure red, then
-- makes the current theme's colors current again
---@param label Label
---@return love.ImageData
local function drawnOnGrayWithDimmedRed(label)
  local redTheme = Theme("themes/LabelTestTheme", "LabelTestTheme")
  redTheme.textColors = {[Theme.TEXT_COLOR_NAMES.DIMMED] = {1, 0, 0}}
  redTheme:applyTextColors()
  local pixels = drawnOnGray(label)
  GAME.theme:applyTextColors()
  return pixels
end

-- Red text drawn once only reddens a gray background; a black shadow under it would leave pixels beside the text with
-- less red than the background
local function testALabelsTextIsDrawnOnceInItsTextColor()
  local pixels = drawnOnGrayWithDimmedRed(Label.createDimmed({text = "Hi", translate = false, fontSize = 18}))

  assertTextIsRed(pixels)
  local leastRed = channelRange(pixels, 1)
  assert(leastRed > BACKGROUND_GRAY - 0.01, "no pixel should have less red than the background, the least is " .. leastRed)
  logger.trace("passed test testALabelsTextIsDrawnOnceInItsTextColor")
end

-- Returns a label of text far too long for its 40 wide parent, laid out in it
---@param shrinksToFit boolean? whether the label shrinks its text to fit
---@return Label label
---@return UiElement parent
local function layOutInANarrowParent(shrinksToFit)
  local label = Label.createDimmed({text = "A line far too long for its parent", translate = false, fontSize = 18,
                                    shrinksToFit = shrinksToFit})
  local parent = UIElement({})
  parent:setLayoutRule("sizing", Layout.fixedSize(40, 30))
  parent:addChild(label)
  parent:layOut()
  return label, parent
end

-- Text that neither wraps nor shrinks is as narrow as it gets at its whole width, so it overflows a parent too narrow for it,
-- which stops a debug build
local function testTextTooWideForItsParentStopsADebugBuild()
  local ok, err = pcall(layOutInANarrowParent)
  assert(not ok and tostring(err):find("Layout overflow", 1, true), "the layout errors, got " .. tostring(err))
  logger.trace("passed test testTextTooWideForItsParentStopsADebugBuild")
end

-- A player's build warns once about a flow its children don't fit, though its text changes on every layout, as a clock's does
local function testAnOverflowWarnsOnceInAReleaseBuildThoughItsTextChanges()
  local warnings = {}
  local originalWarn = logger.warn
  logger.warn = function(message)
    warnings[#warnings + 1] = message
  end
  local ok, err = pcall(ReleaseBuild.run, function()
    local label, parent = layOutInANarrowParent()
    for second = 1, 3 do
      label:setText("A line far too long for its parent at 0:0" .. second)
      parent:layOut()
    end
  end)
  logger.warn = originalWarn
  assert(ok, err)
  assert(#warnings == 1, "the parent warned once, not " .. #warnings .. " times: " .. table.concat(warnings, ", "))
  logger.trace("passed test testAnOverflowWarnsOnceInAReleaseBuildThoughItsTextChanges")
end

-- Shrinking text too wide for its label even at the smallest size is cut at its end, nothing drawn past the label's edge
local function testCutTextIsDrawnOnlyInsideItsLabel()
  local label, parent = layOutInANarrowParent(true)
  assert(label.layoutRect.width == 40 and label.isCut, "the label takes its parent's 40 and is cut, got "
         .. label.layoutRect.width)
  local redTheme = Theme("themes/LabelTestTheme", "LabelTestTheme")
  redTheme.textColors = {[Theme.TEXT_COLOR_NAMES.DIMMED] = {1, 0, 0}}
  redTheme:applyTextColors()
  local canvas = love.graphics.newCanvas(120, 30, {dpiscale = 1})
  love.graphics.push("all")
  love.graphics.setCanvas({canvas, stencil = true})
  love.graphics.clear(BACKGROUND_GRAY, BACKGROUND_GRAY, BACKGROUND_GRAY, 1)
  parent:draw()
  love.graphics.pop()
  GAME.theme:applyTextColors()
  local pixels = GraphicsUtil.readbackTexture(canvas)
  local mostRedPast = 0
  for y = 0, 29 do
    for x = 42, 119 do
      mostRedPast = math.max(mostRedPast, (pixels:getPixel(x, y)))
    end
  end
  assert(mostRedPast < BACKGROUND_GRAY + 0.01, "nothing is drawn past the parent's edge, the reddest pixel there has " .. mostRedPast)
  logger.trace("passed test testCutTextIsDrawnOnlyInsideItsLabel")
end

local function testALabelWithoutATextColorNameErrors()
  local ok, err = pcall(function()
    UncheckedLabel({text = "Hi", translate = false}, Theme.FONT_NAMES.BODY)
  end)

  assert(not ok and tostring(err):find("textColorName", 1, true),
         "a label without a textColorName should be refused, got: " .. tostring(err))
  logger.trace("passed test testALabelWithoutATextColorNameErrors")
end

local function testABodyLabelIsInTheNormalTextColorAndADimmedOneInTheDimmedColor()
  local body = Label.createBody({text = "Hi", translate = false})
  local dimmed = Label.createDimmed({text = "Hi", translate = false})

  assert(body.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), "a body label should be in the normal text color")
  assert(dimmed.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.DIMMED), "a dimmed label should be in the dimmed text color")
  logger.trace("passed test testABodyLabelIsInTheNormalTextColorAndADimmedOneInTheDimmedColor")
end

local function testSettingALabelsTextColorNameWritesItInThatColor()
  local label = Label.createBody({text = "Hi", translate = false})

  label:setTextColorName(Theme.TEXT_COLOR_NAMES.HIGHLIGHTED)

  assert(label.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.HIGHLIGHTED), "the label should be in the highlighted color")
  logger.trace("passed test testSettingALabelsTextColorNameWritesItInThatColor")
end

-- A menu sets a label's text each frame, so setting the text it already shows, without replacements, makes it no new text
local function testSettingTheTextALabelShowsKeepsItsText()
  local label = Label.createBody({text = "back"})
  local drawable = label.drawable

  label:setText("back")

  assert(label.drawable == drawable, "setting the text the label shows should keep its text")
  logger.trace("passed test testSettingTheTextALabelShowsKeepsItsText")
end

-- A label holds the theme's table of its text color, so it is drawn in the color of the theme that becomes current
local function testALabelIsDrawnInTheTextColorOfTheThemeThatBecomesCurrent()
  local label = Label.createDimmed({text = "Hi", translate = false, fontSize = 18})

  local pixels = drawnOnGrayWithDimmedRed(label)

  assertTextIsRed(pixels)
  logger.trace("passed test testALabelIsDrawnInTheTextColorOfTheThemeThatBecomesCurrent")
end

-- Returns a label of the text at 20 that shrinks to fit its width
---@param text string
---@param layoutRules LayoutRules?
---@return Label
local function fittingLabel(text, layoutRules)
  return Label({text = text, translate = false, fontSize = 20, shrinksToFit = true, layoutRules = layoutRules},
               Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
end

-- Returns the width of the text in the theme's strong font at the size
---@param text string
---@param size integer
---@return number
local function strongTextWidth(text, size)
  return GAME.theme:getFont(Theme.FONT_NAMES.STRONG, size):getWidth(text)
end

-- Returns the largest size from a fitting label's 20 down to the smallest that the text is no wider than the limit at
---@param text string
---@param limit number
---@return integer
local function largestSizeFitting(text, limit)
  local size = 20
  while size > Label.SMALLEST_FONT_SIZE and strongTextWidth(text, size) > limit do
    size = size - 1
  end
  return size
end

local function testATooWideLabelShrinksItsTextToFit()
  local limit = LayoutSolver.toEvenPointsUp(strongTextWidth("Hello there", 12))
  local label = fittingLabel("Hello there", {sizing = {horizontal = Layout.fit(nil, limit)}})
  label:layOut()
  local size = largestSizeFitting("Hello there", limit)
  assert(size < 20, "the text should be too wide for the limit at 20")
  assert(label.shownFontSize == size and label.shownText == "Hello there",
         "the text shrinks to " .. size .. ", got " .. label.shownFontSize .. " " .. label.shownText)
  local expectedWidth = LayoutSolver.toEvenPointsUp(strongTextWidth("Hello there", size))
  assert(label.layoutRect.width == expectedWidth, "the label is as wide as its shrunk text, got " .. label.layoutRect.width)
  logger.trace("passed test testATooWideLabelShrinksItsTextToFit")
end

local function testAShrinkingLabelShrinksPastHalfItsSize()
  local label = fittingLabel("Hello there", {sizing = {horizontal = Layout.fit(nil, strongTextWidth("Hello there", 9))}})
  label:layOut()
  assert(label.shownFontSize == 9 and label.shownText == "Hello there" and not label.isCut,
         "the whole text shrinks to 9, got " .. label.shownFontSize .. " " .. label.shownText)
  logger.trace("passed test testAShrinkingLabelShrinksPastHalfItsSize")
end

local function testALabelTooWideAtTheSmallestSizeIsCutAtItsEnd()
  assert(strongTextWidth("Hello there", Label.SMALLEST_FONT_SIZE) > 20, "the text should be wider than 20 at the smallest size")
  local label = fittingLabel("Hello there", {sizing = {horizontal = Layout.fit(nil, 20)}})
  label:layOut()
  assert(label.shownFontSize == Label.SMALLEST_FONT_SIZE and label.shownText == "Hello there" and label.isCut,
         "the text stays whole at the smallest size, cut at the label's end, got " .. label.shownFontSize .. " "
         .. label.shownText)
  logger.trace("passed test testALabelTooWideAtTheSmallestSizeIsCutAtItsEnd")
end

local function testAShrinkingLabelWiderThanItsTextCentersItWhenAskedTo()
  local label = fittingLabel("Hi", {sizing = {horizontal = Layout.fixed(200)}})
  label.textAlign = "center"
  label:layOut()
  local textWidth = strongTextWidth("Hi", 20)
  assert(label:getTextX() == label.paddingLeft + (200 - label.paddingLeft - label.paddingRight - textWidth) / 2,
         "the text is centered in the label, at " .. label:getTextX())
  label.textAlign = "left"
  assert(label:getTextX() == label.paddingLeft, "left aligned text starts at the padding, at " .. label:getTextX())
  logger.trace("passed test testAShrinkingLabelWiderThanItsTextCentersItWhenAskedTo")
end

local function testAWiderLimitGivesALabelItsTextBack()
  local label = fittingLabel("Hello there", {sizing = {horizontal = Layout.fit(nil, 40)}})
  label:layOut()
  label:setLayoutRule("sizing", {horizontal = Layout.fit(nil, 200)})
  label:layOut()
  assert(label.shownFontSize == 20 and label.shownText == "Hello there",
         "the text is whole at 20, got " .. label.shownFontSize .. " " .. label.shownText)
  logger.trace("passed test testAWiderLimitGivesALabelItsTextBack")
end

local function testAFittingLabelIsAsWideAsItsTextAtTheSizeItFitsItsMaximumAt()
  local limit = LayoutSolver.toEvenPointsUp(strongTextWidth("Hello there", 12)) + 2
  local label = fittingLabel("Hello there", {sizing = {horizontal = Layout.fit(nil, limit)}})
  label:layOut()
  local size = largestSizeFitting("Hello there", limit)
  local textWidth = strongTextWidth("Hello there", size)
  assert(label:measureContentWidth() == textWidth, "the label measures its text at " .. size .. ", got " .. label:measureContentWidth())
  assert(label.layoutRect.width == LayoutSolver.toEvenPointsUp(textWidth) and label.shownFontSize == size,
         "the label is as wide as the text it draws, got " .. label.layoutRect.width .. " at " .. label.shownFontSize)
  logger.trace("passed test testAFittingLabelIsAsWideAsItsTextAtTheSizeItFitsItsMaximumAt")
end

-- A fitting label a row grows into is shrunk by the layout to the width the row leaves it, as narrow as
-- Label.SHRINKING_TEXT_SMALLEST_WIDTH
local function testAFittingLabelShrinksToTheWidthItsParentLeavesIt()
  local root = UIElement({layoutRules = {sizing = Layout.fixedSize(70, 40)}})
  local label = fittingLabel("Hello there")
  root:addChild(label)
  root:layOut()
  local _, smallest = label:measureContentWidth()
  assert(smallest == Label.SHRINKING_TEXT_SMALLEST_WIDTH, "the label can shrink to " .. Label.SHRINKING_TEXT_SMALLEST_WIDTH
         .. ", got " .. smallest)
  local size = largestSizeFitting("Hello there", 70)
  assert(label.layoutRect.width == 70 and label.shownFontSize == size,
         "the label takes its parent's width and shrinks its text to " .. size .. " to fit it, got " .. label.layoutRect.width
         .. " at " .. label.shownFontSize)
  logger.trace("passed test testAFittingLabelShrinksToTheWidthItsParentLeavesIt")
end

-- Returns the width of the text's widest character in the theme's strong font at 20, the narrowest wrapping text gets
---@param text string
---@return number
local function getWidestCharacterWidth(text)
  local widest = 0
  for _, codepoint in utf8.codes(text) do
    widest = math.max(widest, strongTextWidth(utf8.char(codepoint), 20))
  end
  return widest
end

-- Returns a laid out label in the strong font at 20 wrapping at 100, in a parent of the width, 200 if not given
---@param text string
---@param breaksAfter string?
---@param parentWidth number?
---@return Label
local function wrappingLabel(text, breaksAfter, parentWidth)
  local root = UIElement({layoutRules = {sizing = Layout.fixedSize(parentWidth or 200, 100)}})
  local label = Label({text = text, translate = false, fontSize = 20, wrapWidth = 100, breaksAfter = breaksAfter},
                      Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  root:addChild(label)
  root:layOut()
  return label
end

local function testAWrappingLabelWithAWrapWidthIsAsWideAsItsWidestLineThere()
  local label = wrappingLabel("aaaa bbbb cccc dddd")
  local natural, smallest = label:measureContentWidth()
  local widestLine = GAME.theme:getFont(Theme.FONT_NAMES.STRONG, 20):getWrap("aaaa bbbb cccc dddd", 100)
  assert(natural == widestLine and smallest == getWidestCharacterWidth("abcd"),
         "the label measures its widest line at its wrap width and its widest character, got " .. natural .. ", " .. smallest)
  assert(label.layoutRect.width == LayoutSolver.toEvenPointsUp(widestLine), "the label is as wide as its widest line, got "
         .. label.layoutRect.width)
  logger.trace("passed test testAWrappingLabelWithAWrapWidthIsAsWideAsItsWidestLineThere")
end

-- A word wider than the label has no space to break at, so its line breaks at the character that fits
local function testAWrappingLabelBreaksAWordTooWideForItAtTheCharacterThatFits()
  local label = wrappingLabel("aaaaaaaaaaaa", nil, 40)
  local _, smallest = label:measureContentWidth()
  assert(smallest == getWidestCharacterWidth("a"), "the label wraps as narrow as its widest character, got " .. smallest)
  assert(label.layoutRect.width == 40 and label.lineCount > 1, "the word breaks onto more lines in the parent's 40, got "
         .. label.lineCount .. " lines " .. label.layoutRect.width .. " wide")
  logger.trace("passed test testAWrappingLabelBreaksAWordTooWideForItAtTheCharacterThatFits")
end

-- A path has no spaces to break at, so a label may also break after the characters it is given, such as the path's slashes,
-- each line ending after one of them and the label as narrow as the widest part between them
local function testAWrappingLabelAlsoBreaksAfterTheCharactersItIsGiven()
  local label = wrappingLabel("/aaaa/bbbb/cc", "/")
  local natural, smallest = label:measureContentWidth()
  local brokenText = label:breakShownText(label.layoutRect.width - label.paddingLeft - label.paddingRight)
  assert(brokenText == "/aaaa/\nbbbb/cc", "the lines break after a slash, got " .. brokenText)
  local widestLine = GAME.theme:getFont(Theme.FONT_NAMES.STRONG, 20):getWrap("/aaaa/\nbbbb/cc", 100)
  assert(natural == widestLine and smallest == getWidestCharacterWidth("/abc"), "the label measures its widest line at its wrap width, "
         .. widestLine .. ", and its widest character, got " .. natural .. ", " .. smallest)
  local twoLines = LayoutSolver.toEvenPointsUp(2 * GAME.theme:getFont(Theme.FONT_NAMES.STRONG, 20):getHeight())
  assert(label.layoutRect.height == twoLines, "the label is two lines high, got " .. label.layoutRect.height)
  logger.trace("passed test testAWrappingLabelAlsoBreaksAfterTheCharactersItIsGiven")
end

-- LÖVE builds before 2026-06-21 return a text's width cut to a whole number while they wrap at its exact width, and their exact
-- width can be a float error above the even width the layout gives the label. Either would wrap the text's last letter or word.
local function testAWrappingLabelWithRoomIsWideEnoughForItsTextAtEveryCanvasScale()
  local dpiScale = GraphicsUtil.fontDpiScale
  local wrapped = {}
  for _, scale in ipairs({1, 1.5, 2, 2.5, 3}) do
    GraphicsUtil.setFontDpiScale(scale)
    for _, key in ipairs({"pause", "leave", "lb_login", "menu_debug_only", "input_reset_to_default", "challenge_best_continues"}) do
      for _, fontSize in ipairs({12, 22}) do
        local root = UIElement({layoutRules = {sizing = Layout.fixedSize(600, 100)}})
        local label = Label.createBody({text = key, fontSize = fontSize, wraps = true})
        root:addChild(label)
        root:layOut()
        if label.lineCount > 1 then
          wrapped[#wrapped + 1] = label.shownText .. " in " .. fontSize .. " at " .. scale
        end
      end
    end
  end
  GraphicsUtil.setFontDpiScale(dpiScale)
  assert(#wrapped == 0, "text with room for it should stay on one line, wrapped: " .. table.concat(wrapped, ", "))
  logger.trace("passed test testAWrappingLabelWithRoomIsWideEnoughForItsTextAtEveryCanvasScale")
end

-- A line a fraction of a point too wide would wrap again in the middle of a word
local function testALabelBreakingAfterCharactersOnlyFillsLinesThatFit()
  local dpiScale = GraphicsUtil.fontDpiScale
  GraphicsUtil.setFontDpiScale(1.5)
  local font = GAME.theme:getFont(Theme.FONT_NAMES.STRONG, 20)
  local wrappedAgain = {}
  for length = 1, 12 do
    local path = string.rep("a", length) .. "/" .. string.rep("b", length) .. "/"
    local width = math.floor((font:getWrap(path, math.huge)))
    local label = Label({text = path, translate = false, fontSize = 20, wrapWidth = width, breaksAfter = "/"},
                        Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
    local _, breaks = label:breakShownText(width):gsub("\n", "")
    if label.lineCount ~= breaks + 1 then
      wrappedAgain[#wrappedAgain + 1] = path
    end
  end
  GraphicsUtil.setFontDpiScale(dpiScale)
  assert(#wrappedAgain == 0, "lines should only break after a slash, broken elsewhere: " .. table.concat(wrappedAgain, ", "))
  logger.trace("passed test testALabelBreakingAfterCharactersOnlyFillsLinesThatFit")
end

testALabelWithAFontNameIsWrittenInThatFontOfTheTheme()
testALabelIsALineOfItsFontHighForEachLineAtTwiceTheScale()
testBodyAndDimmedLabelsAreWrittenInTheBodyFontOfTheTheme()
testALabelWithAFontNameFollowsTheLanguagesFont()
testALabelWithoutAFontNameErrors()
testALabelWithoutATextColorNameErrors()
testABodyLabelIsInTheNormalTextColorAndADimmedOneInTheDimmedColor()
testSettingALabelsTextColorNameWritesItInThatColor()
testSettingTheTextALabelShowsKeepsItsText()
testATooWideLabelShrinksItsTextToFit()
testAShrinkingLabelShrinksPastHalfItsSize()
testALabelTooWideAtTheSmallestSizeIsCutAtItsEnd()
testAWiderLimitGivesALabelItsTextBack()
testAShrinkingLabelWiderThanItsTextCentersItWhenAskedTo()
testAFittingLabelIsAsWideAsItsTextAtTheSizeItFitsItsMaximumAt()
testAFittingLabelShrinksToTheWidthItsParentLeavesIt()
testAWrappingLabelWithAWrapWidthIsAsWideAsItsWidestLineThere()
testAWrappingLabelBreaksAWordTooWideForItAtTheCharacterThatFits()
testAWrappingLabelAlsoBreaksAfterTheCharactersItIsGiven()
testAWrappingLabelWithRoomIsWideEnoughForItsTextAtEveryCanvasScale()
testALabelBreakingAfterCharactersOnlyFillsLinesThatFit()
-- a label needs a window to draw on
if love.graphics.isActive() then
  testALabelsTextIsDrawnOnceInItsTextColor()
  testALabelIsDrawnInTheTextColorOfTheThemeThatBecomesCurrent()
  testCutTextIsDrawnOnlyInsideItsLabel()
end
testTextTooWideForItsParentStopsADebugBuild()
testAnOverflowWarnsOnceInAReleaseBuildThoughItsTextChanges()
