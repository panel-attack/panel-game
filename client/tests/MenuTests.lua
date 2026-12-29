local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local touchHandler = require("client.src.ui.touchHandler")
local TestUtils = require("common.tests.TestUtils")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local inputManager = require("client.src.inputManager")
local consts = require("common.engine.consts")

local assertEqual = TestUtils.assertEqual

-- Returns a button row of the list's width and one whose title widens it past that
local function itemsOfDifferentWidths()
  return {
    ui.ButtonMenuItem({title = "narrow", translate = false, onClick = function() end}),
    ui.ButtonMenuItem({title = "A title far too long to fit in a row the width of the list", translate = false, onClick = function() end}),
  }
end

local function aMenuStretchesEveryItemToTheWidest()
  local menu = ui.Menu({menuItems = itemsOfDifferentWidths()})
  menu:layOut()

  local wideWidth = menu.menuItems[2].layoutRect.width
  assert(wideWidth > ui.MenuItem.WIDTH, "the wide item is " .. wideWidth .. " wide")
  for _, menuItem in ipairs(menu.menuItems) do
    local width = menuItem.layoutRect.width
    assert(width == wideWidth, "an item is " .. width .. " wide, the widest " .. wideWidth)
  end
end

local function aStretchedButtonRowKeepsItsTitleAtItsLeft()
  local menu = ui.Menu({menuItems = itemsOfDifferentWidths()})
  menu:layOut()

  local narrowItem = menu.menuItems[1]
  local titleX = narrowItem.title:getPositionRelativeToElement(narrowItem)
  assert(titleX == 20, "the title is " .. titleX .. " from the row's left")
end

-- Returns whether the item is wholly inside the menu where the menu is scrolled to
---@param menu Menu
---@param item MenuItem
---@return boolean
local function isWhollyInView(menu, item)
  local top = item.layoutRect.y + menu.scrollY
  return top >= 0 and top + item.layoutRect.height <= menu.layoutRect.height
end

local function aMenuThatFitsItemsOfFractionalHeightsMarksNoneCut()
  local menuItems = {}
  for i = 1, 3 do
    -- before rounding, the items end at 14.6, 37.2 and 59.8, none on an even point
    menuItems[i] = ui.MenuItem({layoutRules = {sizing = Layout.fixedSize(44, 14.6)}})
  end
  local menu = ui.Menu({menuItems = menuItems})
  menu:layOut()

  local last = menuItems[3].layoutRect
  local height = menu.layoutRect.height
  assert(last.y + last.height == height, "the last item ends at " .. last.y + last.height .. " of the menu's " .. height)
  assert(not menu:hasContentPast("top") and not menu:hasContentPast("bottom"), "the menu marks items cut off")
end

-- Returns a laid out menu 50 high of count items 24 high, so no more than two of them fit
---@param count integer
---@return Menu
local function scrollingMenu(count)
  local menuItems = {}
  for i = 1, count do
    menuItems[i] = ui.MenuItem({layoutRules = {sizing = Layout.fixedSize(44, 24)}})
  end
  local menu = ui.Menu({menuItems = menuItems, layoutRules = {sizing = {vertical = Layout.fixed(50)}}})
  menu:layOut()
  return menu
end

-- A menu as tall as its items, in something shorter than them, shrinks to it and scrolls the items
local function aMenuInSomethingShorterThanItsItemsScrollsThem()
  local menuItems = {}
  for i = 1, 5 do
    menuItems[i] = ui.MenuItem({layoutRules = {sizing = Layout.fixedSize(44, 24)}})
  end
  local menu = ui.Menu({menuItems = menuItems})
  local holder = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(100, 50)}})
  holder:addChild(menu)
  holder:layOut()

  assertEqual(menu.layoutRect.height, 50, "The menu's height, its holder's")
  assert(menu:hasContentPast("bottom"), "items are cut off below")
end

local function selectingAnItemBelowScrollsToItWithoutALayout()
  local menu = scrollingMenu(5)
  menu:setSelectedIndex(4)

  assert(not menu.layoutDirty, "selecting an item should leave the layout as it is")
  assert(isWhollyInView(menu, menu.menuItems[4]), "the menu should show the selected item")
  assert(menu:hasContentPast("top"), "items are cut off above")
end

