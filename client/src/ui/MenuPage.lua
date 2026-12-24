local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local ScreenBar = require(PATH .. ".ScreenBar")
local TopBar = require(PATH .. ".TopBar")
local Menu = require(PATH .. ".Menu")
local MenuItem = require(PATH .. ".MenuItem")
local ButtonMenuItem = require(PATH .. ".ButtonMenuItem")
local TabsMenuItem = require(PATH .. ".TabsMenuItem")
local MenuButtonGroup = require(PATH .. ".MenuButtonGroup")
local MenuButtonGroupChoice = require(PATH .. ".MenuButtonGroupChoice")
local MenuSectionHeading = require(PATH .. ".MenuSectionHeading")
local Layout = require(PATH .. ".Layout")
local HintBar = require(PATH .. ".HintBar")
local touchHandler = require(PATH .. ".touchHandler")
local UIKeyPress = require("client.src.input.UIKeyPress")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local util = require("common.lib.util")

local COLUMN_MOST_WIDTH = 436
local EDGE_ROOM = 12
local COLUMN_GAP = 12
local ROW_GAP = 8
local ROOM_BELOW_ROWS = 16
local ONE_LINE_ROW_GAP = 4

local TOP_ROOM = 14
local BAR_ROOM_BELOW = 16
local HEAD_PADDING = {left = EDGE_ROOM, right = EDGE_ROOM, top = TOP_ROOM, bottom = 0}
local BAR_PADDING = {left = EDGE_ROOM, right = EDGE_ROOM, top = TOP_ROOM, bottom = BAR_ROOM_BELOW}
local BODY_AREA_PADDING = {left = EDGE_ROOM, right = EDGE_ROOM, top = COLUMN_GAP, bottom = ROOM_BELOW_ROWS}
local UNDER_BAR_PADDING = {left = EDGE_ROOM, right = EDGE_ROOM, top = 0, bottom = 0}
local HEAD_SIZING = {horizontal = Layout.GROW}
local GROWING_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}
local PAGE_PADDING = {left = 0, right = 0, top = 0, bottom = HintBar.HEIGHT}
local CARD_AREA_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local CARD_GAP = 24
local QUESTION_CARD_GAP = 32
local QUESTION_ROWS_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local TOP_BAR_SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(46)}
local TABS_SIZING = {horizontal = Layout.GROW}
local ROW_WITH_SUBTITLE_SIZING = {horizontal = Layout.GROW, vertical = Layout.fit(72)}
local ROW_SIZING = {horizontal = Layout.GROW, vertical = Layout.fit(56)}
local ONE_LINE_ROW_SIZING = {horizontal = Layout.GROW, vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)}
local ROWS_FROM_TOP = {y = "top"}
local ROWS_FROM_BOTTOM = {y = "bottom"}
local HEADING_ROOM_ABOVE = 4
local NO_ROWS = {}
local ROWS_AREA_DRAW_STATES = {"default", "table"}

-- The room holding a page's card over its rows or content, drawing the plate of a table from its theme's UI style file when the
-- card heads a table whose lines are the rows.
---@class MenuPageRowsArea : UiElement
---@field isTable boolean whether the card heads a table whose lines are the rows
---@overload fun(options: UiElementOptions): MenuPageRowsArea
local MenuPageRowsArea = class(
---@param self MenuPageRowsArea
function(self)
  self.isTable = false
end, UIElement)

MenuPageRowsArea.TYPE = "MenuPageRowsArea"
MenuPageRowsArea.uiStyle = "MenuPageRowsArea"

---@return string[]
function MenuPageRowsArea:getAllDrawStates()
  return ROWS_AREA_DRAW_STATES
end

---@return string # the table state while the card heads a table, else the default one
function MenuPageRowsArea:getCurrentDrawState()
  return self.isTable and "table" or "default"
end

-- Returns the value, or what it works out to when it is a function, as a row's badge or check may be
---@generic T
---@param value T|fun(): T
---@return T
local function getWorkedOutValue(value)
  if type(value) == "function" then
    return value()
  end
  return value
end

---@param row MenuRow?
---@param item MenuItem? the row's item
---@return boolean # whether opening the row does something: opening a scene, running an action, backing out, or what the item
--- it makes does with a press; a row set back does nothing
local function isOpening(row, item)
  if row == nil or getWorkedOutValue(row.isSetBack) then
    return false
  elseif row.createItem then
    if item == nil then
      return false
    end
    local control = item:getControl()
    return (control ~= nil and control.activate ~= nil) or item.activate ~= nil
  end
  return row.opens ~= nil or row.open ~= nil or row.backs == true
end

