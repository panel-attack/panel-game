local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Menu = require(PATH .. ".Menu")
local MenuItem = require(PATH .. ".MenuItem")
local ButtonMenuItem = require(PATH .. ".ButtonMenuItem")
local MenuPage = require(PATH .. ".MenuPage")
local MenuTabs = require(PATH .. ".MenuTabs")
local MenuSectionHeading = require(PATH .. ".MenuSectionHeading")
local Layout = require(PATH .. ".Layout")
local touchHandler = require(PATH .. ".touchHandler")
local UIKeyPress = require("client.src.input.UIKeyPress")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local util = require("common.lib.util")

local COLUMN_GAP = MenuPage.COLUMN_GAP
local ROW_GAP = MenuPage.ROW_GAP
local ONE_LINE_ROW_GAP = 4
local GROWING_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}
local CARD_AREA_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local CARD_GAP = 24
local QUESTION_CARD_GAP = 32
local QUESTION_ROWS_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local ROW_WITH_SUBTITLE_SIZING = {horizontal = Layout.GROW, vertical = Layout.fit(72)}
local ROW_SIZING = {horizontal = Layout.GROW, vertical = Layout.fit(56)}
local ONE_LINE_ROW_SIZING = {horizontal = Layout.GROW, vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)}
local ROWS_FROM_TOP = {y = "top"}
local ROWS_FROM_BOTTOM = {y = "bottom"}
local HEADING_ROOM_ABOVE = 4
local NO_ROWS = {}
local ROWS_AREA_DRAW_STATES = {"default", "table"}

-- The room holding a card over the rows it is about, drawing the plate of a table from its theme's UI style file when the
-- card heads a table whose lines are the rows.
---@class MenuRowsArea : UiElement
---@field isTable boolean whether the card heads a table whose lines are the rows
---@overload fun(options: UiElementOptions): MenuRowsArea
local MenuRowsArea = class(
---@param self MenuRowsArea
function(self)
  self.isTable = false
end, UIElement)

MenuRowsArea.TYPE = "MenuRowsArea"
MenuRowsArea.uiStyle = "MenuPageRowsArea"

---@return string[]
function MenuRowsArea:getAllDrawStates()
  return ROWS_AREA_DRAW_STATES
end

---@return string # the table state while the card heads a table, else the default one
function MenuRowsArea:getCurrentDrawState()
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

-- Returns the list, or what it works out to when it is a function, empty when there is none
---@generic T
---@param list T[]|(fun(): T[])|nil
---@return T[]
local function getWorkedOutList(list)
  if type(list) == "function" then
    return list()
  end
  return list or {}
end

---@param row MenuRow?
---@param item MenuItem? the row's item
---@return boolean # whether opening the row does something: opening a scene, running an action, or what the item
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
  return row.opens ~= nil or row.open ~= nil
end

-- A row of a menu, which opens a scene, such as a menu of its own, or runs an action; made into a menu item each time its menu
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
---@field translate boolean? whether the row's title and subtitle are localization keys, as the menu's translate says when nil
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
---@field open fun(menuRows: MenuRows)? what opening the row does when it opens no scene, given the rows it is one of
---@field onSelect fun()? called when the selection moves onto the row, and for the selected row when its menu is shown
---@field backs boolean? whether opening the row plays the cancel sound, as an answer that backs out of what the menu asks does
---@field heading string? the already translated text of a heading right above the row, over a section of rows starting with it
---@field selectHintAction HintAction? what the hint bar names a select on the row, Open when nil
---@field isSetBack (boolean|fun(): boolean)? whether the row is faded and opening it does nothing, as it can't do what it does yet,
--- such as adding a filter not set; worked out each time the row is shown when it is a function