local function aMenuScrollsNoFurtherThanItsLastItem()
  local menu = scrollingMenu(5)
  menu:scrollBy(0, -1000)

  local _, maxY = menu:getMaxScroll()
  assert(maxY > 0 and menu.scrollY == -maxY, "scrolled to " .. menu.scrollY .. " of " .. maxY)
  local last = menu.menuItems[5].layoutRect
  assertEqual(last.y + last.height + menu.scrollY, menu.layoutRect.height, "The last item's bottom in the menu")
  assert(not menu:hasContentPast("bottom"), "nothing should continue past the bottom")
end

local function aWheelStepOverAMenuSelectsTheNextItemAndStopsAtTheEnds()
  local menu = scrollingMenu(5)
  menu:setLayoutRule("floating", Layout.floatAt("leftTop", 500, 500))
  GAME.uiRoot:addChild(menu)
  GAME.uiRoot:layOut()
  touchHandler:scroll(510, 510, 0, -1)
  local selectedAfterOneStepDown = menu.selectedIndex
  local secondItemIsShown = isWhollyInView(menu, menu.menuItems[2])
  for _ = 1, 3 do
    touchHandler:scroll(510, 510, 0, 1)
  end
  local selectedAfterStepsUp = menu.selectedIndex
  for _ = 1, 9 do
    touchHandler:scroll(510, 510, 0, -1)
  end
  menu:detach()

  assert(selectedAfterOneStepDown == 2, "one step down selected item " .. selectedAfterOneStepDown)
  assert(secondItemIsShown, "the item one step down selected should be in view")
  assert(selectedAfterStepsUp == 1, "steps up past the first item selected item " .. selectedAfterStepsUp)
  assert(menu.selectedIndex == 5, "steps down past the last item selected item " .. menu.selectedIndex)
  assert(isWhollyInView(menu, menu.menuItems[5]), "the last item should be in view once it is selected")
end

local function onlyTheSelectedItemIsInTheSelectedDrawState()
  local menu = ui.Menu({menuItems = itemsOfDifferentWidths()})

  menu:setSelectedIndex(2)

  for index, menuItem in ipairs(menu.menuItems) do
    local expected = index == 2 and "selected" or "default"
    local drawState = menuItem:getCurrentDrawState()
    assert(drawState == expected, "item " .. index .. " is in the draw state " .. drawState)
  end
end

-- Offers the menu a press of the any-player source and returns whether the menu used it
---@param menu Menu
---@param press UIKeyPress
---@return boolean
local function pressIn(menu, press)
  local everyDevice = inputManager.everyDevice
  local isDown = everyDevice.isDown[press.keyName]
  everyDevice.isDown[press.keyName] = 1
  local used = menu:handlePress(InputSource.anyPlayer, 0)
  everyDevice.isDown[press.keyName] = isDown
  return used
end

-- A menu that doesn't wrap around leaves up on its first item and down on its last to the elements that focused it
local function aMenuThatDoesNotWrapAroundPassesOnUpFromItsFirstItemAndDownFromItsLast()
  local menu = ui.Menu({menuItems = itemsOfDifferentWidths(), wrapsAround = false})

  assert(not pressIn(menu, UIKeyPress.UP), "the menu used up on its first item")
  assert(menu.selectedIndex == 1, "up from the first item selected item " .. menu.selectedIndex)
  assert(pressIn(menu, UIKeyPress.DOWN) and menu.selectedIndex == 2, "down from the first item selects the second")
  assert(not pressIn(menu, UIKeyPress.DOWN), "the menu used down on its last item")
  assert(menu.selectedIndex == 2, "down from the last item selected item " .. menu.selectedIndex)
end

local function aMenuWrapsAroundFromItsFirstItemToItsLast()
  local menu = ui.Menu({menuItems = itemsOfDifferentWidths()})

  assert(pressIn(menu, UIKeyPress.UP) and menu.selectedIndex == 2, "up from the first item selects the last")
end

-- A touch on an item selects it, as a select would before running it
local function aTouchOnAnItemSelectsIt()
  local menu = ui.Menu({menuItems = itemsOfDifferentWidths(), layoutRules = {floating = Layout.floatAt("leftTop", 0, 0)}})
  GAME.uiRoot:addChild(menu)
  local ok, err = pcall(function()
    GAME.uiRoot:layOut()
    local x, y = menu.menuItems[2]:getScreenPos()
    touchHandler:touch(x + 1, y + 1)
    assert(menu.selectedIndex == 2, "the touched item isn't selected, item " .. menu.selectedIndex .. " is")
  end)
  touchHandler:release(-1, -1)
  menu:detach()
  if not ok then
    error(err, 0)
  end