-- A row of a menu, which opens a scene, such as a menu of its own, or runs an action; made into a menu item each time its page
-- shows it
---@class MenuRow
---@field icon string? name of the picture in the theme's menu/icons folder drawn left of the title
---@field iconImage (love.Texture|fun(): love.Texture?)? a picture drawn left of the title in its own colors in place of icon,
--- worked out each time the row is shown when it is a function
---@field keepsIconRoom boolean? whether the row leaves the icon's room empty when it has no icon, lining its title up with rows
--- that have one
---@field createIconCaption (fun(): IconCaption)? makes a short text over the icon, or in the middle of its empty room
---@field title string localization key of the row's title, or the text itself when the row isn't translated
---@field key any? what the row shows, such as a room's number, which keeps the selection on it when the rows are worked out
--- again with its title changed
---@field subtitle string? localization key of the line under the title
---@field translate boolean? whether the row's title and subtitle are localization keys, as the page's translate says when nil
---@field translateSubtitle boolean? whether the subtitle is a localization key, as translate says when nil
---@field isOwn boolean? whether the row is the player's own, which shows highlighted
---@field isSelectable boolean? whether the selection can land on the row, true when nil
---@field badge (string|fun(): string?)? the already translated value a badge at the row's right shows, worked out each time the
--- row is shown when it is a function
---@field badgeCaption (string|fun(): string?)? the already translated line over the badge's value naming it, such as Best, worked
--- out each time the row is shown when it is a function; nil for a badge of one line
---@field isBadgeDashed boolean? whether the badge is drawn dashed, as a note on what the row is for rather than a value it shows
---@field isBadgeHighlighted boolean? whether the badge is drawn filled with the picked color, as for something the player is asked
--- to answer
---@field badges (MenuItemBadgeOptions[]|fun(): MenuItemBadgeOptions[])? more badges right of the one badge gives, left to right,
--- for a row showing more than one value; worked out each time the row is shown when it is a function
---@field isChecked (boolean|fun(): boolean)? whether a check at the row's right marks it the picked one of the rows beside it,
--- worked out each time the row is shown when it is a function
---@field marks (love.Texture[]|fun(): love.Texture[])? small pictures at the row's right in their own colors, left to right, such as a
--- puzzle's solved and hint marks; worked out each time the row is shown when it is a function
---@field createItem (fun(options: MenuItemOptions): MenuItem)? makes the row's menu item from the options of its icon and
--- texts, for a row that sets something with a control such as a switch; a row without one is a button that opens it
---@field opens (fun(): Scene?)? makes the scene opening the row puts on the navigation stack, such as a menu of its own; nil
--- when it can't open one
---@field open fun(page: MenuPage)? what opening the row does when it opens no scene, given the page it is on
---@field onSelect fun()? called when the selection moves onto the row, and for the selected row when its menu is shown
---@field backs boolean? whether opening the row does what a back does, with the cancel sound, as an answer that backs out of what
--- the menu asks does
---@field heading string? the already translated text of a heading right above the row, over a section of rows starting with it
---@field selectHintAction HintAction? what the hint bar names a select on the row, Open when nil
---@field isSetBack (boolean|fun(): boolean)? whether the row is faded and opening it does nothing, as it can't do what it does yet,
--- such as adding a filter not set; worked out each time the row is shown when it is a function

