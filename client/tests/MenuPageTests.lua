local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local InputSource = require("client.src.input.InputSource")
local touchHandler = require("client.src.ui.touchHandler")
local TestScreen = require("client.tests.TestScreen")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

-- Returns the page made of the options, laid out on a screen of the size
---@param options MenuPageOptions
---@param width number
---@param height number
---@return MenuPage
local function layOutPage(options, width, height)
  local page = ui.MenuPage(options)
  TestScreen.put(page, width, height):layOut()
  return page
end

-- Returns an element as wide as what it is in and the height, standing in for a scene's content
---@param height number
---@return UiElement
local function createContent(height)
  return ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(height)}}})
end

-- A page of a scene's own content shows it in the column 12 under the top bar, both as wide as the column, which is at most
-- 436 wide in the middle of the screen, and has no rows
local function testAPageShowsItsContentUnderTheTopBarInPlaceOfRows()
  local content = createContent(200)
  local page = layOutPage({content = content}, 1280, 720)
  local barX, barY = page.topBar:getScreenPos()
  local contentX, contentY = content:getScreenPos()
  assert(barX == 422 and barY == 14, "the top bar is 14 down in the middle, at " .. barX .. ", " .. barY)
  assertEqual(page.topBar.layoutRect.width, 436, "The top bar's width, the column's")
  assertEqual(contentX, 422, "The content's left, the column's")
  assertEqual(contentY, 14 + 46 + 12, "The content's top, 12 under the top bar")
  assertEqual(content.layoutRect.width, 436, "The content's width, the column's")
  assert(page.menu == nil, "a page of content has no rows")
  logger.trace("passed test testAPageShowsItsContentUnderTheTopBarInPlaceOfRows")
end

-- On a screen narrower than the column, the column is the screen's width less 12 each side
local function testAPagesColumnStays12FromANarrowScreensSides()
  local content = createContent(200)
  local page = layOutPage({content = content}, 390, 844)
  local barX = page.topBar:getScreenPos()
  local contentX = content:getScreenPos()
  assert(barX == 12 and page.topBar.layoutRect.width == 366, "the top bar is 12 from the sides, at " .. barX)
  assert(contentX == 12 and content.layoutRect.width == 366, "the content is 12 from the sides, at " .. contentX)
  logger.trace("passed test testAPagesColumnStays12FromANarrowScreensSides")
end

-- A page whose content needs more room, such as mod management's rows, can have a wider column
local function testAPagesColumnCanBeWider()
  local content = createContent(200)
  local page = layOutPage({content = content, mostWidth = 720}, 1280, 720)
  local barX = page.topBar:getScreenPos()
  local contentX = content:getScreenPos()
  assert(barX == 280 and page.topBar.layoutRect.width == 720, "the top bar is 720 wide in the middle, at " .. barX)
  assert(contentX == 280 and content.layoutRect.width == 720, "the content is 720 wide in the middle, at " .. contentX)
  logger.trace("passed test testAPagesColumnCanBeWider")
end

-- A page's header is 8 under its top bar on a bar across the screen, as the controls screen's configurations are, and the content
-- takes the room from the bar's bottom edge, 16 under the header, to the page's bottom
local function testAPagesHeaderIsOnABarAcrossTheScreenOverItsContent()
  local header = createContent(100)
  local content = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}}})
  local page = layOutPage({header = header, content = content}, 1280, 720)
  local barX, barY = page.head:getScreenPos()
  local headerX, headerY = header:getScreenPos()
  local contentX, contentY = content:getScreenPos()
  assertEqual(page.head.TYPE, "ScreenBar", "The kind of the head")
  assert(barX == 0 and barY == 0 and page.head.layoutRect.width == 1280, "the bar runs across the screen's top")
  assert(headerX == 422 and header.layoutRect.width == 436, "the header is in the column, at " .. headerX)
  assertEqual(headerY, 14 + 46 + 8, "The header's top, 8 under the top bar")
  assertEqual(page.head.layoutRect.height, headerY + 100 + 16, "The bar's height, to 16 under the header")
  assertEqual(contentY, page.head.layoutRect.height, "The content's top, the bar's bottom edge")
  assertEqual(contentY + content.layoutRect.height, 720 - 48, "The content's bottom, the room for the stack's hint bar above the page's")
  assert(contentX == 422 and content.layoutRect.width == 436, "the content is in the column, at " .. contentX)
  logger.trace("passed test testAPagesHeaderIsOnABarAcrossTheScreenOverItsContent")