end

local function aMenuUpdatesItsItems()
  local menu = ui.Menu({menuItems = itemsOfDifferentWidths()})
  local updatedSeconds = 0
  local secondItem = menu.menuItems[2]
  function secondItem:updateSelf(dt)
    updatedSeconds = updatedSeconds + dt
  end

  menu:update(0.5)

  assert(updatedSeconds == 0.5, "the menu's second item was updated by " .. updatedSeconds .. " seconds of 0.5")
end

local function aMenuGivenAHeightAfterItIsMadeScrollsToAnItemBelow()
  local menuItems = {}
  for i = 1, 5 do
    menuItems[i] = ui.MenuItem({layoutRules = {sizing = Layout.fixedSize(44, 24)}})
  end
  local menu = ui.Menu({menuItems = menuItems})
  menu:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.fixed(50)})
  menu:layOut()

  menu:setSelectedIndex(5)
  menu:layOut()

  assert(menu.scrollY < 0, "the menu stayed scrolled to " .. menu.scrollY)
  assert(isWhollyInView(menu, menuItems[5]), "the selected last item is cut off")
end

-- A scroll that stops part way down an item, as a touch dragging the menu leaves it, stays there, the item cut off by the
-- menu's top still shown
local function aScrollCanStopPartWayDownAnItem()
  local menu = scrollingMenu(5)
  local secondTop = menu.menuItems[2].layoutRect.y

  menu:setScroll(0, -(secondTop + 6))

  assertEqual(menu.scrollY, -(secondTop + 6), "The scroll a little past the second item's top")
  assert(menu.menuItems[2].isVisible, "the item cut off by the top should still be drawn")
end

-- A touch on an item the menu's bottom cuts off selects it and scrolls it wholly into view
local function aTouchOnACutOffItemScrollsItIntoView()
  local menuItems = {}
  for i = 1, 5 do
    menuItems[i] = ui.ButtonMenuItem({title = "item " .. i, translate = false, onClick = function() end})
    menuItems[i]:setLayoutRule("sizing", Layout.fixedSize(200, 48))
  end
  local menu = ui.Menu({menuItems = menuItems, layoutRules = {sizing = {vertical = Layout.fixed(100)}, floating = Layout.floatAt("leftTop", 0, 0)}})
  GAME.uiRoot:addChild(menu)
  local ok, err = pcall(function()
    GAME.uiRoot:layOut()
    local cutItem = menu.menuItems[2]
    assert(not isWhollyInView(menu, cutItem), "the second item should start cut off")
    local x, y = cutItem:getScreenPos()
    touchHandler:touch(x + 1, y + 1)
    assertEqual(menu.selectedIndex, 2, "The selected item")
    assert(isWhollyInView(menu, cutItem), "the touched item should be scrolled wholly into view")
  end)
  touchHandler:release(-1, -1)
  menu:detach()
  if not ok then
    error(err, 0)
  end
end

-- An element put above an item, such as a section heading, is skipped by the selection and scrolled into view with its item
local function anElementAboveAnItemScrollsIntoViewWithIt()
  local menu = scrollingMenu(5)
  local heading = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(44, 10)}})
  menu:addElementAbove(heading, menu.menuItems[4])
  menu:layOut()
  menu:setSelectedIndex(5)
  menu:setSelectedIndex(4)

  local headingTop = heading.layoutRect.y + menu.scrollY
  assert(headingTop > 0, "the heading should be in view below the top edge, clear of the scroll cue, not at " .. headingTop)
  assertEqual(menu.selectedIndex, 4, "The selected item")
  assert(pressIn(menu, UIKeyPress.UP) and menu.selectedIndex == 3, "up from the item under the heading should select the one above it")
end