---@class MenuPageOptions : UiElementOptions
---@field title string? localization key of the menu's name, or the name itself when the page isn't translated; for one of a
--- page's tabs the name on the tab
---@field rows (MenuRow[]|fun(): MenuRow[])? the rows, worked out each time the page shows them when it is a function, as for
--- rows that change while the page isn't shown; none for a page of tabs or of content
---@field fixedRows MenuRow[]? rows of one of a page's tabs that stay in place between the tabs and the card as the rows scroll,
--- such as the filters of a long list
---@field tabs MenuPageOptions[]? menus shown one at a time in place of rows, under a row of tabs naming them: the page presses
--- and a tap pick the one shown
---@field icon string? name of the picture in the theme's menu/icons folder drawn over the name of a tab
---@field heading (string|fun(): string?)? the already translated text of a heading over the rows, shown while there are none too,
--- such as a note on what the rows are for; worked out each time the rows are shown when it is a function
---@field textSizes MenuItemTextSizes? how big the rows' texts and icons are, such as MenuItem.TEXT_SIZES for a page of
--- settings: MenuItem.MAIN_MENU_TEXT_SIZES when nil
---@field hasOneLineRows boolean? whether the rows are a line each, 44 high and 4 apart, fitting more of a long list such as the
--- lobby's players, rather than at least 72 with a subtitle and 56 without, 8 apart. The fixed rows are a line each too. A row
--- making its own item, such as a field or a slider, is at least a line high and as high as its control needs.
---@field card UiElement? shown between the top bar and the rows, staying in place as the rows scroll, such as a card showing
--- what the menu is about; a card belongs to one page
---@field isTable boolean? whether the card is the header of a table whose lines are the rows, such as the leaderboard's: the card
--- and the rows sit on one plate, the rows right under the card with no room between them
---@field rowsAlignment ("top"|"bottom"|"center")? where the rows sit under the top bar and the card: from the top when nil,
--- scrolling there when they don't all fit; at the bottom, such as languages under a card about them; or, for a question
--- whose card asks it, the card and the rows as high as they are and centered together, 32 apart
---@field onEnter fun(page: MenuPage)? called with the page once it is made, and for a tab each time it is picked
---@field content UiElement? a scene's own element the page shows in place of rows, as wide as the column
---@field header UiElement? shown 8 under the top bar, the two on a bar across the screen that stays put while the content passes
--- under it, such as the controls screen's configurations; with a header the content takes all the room from the bar's bottom
--- edge to the page's bottom
---@field mostWidth number? the widest the column is, for content that needs more room than a menu's rows:
--- MenuPage.COLUMN_MOST_WIDTH when nil
---@field translate boolean? whether the titles of the page, its tabs and its rows are localization keys, true when nil
---@field onBack fun()? what a back on a page of rows, the top bar's back arrow and opening a row that backs do

-- The page a menu shows: a top bar over a column of the menu's tabs, its card and its rows, or of a scene's own content in place
-- of the rows, above the room for the navigation stack's hint bar. It keeps its rows' selection and its picked tab while another
-- page is shown over it.
---@class MenuPage : UiElement
---@field options MenuPageOptions what the page was made with, kept so a scene can change a tab's rows and refresh the page
---@field translate boolean whether the titles of the page, its tabs and its rows are localization keys
---@field head UiElement the top bar and the header, on a bar across the screen when there is a header
---@field topBar TopBar
---@field header UiElement?
---@field bodyArea UiElement the room under the head, holding the tabs and the body
---@field tabsArea UiElement holds the tabs, out of the flow for a page without them
---@field tabsRow TabsMenuItem? the page's tabs
---@field pickedTabIndex integer the index of the tab shown, of a page of tabs
---@field focusedPart "tabs"|"fixedRows"|"rows" the part of the page the presses go to and the selection shows on; a page of tabs
--- opens on its tabs
---@field tabSelectedIndices table<MenuPageOptions, integer> the row selected in each tab when it was left, by the tab
---@field body UiElement the fixed rows over the rows area
---@field fixedMenu Menu? the picked tab's fixed rows, out of the flow while it has none; nil for a page of content
---@field shownFixedRows MenuRow[] the fixed rows the fixed menu shows
---@field rowsArea MenuPageRowsArea the card area over the rows or the content
---@field cardArea UiElement holds the card shown, out of the flow while there is none
---@field card UiElement? the card shown, the page's or its picked tab's
---@field menu Menu? the rows, nil for a page of content
---@field content UiElement? the scene's own element shown in place of rows
---@field shownRows MenuRow[] the rows the menu shows
---@field headings MenuSectionHeading[] the headings in the rows' flow
---@field onBack fun()?
---@field isRefreshHeld boolean whether the rows are shown again once the touch on them ends
---@field onOpenScene fun(scene: Scene) puts the scene a row opens on the navigation stack the page is on
---@field onHintsChanged fun()? called when what the page offers may have changed, so the hint bar names it again
---@overload fun(options: MenuPageOptions): MenuPage
local MenuPage = class(
---@param self MenuPage
---@param options MenuPageOptions
function(self, options)
  self.options = options
  self.translate = options.translate ~= false
  self.onBack = options.onBack
  self.pickedTabIndex = 1
  self.focusedPart = "rows"
  if options.tabs then
    self.focusedPart = "tabs"
  end
  self.shownFixedRows = NO_ROWS
  self.tabSelectedIndices = {}
  self.shownRows = NO_ROWS
  self.headings = {}
  self.isRefreshHeld = false
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("sizing", GROWING_SIZING)
  self:setLayoutRule("padding", PAGE_PADDING)
  local columnWidth = Layout.grow(nil, options.mostWidth or COLUMN_MOST_WIDTH)
  self.header = options.header
  self:addChild(self:createHead(columnWidth))
  self:addChild(self:createBodyArea(columnWidth))
  if options.content then
    self.content = options.content
    self.rowsArea:addChild(self.content)
  else
    self.fixedMenu = Menu({menuItems = {}, supportsBackButton = false, wrapsAround = false,
                           layoutRules = {sizing = CARD_AREA_SIZING, childGap = ROW_GAP}})
    self.fixedMenu:setHiddenAndFloating(true)
    self.body:addChild(self.fixedMenu)
    self.body:moveChild(self.fixedMenu, 1)
    self.menu = Menu({menuItems = {}, supportsBackButton = false, wrapsAround = options.tabs == nil,
                      layoutRules = {sizing = GROWING_SIZING, childGap = ROW_GAP, childAlignment = ROWS_FROM_TOP}})
    self.menu.focusesOnTouch = true
    self.fixedMenu.focusesOnTouch = true
    self.rowsArea:addChild(self.menu)
    self:showTabs()
    self:showRows(nil, 1)
  end
  if options.onEnter then
    options.onEnter(self)
  end
end, UIElement)