end

-- The top bar's back arrow does what the page was given for back, and the page offers back while the arrow shows
local function testTheBackArrowDoesWhatThePageWasGivenForBack()
  local backs = 0
  local page = layOutPage({content = createContent(200), onBack = function()
    backs = backs + 1
  end}, 1280, 720)
  assertEqual(#page:getHintActions(), 0, "The actions a page offers without a back arrow")
  page:showPath({"Settings"}, "System info", true)
  assert(page.topBar.backButton.isVisible, "a path below Home shows the back arrow")
  assertEqual(table.concat(page:getHintActions(), ","), "back", "The actions a page of content offers with the arrow")
  page.topBar.backButton:onClick()
  assertEqual(backs, 1, "The times the arrow did what the page was given for back")
  logger.trace("passed test testTheBackArrowDoesWhatThePageWasGivenForBack")
end

-- The focus given to a page of content goes on to the content
local function testAPageHandsItsFocusToItsContent()
  local content = createContent(200)
  local page = layOutPage({content = content}, 1280, 720)
  local root = page:getRoot()
  root:focusChild(page, InputSource.anyPlayer)
  assert(content:hasFocus(InputSource.anyPlayer), "the content has the focus given to the page")
  logger.trace("passed test testAPageHandsItsFocusToItsContent")
end

-- Rows can share a title, as replays of the same two players do, so coming back to the page stays on the row that was selected
-- rather than on the first of its title
local function testRefreshingStaysOnTheSelectedRowOfASharedTitle()
  local rows = {}
  for i = 1, 6 do
    rows[i] = {title = "Esme vs Rattles", translate = false}
  end
  local page = layOutPage({title = "Replays", translate = false, rows = rows}, 1280, 720)
  page.menu:setSelectedIndex(5)

  page:refresh()

  assertEqual(page.menu.selectedIndex, 5, "The row selected after coming back to the page")
  logger.trace("passed test testRefreshingStaysOnTheSelectedRowOfASharedTitle")
end

-- A refresh during a touch on a row waits for it to end, so the touch keeps its row
local function testARefreshWaitsForTheTouchOnTheRows()
  local count = 1
  local page = layOutPage({title = "Replays", translate = false, rows = function()
    return {{title = tostring(count), translate = false, open = function()
    end}}
  end}, 1280, 720)
  local touchedItem = page.menu.menuItems[1]
  touchHandler.touchedElement = touchedItem
  count = 2
  page:refresh()
  page:update(0)
  local itemDuringTouch = page.menu.menuItems[1]
  touchHandler.touchedElement = nil
  page:update(0)

  assert(itemDuringTouch == touchedItem, "the touched row's item stays during the touch")
  assertEqual(page.shownRows[1].title, "2", "The row once the touch ended")
  logger.trace("passed test testARefreshWaitsForTheTouchOnTheRows")
end

logger.info("running MenuPageTests")
testAPageShowsItsContentUnderTheTopBarInPlaceOfRows()
testAPagesColumnStays12FromANarrowScreensSides()
testAPagesColumnCanBeWider()
testAPagesHeaderIsOnABarAcrossTheScreenOverItsContent()
testTheBackArrowDoesWhatThePageWasGivenForBack()
testAPageHandsItsFocusToItsContent()
testRefreshingStaysOnTheSelectedRowOfASharedTitle()
testARefreshWaitsForTheTouchOnTheRows()