---@class MenuRowsOptions : UiElementOptions
---@field rows (MenuRow[]|fun(): MenuRow[])? the rows, worked out each time they are shown when it is a function, as for rows that
--- change while another scene is shown; none for a menu of tabs
---@field fixedRows MenuRow[]? rows that stay in place over the card as the rows scroll, such as the filters of a long list
---@field tabs MenuRowsTabOptions[]? menus shown one at a time in place of rows, under a row of tabs naming them: the page presses
--- and a tap pick the one shown
---@field heading (string|fun(): string?)? the already translated text of a heading over the rows, shown while there are none too,
--- such as a note on what the rows are for; worked out each time the rows are shown when it is a function
---@field textSizes MenuItemTextSizes? how big the rows' texts and icons are, such as MenuItem.TEXT_SIZES for settings:
--- MenuItem.MAIN_MENU_TEXT_SIZES when nil
---@field hasOneLineRows boolean? whether the rows are a line each, 44 high and 4 apart, fitting more of a long list such as the
--- lobby's players, rather than at least 72 with a subtitle and 56 without, 8 apart. The fixed rows are a line each too. A row
--- making its own item, such as a field or a slider, is at least a line high and as high as its control needs.
---@field card UiElement? shown over the rows, staying in place as they scroll, such as a card showing what the menu is about
---@field isTable boolean? whether the card is the header of a table whose lines are the rows, such as the leaderboard's: the card
--- and the rows sit on one plate, the rows right under the card with no room between them
---@field rowsAlignment ("top"|"bottom"|"center")? where the rows sit under the card: from the top when nil, scrolling there when
--- they don't all fit; at the bottom, such as languages under a card about them; or, for a question whose card asks it, the card
--- and the rows as high as they are and centered together, 32 apart
---@field onEnter fun(menuRows: MenuRows)? called once the rows are made, and for a tab each time it is picked
---@field translate boolean? whether the names of the tabs and the texts of the rows are localization keys, true when nil

---@class MenuRowsTabOptions : MenuRowsOptions
---@field title string localization key of the name on the tab, or the name itself when the menu isn't translated
---@field icon string? name of the picture in the theme's menu/icons folder drawn over the name

-- A menu's rows under the card they are about, and under tabs for a menu of more than one set of rows. It keeps the selection in
-- each tab while another tab or another scene is shown.
---@class MenuRows : UiElement
---@field shown MenuRowsOptions what the rows are shown from: the options they were made with, or of a menu of tabs the picked
--- tab's, kept so a scene can change them and refresh
---@field translate boolean whether the names of the tabs and the texts of the rows are localization keys
---@field tabs MenuTabs? nil for a menu without tabs
---@field body UiElement the fixed rows over the rows area
---@field fixedMenu Menu the fixed rows, out of the flow while there are none
---@field shownFixedRows MenuRow[] the rows the fixed menu shows
---@field rowsArea MenuRowsArea the card area over the menu
---@field cardArea UiElement holds the card shown, out of the flow while there is none
---@field card UiElement? the card shown
---@field menu Menu the rows that scroll
---@field shownRows MenuRow[] the rows the menu shows
---@field headings MenuSectionHeading[] the headings in the rows' flow
---@field focusedPart UiElement the one of the tabs, the fixed menu and the menu that the presses go to and the selection shows on; a
--- menu of tabs opens on its tabs
---@field leftSelectedIndices table<MenuRowsOptions, integer> the row selected in each tab when it was left
---@field isRefreshHeld boolean whether the rows are shown again once the touch on them ends
---@field onOpenScene fun(scene: Scene) puts the scene a row opens on the navigation stack the rows are on, the game's own until a
--- scene shows them
---@overload fun(options: MenuRowsOptions): MenuRows
local MenuRows = class(
---@param self MenuRows
---@param options MenuRowsOptions
function(self, options)
  self.shown = options
  self.translate = options.translate ~= false
  self.shownFixedRows = NO_ROWS
  self.shownRows = NO_ROWS
  self.headings = {}
  self.leftSelectedIndices = {}
  self.isRefreshHeld = false
  self.onOpenScene = function(scene)
    GAME.navigationStack:push(scene)
  end
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("sizing", GROWING_SIZING)
  self:setLayoutRule("childGap", COLUMN_GAP)
  local tabs = options.tabs
  self:createBody(tabs == nil)
  self.focusedPart = self.menu
  if tabs then
    self.shown = tabs[1]
    self.tabs = MenuTabs({tabs = tabs, translate = self.translate, onPick = function(index)
      self:showTab(tabs[index])
    end})
    self.focusedPart = self.tabs
    self:addChild(self.tabs)
  end
  self:addChild(self.body)
  self:showRows(nil, 1)
  local onEnter = options.onEnter
  if onEnter then
    onEnter(self)
  end
end, UIElement)

MenuRows.TYPE = "MenuRows"