MenuPage.TYPE = "MenuPage"
MenuPage.COLUMN_MOST_WIDTH = COLUMN_MOST_WIDTH
MenuPage.EDGE_ROOM = EDGE_ROOM
MenuPage.COLUMN_GAP = COLUMN_GAP
MenuPage.ROW_GAP = ROW_GAP
MenuPage.ROOM_BELOW_ROWS = ROOM_BELOW_ROWS
MenuPage.ONE_LINE_ROW_GAP = ONE_LINE_ROW_GAP

-- Returns the head: the top bar over the header in a column as wide as the page's, on a bar across the screen when there is a
-- header
---@param columnWidth LayoutSizing
---@return UiElement
function MenuPage:createHead(columnWidth)
  local Head = UIElement
  local headPadding = HEAD_PADDING
  if self.header then
    Head = ScreenBar
    headPadding = BAR_PADDING
  end
  self.head = Head({layoutRules = {sizing = HEAD_SIZING, padding = headPadding,
                                   childAlignment = Layout.CENTER_HORIZONTALLY}})
  local column = UIElement({layoutRules = {layoutDirection = "topToBottom", sizing = {horizontal = columnWidth},
                                           childGap = ROW_GAP}})
  self.topBar = TopBar({layoutRules = {sizing = TOP_BAR_SIZING}, onBack = function()
    if self.onBack then
      self.onBack()
    end
  end})
  column:addChild(self.topBar)
  if self.header then
    column:addChild(self.header)
  end
  self.head:addChild(column)
  return self.head
end

-- Returns the room under the head, with a column as wide as the page's in its middle holding the tabs area over the body, which
-- holds the fixed rows over the rows area
---@param columnWidth LayoutSizing
---@return UiElement
function MenuPage:createBodyArea(columnWidth)
  local bodyPadding = BODY_AREA_PADDING
  if self.header then
    bodyPadding = UNDER_BAR_PADDING
  end
  local bodyArea = UIElement({layoutRules = {sizing = GROWING_SIZING, padding = bodyPadding,
                                             childAlignment = Layout.CENTER_HORIZONTALLY}})
  local column = UIElement({layoutRules = {layoutDirection = "topToBottom", sizing = {horizontal = columnWidth, vertical = Layout.GROW},
                                           childGap = COLUMN_GAP}})
  self.tabsArea = UIElement({layoutRules = {sizing = CARD_AREA_SIZING}})
  self.tabsArea:setHiddenAndFloating(true)
  self.body = UIElement({layoutRules = {layoutDirection = "topToBottom", sizing = GROWING_SIZING, childGap = CARD_GAP}})
  self.rowsArea = MenuPageRowsArea({layoutRules = {layoutDirection = "topToBottom", sizing = GROWING_SIZING}})
  self.cardArea = UIElement({layoutRules = {sizing = CARD_AREA_SIZING}})
  self.cardArea:setHiddenAndFloating(true)
  self.rowsArea:addChild(self.cardArea)
  self.body:addChild(self.rowsArea)
  column:addChild(self.tabsArea)
  column:addChild(self.body)
  bodyArea:addChild(column)
  self.bodyArea = bodyArea
  return bodyArea
end

-- Takes touches and presses on everything under the top bar, or stops them there while leaving the back arrow and back working,
-- as for a page waiting on something the player may give up on
---@param isEnabled boolean
function MenuPage:setBodyEnabled(isEnabled)
  self.bodyArea:setEnabled(isEnabled)
end

-- Tells that what the player can do on the page may have changed, so the hint bar names it again
function MenuPage:tellHintsChanged()
  if self.onHintsChanged then
    self.onHintsChanged()
  end
end

---@return MenuPageOptions? # the tab whose rows are shown, nil for a page without tabs
function MenuPage:getPickedTab()
  local tabs = self.options.tabs
  return tabs and tabs[self.pickedTabIndex]