local function aMenuUpdatesAnItemItScrollsIntoViewBeforeItIsDrawn()
  local menuItems = {}
  for i = 1, 5 do
    menuItems[i] = ui.ButtonMenuItem({title = "item " .. i, translate = false, onClick = function() end})
    menuItems[i]:setLayoutRule("sizing", Layout.fixedSize(200, 48))
  end
  local menu = ui.Menu({menuItems = menuItems, layoutRules = {sizing = {vertical = Layout.fixed(100)}}})
  menu:layOut()
  menu:update(0)

  menu:setSelectedIndex(5)
  menu:layOut()

  local ok, err = pcall(menu.draw, menu)
  assert(ok, "drawing the menu scrolled to its last item failed: " .. tostring(err))
end

local function anItemKeptByNewItemsIsSelectedOnlyIfItIsTheSelectedOne()
  local items = itemsOfDifferentWidths()
  local kept = ui.ButtonMenuItem({title = "kept", translate = false, onClick = function() end})
  local menu = ui.Menu({menuItems = {items[1], items[2], kept}})
  menu:setSelectedIndex(3)

  menu:setMenuItems({items[1], kept})

  assert(not kept.isSelected, "the kept item is still drawn selected after the menu selected its first item")
  assert(items[1].isSelected, "the first item isn't selected")
end

local function aMenuGivenAGapSpacesItsItemsByIt()
  local menu = ui.Menu({menuItems = itemsOfDifferentWidths(), layoutRules = {childGap = 6}})
  menu:layOut()

  local first, second = menu.menuItems[1].layoutRect, menu.menuItems[2].layoutRect
  assert(second.y - (first.y + first.height) == 6, "the items are " .. second.y - (first.y + first.height) .. " apart")
end

-- Returns the screen top of the first row and the screen bottom of the last of a menu of three rows as high as the canvas,
-- with the vertical alignment given
---@param alignment LayoutChildAlignment
---@return number top
---@return number bottom
local function rowsOfAMenuAligned(alignment)
  local screen = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)}})
  local items = {}
  for i = 1, 3 do
    items[i] = ui.ButtonMenuItem({title = "row " .. i, translate = false, onClick = function() end})
  end
  local menu = ui.Menu({menuItems = items, layoutRules = {sizing = {vertical = Layout.GROW}, childAlignment = alignment}})
  screen:addChild(menu)
  screen:layOut()
  local _, top = menu.menuItems[1]:getScreenPos()
  local _, lastY = menu.menuItems[3]:getScreenPos()
  return top, lastY + menu.menuItems[3].layoutRect.height
end

local function aMenuPlacesItsRowsByItsVerticalAlignment()
  local top = rowsOfAMenuAligned({y = "top"})
  assertEqual(top, 0, "The first row's top in a menu aligned to its top")
  local centeredTop, centeredBottom = rowsOfAMenuAligned(Layout.CENTER_VERTICALLY)
  assert(math.abs(centeredTop - (consts.CANVAS_HEIGHT - centeredBottom)) <= 2,
         "the rows of a menu aligned to its center are centered once, spanning " .. centeredTop .. " to " .. centeredBottom)
end

aMenuPlacesItsRowsByItsVerticalAlignment()
aMenuThatDoesNotWrapAroundPassesOnUpFromItsFirstItemAndDownFromItsLast()
aMenuWrapsAroundFromItsFirstItemToItsLast()
aTouchOnAnItemSelectsIt()
onlyTheSelectedItemIsInTheSelectedDrawState()
aMenuGivenAGapSpacesItsItemsByIt()
anItemKeptByNewItemsIsSelectedOnlyIfItIsTheSelectedOne()
aMenuGivenAHeightAfterItIsMadeScrollsToAnItemBelow()
aScrollCanStopPartWayDownAnItem()
aTouchOnACutOffItemScrollsItIntoView()
anElementAboveAnItemScrollsIntoViewWithIt()
aMenuUpdatesAnItemItScrollsIntoViewBeforeItIsDrawn()
aMenuUpdatesItsItems()
aWheelStepOverAMenuSelectsTheNextItemAndStopsAtTheEnds()
selectingAnItemBelowScrollsToItWithoutALayout()
aMenuScrollsNoFurtherThanItsLastItem()
aMenuInSomethingShorterThanItsItemsScrollsThem()
aMenuStretchesEveryItemToTheWidest()
aStretchedButtonRowKeepsItsTitleAtItsLeft()
aMenuThatFitsItemsOfFractionalHeightsMarksNoneCut()