-- Creates the body: the fixed rows over the card area and the rows
---@param wrapsAround boolean whether down from the last row goes on to the first and up from the first to the last
function MenuRows:createBody(wrapsAround)
  self.fixedMenu = Menu({menuItems = {}, supportsBackButton = false, wrapsAround = false,
                         layoutRules = {sizing = CARD_AREA_SIZING, childGap = ROW_GAP}})
  self.fixedMenu:setHiddenAndFloating(true)
  self.fixedMenu.focusesOnTouch = true
  self.cardArea = UIElement({layoutRules = {sizing = CARD_AREA_SIZING}})
  self.cardArea:setHiddenAndFloating(true)
  self.menu = Menu({menuItems = {}, supportsBackButton = false, wrapsAround = wrapsAround,
                    layoutRules = {sizing = GROWING_SIZING, childGap = ROW_GAP, childAlignment = ROWS_FROM_TOP}})
  self.menu.focusesOnTouch = true
  self.rowsArea = MenuRowsArea({layoutRules = {layoutDirection = "topToBottom", sizing = GROWING_SIZING}})
  self.rowsArea:addChild(self.cardArea)
  self.rowsArea:addChild(self.menu)
  self.body = UIElement({layoutRules = {layoutDirection = "topToBottom", sizing = GROWING_SIZING, childGap = CARD_GAP}})
  self.body:addChild(self.fixedMenu)
  self.body:addChild(self.rowsArea)
end