end

-- Shows on the top bar the page's heading under the crumb naming the menus above it, all already translated
---@param crumbNames string[] at most two names of the menus above, outermost first
---@param heading string? the game's name when nil
---@param showsBackArrow boolean whether a back leaves the page, so the back arrow shows
function MenuPage:showPath(crumbNames, heading, showsBackArrow)
  self.topBar:setPath(crumbNames, heading, showsBackArrow)
  self:tellHintsChanged()
end

-- Returns what the player can do on the page, for the hints naming the buttons: change tabs on a page of tabs, go back where
-- the top bar shows a back arrow, and open a selected row that opens something
---@return HintAction[]
function MenuPage:getHintActions()
  local actions = {}
  if self.options.tabs then
    actions[#actions + 1] = "tab"
  end
  if self.topBar.showsBackArrow then
    actions[#actions + 1] = "back"
  end
  local menu, rows = self:getFocusedMenu()
  if menu then
    local selectedItem = menu.menuItems[menu.selectedIndex]
    local ownHintActions = selectedItem and selectedItem:getOwnHintActions()
    if ownHintActions then
      return ownHintActions
    end
    local selectedRow = rows[menu.selectedIndex]
    if isOpening(selectedRow, selectedItem) then
      actions[#actions + 1] = selectedRow.selectHintAction or "open"
    end
  end
  return actions
end

-- Opens the row: puts the scene it opens on the navigation stack, or runs its action. The row is selected first, as the one
-- tapped needn't be the selected one, so a back returns to it.
---@param row MenuRow
function MenuPage:openRow(row)
  local menu, rows = self.menu, self.shownRows
  if tableUtils.indexOf(self.shownFixedRows, row) then
    menu, rows = self.fixedMenu, self.shownFixedRows
  end
  local index = tableUtils.indexOf(rows, row)
  if index and index ~= menu.selectedIndex then
    menu:setSelectedIndex(index)
  end
  if row.opens then
    local scene = row.opens()
    if scene then
      self.onOpenScene(scene)
    end
  elseif row.open then
    row.open(self)
  end
end

-- Picks the page's tab, showing its rows on the row selected when it was left, and tells the tab
---@param index integer
function MenuPage:pickTab(index)
  if index == self.pickedTabIndex then
    return
  end
  local tabs = self.options.tabs
  self.tabSelectedIndices[tabs[self.pickedTabIndex]] = self.menu.selectedIndex
  self.pickedTabIndex = index
  local tab = tabs[index]
  self:showRows(nil, self.tabSelectedIndices[tab] or 1)
  if tab.onEnter then
    tab.onEnter(self)
  end
end

---@return Menu? # the menu of the part the presses go to, nil while they go to the tabs or the content
---@return MenuRow[] # that menu's rows
function MenuPage:getFocusedMenu()
  if self.focusedPart == "fixedRows" then
    return self.fixedMenu, self.shownFixedRows
  elseif self.focusedPart == "rows" and self.menu then
    return self.menu, self.shownRows
  end
  return nil, NO_ROWS
end

---@param part "tabs"|"fixedRows"|"rows"
---@return UiElement? # the element the presses go to while the part has them, nil for a part the page doesn't show
function MenuPage:getPartElement(part)
  if part == "tabs" then
    return self.tabsRow
  elseif part == "fixedRows" then
    return #self.shownFixedRows > 0 and self.fixedMenu or nil
  end
  return self.menu or self.content
end

-- Draws the selection on the focused part only: the tabs, or the selected row of the fixed rows or of the rows. An item already
-- drawn as it should be is left alone, so a row isn't told again that it is selected.
function MenuPage:showSelectionOnFocusedPart()
  local selectables = {{part = "tabs", item = self.tabsRow}}
  for part, menu in pairs({fixedRows = self.fixedMenu, rows = self.menu}) do
    selectables[#selectables + 1] = {part = part, item = menu.menuItems[menu.selectedIndex]}
  end
  for _, selectable in ipairs(selectables) do
    local isFocused = self.focusedPart == selectable.part
    if selectable.item and selectable.item.isSelected ~= isFocused then
      selectable.item:setSelected(isFocused)
    end
  end
end

-- Moves the presses and the selection to the part of the page
---@param part "tabs"|"fixedRows"|"rows"
function MenuPage:focusPart(part)
  self.focusedPart = part
  self:showSelectionOnFocusedPart()
  local element = self:getPartElement(part)
  for inputSource in pairs(self.focusedFrom) do
    self:focusChild(element, inputSource)
  end
  self:tellHintsChanged()
end

-- Returns the part above or below the focused one that the presses can go to, of the tabs, the fixed rows and the rows
---@param step integer -1 for the part above, 1 for the one below
---@return ("tabs"|"fixedRows"|"rows")?
function MenuPage:findPartAround(step)
  local parts = {"tabs", "fixedRows", "rows"}
  local index = tableUtils.indexOf(parts, self.focusedPart) + step
  while parts[index] do
    local element = self:getPartElement(parts[index])
    if element and (element ~= self.menu or #self.menu.menuItems > 0) then
      return parts[index]
    end
    index = index + step
  end
end

-- A touch or the wheel that gave a part the presses moves the selection there too
---@param child UiElement
---@param inputSource InputSource
function MenuPage:onChildFocused(child, inputSource)
  for _, part in ipairs({"tabs", "fixedRows", "rows"}) do
    if child == self:getPartElement(part) and part ~= self.focusedPart then
      self.focusedPart = part
      self:showSelectionOnFocusedPart()
      self:tellHintsChanged()
    end
  end
end

-- Selects the row at the index, drawn selected only while the presses are on the rows
---@param index integer
function MenuPage:selectRowAt(index)
  self.menu:setSelectedIndex(index)
  self:showSelectionOnFocusedPart()
end

-- On a page of rows, a back does what the back arrow does, with the cancel sound. On a page of tabs, up from the first row of a
-- part reaches the part above, of the tabs, the fixed rows and the rows, and down from the last the part below, and the page
-- presses pick the tab before or after the picked one, from the first to the last and back, while the body takes presses.
---@param inputSource InputSource
---@param dt number
---@return boolean
function MenuPage:handlePress(inputSource, dt)
  if self.menu and self.onBack and inputSource:isPressed(UIKeyPress.BACK) then
    self:playCancelSfx()
    self.onBack()
    return true
  end
  local tabs = self.options.tabs
  if not tabs or not self.bodyArea.isEnabled then
    return false
  end
  for key, step in pairs({[UIKeyPress.UP] = -1, [UIKeyPress.DOWN] = 1}) do
    local part = inputSource:isPressedOrRepeating(key) and self:findPartAround(step)
    if part then
      self:focusPart(part)
      self:playMoveSfx()
      return true
    end
  end
  local step
  if inputSource:isPressed(UIKeyPress.PREVIOUS_PAGE) then
    step = -1
  elseif inputSource:isPressed(UIKeyPress.NEXT_PAGE) then
    step = 1
  else
    return false
  end
  self.tabsRow.buttonGroup:choose(wrap(1, self.pickedTabIndex + step, #tabs))
  self:playMoveSfx()
  return true
end

-- Shows the page's tabs over its rows, for a page of tabs
function MenuPage:showTabs()
  local tabs = self.options.tabs
  if not tabs then
    return
  end
  local choices, values = {}, {}
  for i, tab in ipairs(tabs) do
    choices[i] = MenuButtonGroupChoice({text = tab.title, translate = self.translate,
                                        image = tab.icon and GAME.theme:loadMenuImage("icons/" .. tab.icon)})
    values[i] = i
  end
  local buttonGroup = MenuButtonGroup({buttons = choices, values = values, selectedIndex = self.pickedTabIndex,
                                       onChange = function(_, index)
                                         self:pickTab(index)
                                       end})
  self.tabsRow = TabsMenuItem({buttonGroup = buttonGroup, layoutRules = {sizing = TABS_SIZING}})
  self.tabsRow:setSelected(self.focusedPart == "tabs")
  self.tabsArea:addChild(self.tabsRow)
  self.tabsArea:setHiddenAndFloating(false)
end

-- Returns where the rows have the row itself, or else a row of its key, or else of its title, as rows worked out again are new
-- ones, or else the index kept within them, as the rows shown can change
---@param rows MenuRow[]
---@param row MenuRow?
---@param index integer where the row was
---@return integer
local function findRow(rows, row, index)
  local sameRowIndex = row and tableUtils.indexOf(rows, row)
  if sameRowIndex then
    return sameRowIndex
  end
  if row and row.key ~= nil then
    for i, candidate in ipairs(rows) do
      if candidate.key == row.key then
        return i
      end
    end
  end
  for i, candidate in ipairs(rows) do
    if row and candidate.title == row.title then
      return i
    end
  end
  return util.bound(1, index, #rows)
end

-- Shows the rows of the page, or of its picked tab, worked out again, selecting the row of the given row's title or else the one
-- at the index
---@param selectedRow MenuRow?
---@param selectedIndex integer
function MenuPage:showRows(selectedRow, selectedIndex)
  local shown = self:getPickedTab() or self.options
  self.shownRows = getWorkedOutValue(shown.rows) or NO_ROWS
  local textSizes = shown.textSizes or MenuItem.MAIN_MENU_TEXT_SIZES
  local items = {}
  for i, row in ipairs(self.shownRows) do
    items[i] = self:createItem(row, textSizes, shown.hasOneLineRows == true)
  end
  local rowGap = ROW_GAP
  if shown.isTable then
    rowGap = 0
  elseif shown.hasOneLineRows then
    rowGap = ONE_LINE_ROW_GAP
  end
  self.menu:setLayoutRule("childGap", rowGap)
  self.menu:setMenuItems(items, findRow(self.shownRows, selectedRow, selectedIndex))
  self:showFixedRows(shown.fixedRows or NO_ROWS, textSizes, shown.hasOneLineRows == true)
  if self.focusedPart == "fixedRows" and #self.shownFixedRows == 0 then
    self:focusPart("rows")
  else
    self:showSelectionOnFocusedPart()
  end
  self:showHeadings(getWorkedOutValue(shown.heading), items)
  self:showCard(shown.card)
  self:alignRows(shown.rowsAlignment, shown.isTable == true)
  self:tellHintsChanged()
end

-- Shows the fixed rows over the card, staying on the one selected
---@param fixedRows MenuRow[]
---@param textSizes MenuItemTextSizes
---@param isOneLine boolean whether the rows are a line each
function MenuPage:showFixedRows(fixedRows, textSizes, isOneLine)
  local selectedRow = self.shownFixedRows[self.fixedMenu.selectedIndex]
  self.shownFixedRows = fixedRows
  local items = {}
  for i, row in ipairs(fixedRows) do
    items[i] = self:createItem(row, textSizes, isOneLine)
  end
  self.fixedMenu:setLayoutRule("childGap", isOneLine and ONE_LINE_ROW_GAP or ROW_GAP)
  self.fixedMenu:setMenuItems(items, findRow(fixedRows, selectedRow, self.fixedMenu.selectedIndex))
  self.fixedMenu:setHiddenAndFloating(#items == 0)
end

-- Shows the heading over the rows again, worked out again when it is a function, keeping the rows' items
function MenuPage:refreshHeading()
  local shown = self:getPickedTab() or self.options
  self:showHeadings(getWorkedOutValue(shown.heading), self.menu.menuItems)
end

-- Places the rows under the top bar and the card as the page asks (see MenuPageOptions.rowsAlignment), right under the card of
-- a table
---@param rowsAlignment ("top"|"bottom"|"center")?
---@param isTable boolean whether the card heads a table whose lines are the rows
function MenuPage:alignRows(rowsAlignment, isTable)
  local isQuestion = rowsAlignment == "center"
  local cardGap = CARD_GAP
  if isQuestion then
    cardGap = QUESTION_CARD_GAP
  elseif isTable then
    cardGap = 0
  end
  self.rowsArea.isTable = isTable
  self.rowsArea:setLayoutRule("childGap", cardGap)
  self.body:setLayoutRule("childAlignment", isQuestion and Layout.CENTER_VERTICALLY or ROWS_FROM_TOP)
  self.rowsArea:setLayoutRule("sizing", isQuestion and QUESTION_ROWS_SIZING or GROWING_SIZING)
  self.menu:setLayoutRule("sizing", isQuestion and QUESTION_ROWS_SIZING or GROWING_SIZING)
  self.menu:setLayoutRule("childAlignment", rowsAlignment == "bottom" and ROWS_FROM_BOTTOM or ROWS_FROM_TOP)
end

-- Puts the heading over the rows first in the rows' flow and each row's heading right above its item, in place of the ones there
-- were
---@param rowsHeading string? the already translated heading over the rows
---@param items MenuItem[] the items of the rows shown
function MenuPage:showHeadings(rowsHeading, items)
  for _, heading in ipairs(self.headings) do
    heading:detach()
  end
  self.headings = {}
  if rowsHeading then
    local heading = MenuSectionHeading({text = rowsHeading, translate = false, roomAbove = HEADING_ROOM_ABOVE})
    self.headings[1] = heading
    self.menu:addChild(heading)
    self.menu:moveChild(heading, 1)
  end
  for i, row in ipairs(self.shownRows) do
    if row.heading then
      local heading = MenuSectionHeading({text = row.heading, translate = false, roomAbove = HEADING_ROOM_ABOVE})
      self.headings[#self.headings + 1] = heading
      self.menu:addElementAbove(heading, items[i])
    end
  end
end

-- Shows the card between the top bar and the rows, or none
---@param card UiElement?
function MenuPage:showCard(card)
  if card == self.card then
    return
  end
  if self.card then
    self.card:detach()
  end
  self.card = card
  if card then
    self.cardArea:addChild(card)
  end
  self.cardArea:setHiddenAndFloating(card == nil)
end

-- Returns the options of the row's icon and texts its menu item is made with
---@param row MenuRow
---@param translate boolean whether the row's title and subtitle are localization keys
---@param textSizes MenuItemTextSizes
---@param isOneLine boolean whether the row is a line 44 high
---@return MenuItemOptions
local function getItemOptions(row, translate, textSizes, isOneLine)
  return {icon = row.icon, iconImage = getWorkedOutValue(row.iconImage), keepsIconRoom = row.keepsIconRoom,
          createIconCaption = row.createIconCaption, title = row.title, subtitle = row.subtitle, translate = translate,
          translateSubtitle = row.translateSubtitle, textSizes = textSizes, isOneLine = isOneLine, isOwn = row.isOwn,
          isSelectable = row.isSelectable, isSetBack = getWorkedOutValue(row.isSetBack)}
end

-- Returns the menu item of the row: the one the row makes, or a button that opens the row
---@param row MenuRow
---@param textSizes MenuItemTextSizes
---@param isOneLine boolean whether the row is a line 44 high
---@return MenuItem
function MenuPage:createItem(row, textSizes, isOneLine)
  local options = getItemOptions(row, self:doesTranslateRow(row), textSizes, isOneLine)
  local item
  if row.createItem then
    item = row.createItem(options)
  else
    ---@cast options ButtonMenuItemOptions
    options.badge = getWorkedOutValue(row.badge)
    options.badgeCaption = getWorkedOutValue(row.badgeCaption)
    options.isBadgeDashed = row.isBadgeDashed
    options.isBadgeHighlighted = row.isBadgeHighlighted
    options.isChecked = getWorkedOutValue(row.isChecked)
    options.onClick = function(button)
      if row.backs then
        button:playCancelSfx()
        self.onBack()
      elseif isOpening(row, button) then
        button:playValidationSfx()
        self:openRow(row)
      end
    end
    item = ButtonMenuItem(options)
    for _, badge in ipairs(getWorkedOutValue(row.badges) or {}) do
      item:addBadge(badge)
    end
    for _, mark in ipairs(getWorkedOutValue(row.marks) or {}) do
      item:addMark(mark)
    end
  end
  item.onHintsChanged = function()
    self:tellHintsChanged()
  end
  item.onSelectedFunction = function()
    self:tellHintsChanged()
    if row.onSelect then
      row.onSelect()
    end
  end
  local height = item.layoutRules.sizing and item.layoutRules.sizing.vertical
  if not (height and height.type == "fixed") then
    local sizing = ROW_SIZING
    if row.subtitle and (row.createItem or not isOneLine) then
      sizing = ROW_WITH_SUBTITLE_SIZING
    elseif isOneLine then
      sizing = ONE_LINE_ROW_SIZING
    end
    item:setLayoutRule("sizing", sizing)
  end
  return item
end

---@param row MenuRow
---@return boolean # whether the row's texts are localization keys
function MenuPage:doesTranslateRow(row)
  if row.translate ~= nil then
    return row.translate
  end
  return self.translate
end

-- Returns the menu item showing the row, for a scene to show a change the row's own control didn't make, such as a slider
-- that another row's change moved
---@param row MenuRow
---@return MenuItem? # nil when the page doesn't show the row
function MenuPage:findItem(row)
  local index = tableUtils.indexOf(self.shownRows, row)
  if index then
    return self.menu.menuItems[index]
  end
  index = tableUtils.indexOf(self.shownFixedRows, row)
  return index and self.fixedMenu.menuItems[index]
end

-- Shows the rows again, worked out again when they are a function, staying on the selected row, for rows or a language that
-- changed; a page of content has none. While a touch is on the rows it waits for the touch to end, as it makes each row's item again
function MenuPage:refresh()
  self.isRefreshHeld = self.menu ~= nil and touchHandler:isTouching(self.body)
  if self.menu and not self.isRefreshHeld then
    local selectedIndex = self.menu.selectedIndex
    self:showRows(self.shownRows[selectedIndex], selectedIndex)
  end
end

-- Shows the rows again once the touch that held the refresh back is over
---@param dt number
function MenuPage:updateSelf(dt)
  if self.isRefreshHeld then
    self:refresh()
  end
end

-- An input source on the page is on the part that has the presses
---@param inputSource InputSource
function MenuPage:onFocus(inputSource)
  self:focusChild(self:getPartElement(self.focusedPart), inputSource)
end

return MenuPage