-- Names the picked tab's change of rows and opening a selected row that opens something, or what the row itself offers while it
-- keeps the presses to itself, as a field typed into does
---@param pageActions HintAction[]
---@return HintAction[]
function MenuRows:getHintActionsWith(pageActions)
  local menu, rows = self:getFocusedMenu()
  local selectedItem = menu and menu.menuItems[menu.selectedIndex]
  local ownHintActions = selectedItem and selectedItem:getOwnHintActions()
  if ownHintActions then
    return ownHintActions
  end
  local actions = {}
  if self.tabs then
    actions[1] = "tab"
  end
  tableUtils.appendToList(actions, pageActions)
  local selectedRow = menu and rows[menu.selectedIndex]
  if selectedRow and isOpening(selectedRow, selectedItem) then
    actions[#actions + 1] = selectedRow.selectHintAction or "open"
  end
  return actions
end

-- Opens the row: puts the scene it opens on the navigation stack, or runs its action. The row is selected first, as the one
-- tapped needn't be the selected one, so a back returns to it.
---@param row MenuRow
function MenuRows:openRow(row)
  local menu, rows = self.menu, self.shownRows
  if tableUtils.indexOf(self.shownFixedRows, row) then
    menu, rows = self.fixedMenu, self.shownFixedRows
  end
  local index = tableUtils.indexOf(rows, row)
  if index and index ~= menu.selectedIndex then
    menu:setSelectedIndex(index)
  end
  local opens, open = row.opens, row.open
  if opens then
    local scene = opens()
    if scene then
      self.onOpenScene(scene)
    end
  elseif open then
    open(self)
  end
end

-- Shows the rows of the tab, on the row selected when it was left, and tells the tab
---@param tab MenuRowsTabOptions
function MenuRows:showTab(tab)
  if tab == self.shown then
    return
  end
  self.leftSelectedIndices[self.shown] = self.menu.selectedIndex
  self.shown = tab
  self:showRows(nil, self.leftSelectedIndices[tab] or 1)
  local onEnter = tab.onEnter
  if onEnter then
    onEnter(self)
  end
end

---@return Menu? # the menu the presses go to, nil while they go to the tabs
---@return MenuRow[] # that menu's rows
function MenuRows:getFocusedMenu()
  if self.focusedPart == self.fixedMenu then
    return self.fixedMenu, self.shownFixedRows
  elseif self.focusedPart == self.menu then
    return self.menu, self.shownRows
  end
  return nil, NO_ROWS
end

---@return UiElement[] # the parts the presses can go to now, from the top down, the focused one even when it has no rows left
function MenuRows:getFocusableParts()
  local parts = {}
  parts[1] = self.tabs
  for _, menu in ipairs({self.fixedMenu, self.menu}) do
    if #menu.menuItems > 0 or menu == self.focusedPart then
      parts[#parts + 1] = menu
    end
  end
  return parts
end

-- Draws the selection on the focused part only: the tabs, or the selected row of the fixed rows or of the rows. An item already
-- drawn as it should be is left alone, so a row isn't told again that it is selected.
function MenuRows:showSelectionOnFocusedPart()
  local tabs = self.tabs
  if tabs then
    tabs:setSelected(self.focusedPart == tabs)
  end
  for _, menu in ipairs({self.fixedMenu, self.menu}) do
    local item = menu.menuItems[menu.selectedIndex]
    local isFocused = self.focusedPart == menu
    if item and item.isSelected ~= isFocused then
      item:setSelected(isFocused)
    end
  end
end

-- Moves the presses and the selection to the part
---@param part UiElement the tabs, the fixed menu or the menu
function MenuRows:focusPart(part)
  self.focusedPart = part
  self:showSelectionOnFocusedPart()
  for inputSource in pairs(self.focusedFrom) do
    self:focusChild(part, inputSource)
  end
  self:tellHintsChanged()
end

-- A touch or the wheel that gave a part the presses moves the selection there too
---@param child UiElement
---@param inputSource InputSource
function MenuRows:onChildFocused(child, inputSource)
  if child ~= self.focusedPart and tableUtils.contains(self:getFocusableParts(), child) then
    self.focusedPart = child
    self:showSelectionOnFocusedPart()
    self:tellHintsChanged()
  end
end

-- An input source on the menu is on the part that has the presses
---@param inputSource InputSource
function MenuRows:onFocus(inputSource)
  self:focusChild(self.focusedPart, inputSource)
end

-- Selects the row at the index, drawn selected only while the presses are on the rows
---@param index integer
function MenuRows:selectRowAt(index)
  self.menu:setSelectedIndex(index)
  self:showSelectionOnFocusedPart()
end

-- On a menu of tabs, up from the first row of a part reaches the part above, of the tabs, the fixed rows and the rows, and down
-- from the last the part below, and the page presses pick the tab before or after the picked one
---@param inputSource InputSource
---@param dt number
---@return boolean
function MenuRows:handlePress(inputSource, dt)
  local tabs = self.tabs
  if not tabs then
    return false
  end
  for key, step in pairs({[UIKeyPress.UP] = -1, [UIKeyPress.DOWN] = 1}) do
    if inputSource:isPressedOrRepeating(key) then
      local parts = self:getFocusableParts()
      local focusedIndex = tableUtils.indexOf(parts, self.focusedPart)
      local part = focusedIndex and parts[focusedIndex + step]
      if part then
        self:focusPart(part)
        self:playMoveSfx()
        return true
      end
    end
  end
  if inputSource:isPressed(UIKeyPress.PREVIOUS_PAGE) then
    tabs:pickTabBeside(-1)
  elseif inputSource:isPressed(UIKeyPress.NEXT_PAGE) then
    tabs:pickTabBeside(1)
  else
    return false
  end
  self:playMoveSfx()
  return true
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

-- Shows the rows, worked out again, selecting the row of the given row's title or else the one at the index
---@param selectedRow MenuRow?
---@param selectedIndex integer
function MenuRows:showRows(selectedRow, selectedIndex)
  local shown = self.shown
  local isOneLine = shown.hasOneLineRows == true
  local textSizes = shown.textSizes or MenuItem.MAIN_MENU_TEXT_SIZES
  self.shownRows = getWorkedOutList(shown.rows)
  local rowGap = ROW_GAP
  if shown.isTable then
    rowGap = 0
  elseif isOneLine then
    rowGap = ONE_LINE_ROW_GAP
  end
  self.menu:setLayoutRule("childGap", rowGap)
  self.menu:setMenuItems(self:createItems(self.shownRows, textSizes, isOneLine),
                         findRow(self.shownRows, selectedRow, selectedIndex))
  self:showFixedRows(shown.fixedRows or NO_ROWS, textSizes, isOneLine)
  if self.focusedPart == self.fixedMenu and #self.shownFixedRows == 0 then
    self:focusPart(self.menu)
  else
    self:showSelectionOnFocusedPart()
  end
  self:refreshHeading()
  self:showCard(shown.card)
  self:alignRows(shown.rowsAlignment, shown.isTable == true)
  self:tellHintsChanged()
end

-- Shows the fixed rows over the card, staying on the one selected
---@param fixedRows MenuRow[]
---@param textSizes MenuItemTextSizes
---@param isOneLine boolean whether the rows are a line each
function MenuRows:showFixedRows(fixedRows, textSizes, isOneLine)
  local selectedIndex = self.fixedMenu.selectedIndex
  local selectedRow = self.shownFixedRows[selectedIndex]
  self.shownFixedRows = fixedRows
  self.fixedMenu:setLayoutRule("childGap", isOneLine and ONE_LINE_ROW_GAP or ROW_GAP)
  self.fixedMenu:setMenuItems(self:createItems(fixedRows, textSizes, isOneLine), findRow(fixedRows, selectedRow, selectedIndex))
  self.fixedMenu:setHiddenAndFloating(#fixedRows == 0)
end

---@param rows MenuRow[]
---@param textSizes MenuItemTextSizes
---@param isOneLine boolean whether the rows are a line each
---@return MenuItem[]
function MenuRows:createItems(rows, textSizes, isOneLine)
  local items = {}
  for i, row in ipairs(rows) do
    items[i] = self:createItem(row, textSizes, isOneLine)
  end
  return items
end

-- Shows the heading over the rows again, worked out again when it is a function, keeping the rows' items
function MenuRows:refreshHeading()
  local heading = self.shown.heading
  if type(heading) == "function" then
    heading = heading()
  end
  self:showHeadings(heading, self.menu.menuItems)
end

-- Places the rows under the card as the options ask (see MenuRowsOptions.rowsAlignment), right under the card of
-- a table
---@param rowsAlignment ("top"|"bottom"|"center")?
---@param isTable boolean whether the card heads a table whose lines are the rows
function MenuRows:alignRows(rowsAlignment, isTable)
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
function MenuRows:showHeadings(rowsHeading, items)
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

-- Shows the card over the rows, or none
---@param card UiElement?
function MenuRows:showCard(card)
  local shownCard = self.card
  if card == shownCard then
    return
  end
  if shownCard then
    shownCard:detach()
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
function MenuRows:createItem(row, textSizes, isOneLine)
  local options = getItemOptions(row, self:doesTranslateRow(row), textSizes, isOneLine)
  local createItem = row.createItem
  local item
  if createItem then
    item = createItem(options)
  else
    item = ButtonMenuItem(options, function(button)
      if not isOpening(row, button) then
        return
      end
      if row.backs then
        button:playCancelSfx()
      else
        button:playValidationSfx()
      end
      self:openRow(row)
    end)
    local badge = getWorkedOutValue(row.badge)
    if badge then
      item:addBadge({value = badge, caption = getWorkedOutValue(row.badgeCaption), isDashed = row.isBadgeDashed,
                     isHighlighted = row.isBadgeHighlighted})
    end
    if getWorkedOutValue(row.isChecked) then
      item:addCheck()
    end
    for _, rowBadge in ipairs(getWorkedOutList(row.badges)) do
      item:addBadge(rowBadge)
    end
    for _, mark in ipairs(getWorkedOutList(row.marks)) do
      item:addMark(mark)
    end
  end
  item.onHintsChanged = function()
    self:tellHintsChanged()
  end
  item.onSelectedFunction = function()
    self:tellHintsChanged()
    local onSelect = row.onSelect
    if onSelect then
      onSelect()
    end
  end
  local itemSizing = item.layoutRules.sizing
  local height = itemSizing and itemSizing.vertical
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
function MenuRows:doesTranslateRow(row)
  if row.translate ~= nil then
    return row.translate
  end
  return self.translate
end

-- Shows the row's title, whether it is set back and its setting as they are now, keeping its item, for a change the row's own
-- control didn't make, such as a slider that another row's change moved; does nothing when the menu doesn't show the row
---@param row MenuRow
function MenuRows:updateRow(row)
  local item = self:findItem(row)
  if item then
    item:setTitle(row.title, self:doesTranslateRow(row))
    item:setSetBack(getWorkedOutValue(row.isSetBack) == true)
    item:showSetting()
  end
end

-- Returns the menu item showing the row
---@private
---@param row MenuRow
---@return MenuItem? # nil when the menu doesn't show the row
function MenuRows:findItem(row)
  local index = tableUtils.indexOf(self.shownRows, row)
  if index then
    return self.menu.menuItems[index]
  end
  index = tableUtils.indexOf(self.shownFixedRows, row)
  return index and self.fixedMenu.menuItems[index]
end

-- Shows the rows again, worked out again when they are a function, staying on the selected row, for rows or a language that
-- changed. While a touch is on the rows it waits for the touch to end, as it makes each row's item again
function MenuRows:refresh()
  self.isRefreshHeld = touchHandler:isTouching(self.body)
  if not self.isRefreshHeld then
    local selectedIndex = self.menu.selectedIndex
    self:showRows(self.shownRows[selectedIndex], selectedIndex)
  end
end

-- Shows the rows again once the touch that held the refresh back is over
---@param dt number
function MenuRows:updateSelf(dt)
  if self.isRefreshHeld then
    self:refresh()
  end
end

return MenuRows
