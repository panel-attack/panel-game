local Scene = require("client.src.scenes.Scene")
local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local CharacterLoader = require("client.src.mods.CharacterLoader")
local StageLoader = require("client.src.mods.StageLoader")
local PanelLoader = require("client.src.mods.PanelLoader")
local ModSettings = require("client.src.mods.ModSettings")
local ModLoader = require("client.src.mods.ModLoader")
local ModFolderTree = require("client.src.mods.ModFolderTree")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local Theme = require("client.src.mods.Theme")
local system = require("client.src.system")
local tableUtils = require("common.lib.tableUtils")

local STATUSES = {"off", "hidden", "shown"}
local BUNDLED_MOD_STATUS_NAMES = {off = "mod_manage_off", hidden = "mod_manage_in_bundle", shown = "mod_manage_also_shown"}
local GROWING_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}
local COLUMN_MOST_WIDTH = 720
local CONTENT_LAYOUT_RULES = {sizing = GROWING_SIZING, layoutDirection = "topToBottom", childGap = ui.MenuPage.COLUMN_GAP}
local DETAILS_ROW_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local DETAILS_GAP = 20
local IMAGE_SIZE = 64
local DETAILS_TEXTS_SIZING = {horizontal = Layout.grow(0), vertical = Layout.fixed(IMAGE_SIZE)}
local DETAILS_ORIGIN_FONT_SIZE = 15

---@class ModManagementTab
---@field title string localization key of the tab's name
---@field loader ModTypeLoader CharacterLoader, StageLoader or PanelLoader
---@field getIcon fun(mod: table): love.Texture

---@type ModManagementTab[]
local TABS = {
  {
    title = "mod_manage_characters",
    loader = CharacterLoader,
    getIcon = function(character) return character.images.icon end,
  },
  {
    title = "mod_manage_stages",
    loader = StageLoader,
    getIcon = function(stage) return stage.images.thumbnail end,
  },
  {
    title = "mod_manage_panels",
    loader = PanelLoader,
    getIcon = function(panelSet) return panelSet.displayIcons[1] end,
  },
}

-- Lets the player set the status and order of every mod folder and mod, one tab per mod type: in a column under a top bar, the
-- tabs, a card of the selected row's details and a menu of rows, each picking its status from those its folder allows.
---@class ModManagementScene : Scene
---@field TABS ModManagementTab[]
---@field tab ModManagementTab the tab on display
---@field collapsedKeys table<ModManagementTab, table<string, boolean>> keys of the collapsed folders per tab
---@field movingNode ModFolderNode? the folder or mod picked up to be moved within its folder, nil while none is
---@field isTabsFocused boolean whether the presses go to the tabs rather than the rows
---@field page MenuPage the column under the top bar naming where the screen was opened from, its back arrow leaving
---@field tabGroup MenuButtonGroup the tabs, one choice per tab
---@field tabsItem TabsMenuItem the tabs as a row the selection can be on
---@field rowsMenu Menu the rows of the tab on display and the rows after the mods
---@field rowItems ModMenuItem[] the rows of the tab on display, in the order of rows
---@field rows ModFolderRow[] what each row shows
---@field lastItems ButtonMenuItem[] the rows after the mods: opening the save folder where the system can
---@field details MenuCard the card of the selected mod's image, name and origin, hidden while a row after the mods is selected
---@field imageBox UiElement the room the selected mod's image is fitted into, out of the card's flow while a folder is selected
---@field detailsImage ImageContainer? the selected mod's image, nil until a mod is first selected
---@field detailsName Label the selected row's name
---@field detailsOrigin Label whether the selected row came with the game or was downloaded
---@overload fun(): ModManagementScene
local ModManagementScene = class(
---@param self ModManagementScene
function(self)
  self.music = "inherit"
  self:setMenuBackground()
  self.collapsedKeys = {}
  for _, tab in ipairs(TABS) do
    self.collapsedKeys[tab] = {}
  end
  self.isTabsFocused = false
  self.rows = {}
  self.rowItems = {}
  self:load(TABS[1])
end,
Scene)

ModManagementScene.name = "ModManagementScene"
ModManagementScene.TABS = TABS

---@return string
function ModManagementScene:getTitle()
  return loc("menu_mods")
end

-- Builds the column of the top bar, the tabs, the details and the rows of the tab to open on followed by the rows after the mods,
-- with the presses on the tabs
---@param tab ModManagementTab
function ModManagementScene:load(tab)
  local column = ui.UiElement({layoutRules = CONTENT_LAYOUT_RULES})
  self.page = ui.MenuPage({content = column, mostWidth = COLUMN_MOST_WIDTH, onBack = function()
    self:leave()
  end})
  self:showPage()
  column:addChild(self:createTabs(tab))
  column:addChild(self:createDetails())
  self.rowsMenu = ui.Menu({
    menuItems = {},
    wrapsAround = false,
    supportsBackButton = false,
    layoutRules = {sizing = GROWING_SIZING},
  })
  self.rowsMenu.focusesOnTouch = true
  -- the wheel moves the selection like a touch, but not off a row picked up
  self.rowsMenu.onScroll = function(menu, dx, dy)
    if not self.movingNode then
      ui.Menu.onScroll(menu, dx, dy)
    end
  end
  self.uiRoot.onChildFocused = function(_, child)
    if child == self.tabsItem or child == self.rowsMenu then
      self:showSelectionOn(child)
    end
  end
  column:addChild(self.rowsMenu)
  self.lastItems = {}
  if system.supportsSaveDirectoryOpen() then
    self.lastItems[#self.lastItems + 1] = self:createButtonRow("op_openSaveDir", system.openSaveDirectory)
  end
  self:openTab(tab)
  self:focusTabs()
end

-- Returns a row after the mods that runs the action, which hides the details while it is selected
---@param title string localization key
---@param onClick fun()
---@return ButtonMenuItem
function ModManagementScene:createButtonRow(title, onClick)
  local item = ui.ButtonMenuItem({title = title}, onClick)
  item.onSelectedFunction = function()
    self.details:setVisibility(false)
  end
  item:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = item.layoutRules.sizing.vertical})
  return item
end

-- Creates and returns the tabs across the column, a choice per tab, the given one picked
---@param pickedTab ModManagementTab
---@return TabsMenuItem
function ModManagementScene:createTabs(pickedTab)
  local choices = {}
  for i, tab in ipairs(TABS) do
    -- the group's change plays the tab's sound
    choices[i] = ui.MenuButtonGroupChoice({text = tab.title, onClick = function() end})
  end
  self.tabGroup = ui.MenuButtonGroup({
    buttons = choices,
    values = TABS,
    selectedIndex = tableUtils.indexOf(TABS, pickedTab),
    onChange = function(group, tab)
      group:playMoveSfx()
      self:openTab(tab)
    end,
  })
  self.tabsItem = ui.TabsMenuItem({buttonGroup = self.tabGroup, layoutRules = {sizing = {horizontal = Layout.GROW}}})
  return self.tabsItem
end

-- Creates and returns the card of the selected row: its image beside its name over where it came from. Hiding it while a row
-- after the mods is selected keeps its room, so the rows under it stay put.
---@return MenuCard
function ModManagementScene:createDetails()
  self.details = ui.MenuCard({})
  local row = ui.UiElement({layoutRules = {sizing = DETAILS_ROW_SIZING, childGap = DETAILS_GAP,
                                           childAlignment = Layout.CENTER_VERTICALLY}})
  self.imageBox = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(IMAGE_SIZE, IMAGE_SIZE)}})
  row:addChild(self.imageBox)
  local texts = ui.UiElement({layoutRules = {sizing = DETAILS_TEXTS_SIZING, layoutDirection = "topToBottom",
                                             childAlignment = Layout.CENTER_VERTICALLY}})
  self.detailsName = ui.MenuCard.createHeading({text = "", translate = false})
  texts:addChild(self.detailsName)
  self.detailsOrigin = ui.Label({text = "", translate = false, fontSize = DETAILS_ORIGIN_FONT_SIZE, shrinksToFit = true},
                                Theme.FONT_NAMES.BODY, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  texts:addChild(self.detailsOrigin)
  row:addChild(texts)
  self.details:addChild(row)
  return self.details
end

-- Shows the tab's rows with the selection on the first, dropping a row that was picked up
---@param tab ModManagementTab
function ModManagementScene:openTab(tab)
  self.tab = tab
  self.movingNode = nil
  self:rebuildRows()
end

-- Moves the presses from the rows to the tabs, and the selection with them
function ModManagementScene:focusTabs()
  self.uiRoot:focusChild(self.tabsItem, InputSource.anyPlayer)
end

-- Moves the presses from the tabs to the rows, and the selection with them
function ModManagementScene:focusRows()
  self.uiRoot:focusChild(self.rowsMenu, InputSource.anyPlayer)
end

-- Shows the selection on the part the presses went to, the tabs or the selected row
---@param part UiElement
function ModManagementScene:showSelectionOn(part)
  self.isTabsFocused = part == self.tabsItem
  self.tabsItem:setSelected(self.isTabsFocused)
  self.rowsMenu.menuItems[self.rowsMenu.selectedIndex]:setSelected(not self.isTabsFocused)
end

-- Leaves the screen
function ModManagementScene:leave()
  self:playCancelSfx()
  GAME.navigationStack:pop()
end

-- Up from the first row reaches the tabs and down from the tabs the rows; a back drops a row that is picked up, or else
-- leaves the screen
---@param inputSource InputSource
---@param dt number
---@return boolean
function ModManagementScene:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.BACK) then
    if self.movingNode then
      self:dropRow()
    else
      self:leave()
    end
  elseif not self.isTabsFocused and inputSource:isPressedOrRepeating(UIKeyPress.UP) then
    self:focusTabs()
    self.tabsItem:playMoveSfx()
  elseif self.isTabsFocused and inputSource:isPressedOrRepeating(UIKeyPress.DOWN) then
    self:focusRows()
    self.rowsMenu:playMoveSfx()
  else
    return false
  end
  return true
end

-- Rebuilds the rows of the tab on display, putting the selection on the row of the node or the first row
---@param focusNode ModFolderNode?
---@param focusLinkedFrom ModFolderNode? the bundle the selected row is listed under when it is a sub mod from another folder
function ModManagementScene:rebuildRows(focusNode, focusLinkedFrom)
  local tree = self.tab.loader.tree
  self.rows = tree:getDisplayRows(self.collapsedKeys[self.tab])
  self.rowItems = {}
  local menuItems = {}
  local selectedIndex = 1
  for i, row in ipairs(self.rows) do
    self.rowItems[i] = self:createRow(tree, row)
    menuItems[i] = self.rowItems[i]
    if row.node == focusNode and row.linkedFrom == focusLinkedFrom then
      selectedIndex = i
    end
  end
  for _, item in ipairs(self.lastItems) do
    menuItems[#menuItems + 1] = item
    item:setEnabled(self.movingNode == nil)
  end

  self.rowsMenu:setMenuItems(menuItems)
  self.rowsMenu:setSelectedIndex(selectedIndex)
  if self.isTabsFocused then
    menuItems[selectedIndex]:setSelected(false)
  end
end

-- Returns whether the node came with the game rather than being downloaded
---@param node ModFolderNode
---@return boolean
local function isBuiltin(node)
  local builtin = ModFolderTree.BUILTIN
  return node.key:sub(1, #builtin) == builtin
end

-- Returns how a row's folder is named next to a sub mod listed under a bundle in another folder
---@param folder ModFolderNode
---@return string
local function getLinkedFolderText(folder)
  local builtin = ModFolderTree.BUILTIN
  if isBuiltin(folder) then
    return loc("mod_manage_builtin") .. folder.key:sub(#builtin + 1)
  end
  return folder.key
end

-- Returns the localization key for the number of mods listed under a row
---@param count integer
---@return string
function ModManagementScene.getModCountLocalizationKey(count)
  if count == 1 then
    return "mod_manage_mod_count_one"
  end
  return "mod_manage_mod_count"
end

-- Returns the row's name and whether it is a localization key
---@param node ModFolderNode
---@return string name
---@return boolean translate
local function getName(node)
  local mod = node.mod
  if mod then
    return mod.display_name or mod.name or mod.id, false
  elseif node.key == ModFolderTree.BUILTIN then
    return "mod_manage_builtin", true
  end
  return node.name, false
end

-- Returns the statuses the node can be given, those up to its folder's
---@param tree ModFolderTree
---@param node ModFolderNode
---@return ModStatus[]
function ModManagementScene.getAllowedStatuses(tree, node)
  local limit = ModSettings.STATUS_RANK[tree:getHighestAllowedStatus(node)]
  local allowed = {}
  for _, status in ipairs(STATUSES) do
    if ModSettings.STATUS_RANK[status] <= limit then
      allowed[#allowed + 1] = status
    end
  end
  return allowed
end

-- Returns the localization key of the status's name for the node: for a mod a bundle plays, by what it does for the bundle
---@param tree ModFolderTree
---@param node ModFolderNode
---@param status ModStatus
---@return string
local function getStatusName(tree, node, status)
  if tree:isInBundle(node) then
    return BUNDLED_MOD_STATUS_NAMES[status]
  end
  return "mod_manage_" .. status
end

-- Returns the picker of the statuses the row's node can be given, its own picked
---@param tree ModFolderTree
---@param row ModFolderRow
---@param status ModStatus the node's effective status
---@return PopupPicker
function ModManagementScene:createStatusPicker(tree, row, status)
  local allowed = ModManagementScene.getAllowedStatuses(tree, row.node)
  local choices = {}
  for i, allowedStatus in ipairs(allowed) do
    choices[i] = {text = getStatusName(tree, row.node, allowedStatus)}
  end
  return ui.PopupPicker({
    choices = choices,
    values = allowed,
    selectedIndex = tableUtils.indexOf(allowed, status) or 1,
    onChange = function(picker, value)
      self:setStatus(row, value)
    end,
  })
end

-- Returns the row of a folder or mod
---@param tree ModFolderTree
---@param row ModFolderRow
---@return ModMenuItem
function ModManagementScene:createRow(tree, row)
  local node = row.node
  local status = tree:getEffectiveStatus(node)
  local name, translateName = getName(node)
  local movingNode = self.movingNode
  local isMoving = movingNode ~= nil
  local isOutsideMovingFolder = false
  if movingNode then
    isOutsideMovingFolder = row.linkedFrom ~= nil or not ModFolderTree.isInside(node, movingNode.parent)
  end
  -- a sub mod listed under a bundle in another folder is listed again in its own, the row that moves
  local isMovingRow = node == movingNode and row.linkedFrom == nil
  local options = {
    title = name,
    translate = translateName,
    depth = row.depth,
    icon = node.mod and self.tab.getIcon(node.mod) or nil,
    isExpandable = row.modCount > 0,
    isExpanded = not self.collapsedKeys[self.tab][node.key],
    isMovable = row.linkedFrom == nil,
    isMoving = isMovingRow,
    isDimmed = status == "off",
    isSetBack = isOutsideMovingFolder,
    onMoveToggled = function()
      self:toggleMoving(row)
    end,
    onMoveStep = function(offset)
      self:moveRow(row, offset)
    end,
  }
  if row.linkedFrom then
    -- a sub mod at the top of the save folder is in no folder to name
    if node.parent ~= tree.root then
      options.note = getLinkedFolderText(node.parent)
      options.translateNote = false
    end
  elseif row.modCount > 0 then
    options.note = ModManagementScene.getModCountLocalizationKey(row.modCount)
    options.noteReplacements = {tostring(row.modCount)}
  end
  if isMoving then
    options.statusText = getStatusName(tree, node, status)
  else
    options.statusPicker = self:createStatusPicker(tree, row, status)
  end
  if options.isExpandable then
    options.onToggleExpanded = function()
      self:toggleExpanded(row)
    end
  end
  local item = ui.ModMenuItem(options)
  item:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = item.layoutRules.sizing.vertical})
  item.onDragEnded = function(offsetY)
    self:dropDraggedRow(item, row, offsetY)
  end
  item.onSelectedFunction = function()
    self:showDetails(row)
  end
  -- while a row is picked up, only it takes presses and touches
  item:setEnabled(not isMoving or isMovingRow)
  return item
end

-- Shows the row's image, name and origin on the card over the rows
---@param row ModFolderRow
function ModManagementScene:showDetails(row)
  local node = row.node
  self.details:setVisibility(true)
  if node.mod then
    local image = self.tab.getIcon(node.mod)
    local detailsImage = self.detailsImage
    if detailsImage then
      detailsImage:setImage(image)
    else
      self.detailsImage = ui.ImageContainer({
        image = image,
        layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, childAlignment = Layout.CENTER},
      })
      self.imageBox:addChild(self.detailsImage)
    end
  end
  self.imageBox:setHiddenAndFloating(node.mod == nil)
  local name, translate = getName(node)
  self.detailsName:setText(name, nil, translate)
  if node.key == ModFolderTree.BUILTIN then
    self.detailsOrigin:setText(ModManagementScene.getModCountLocalizationKey(row.modCount), {tostring(row.modCount)}, true)
  else
    self.detailsOrigin:setText(isBuiltin(node) and "mod_manage_builtin" or "mod_manage_downloaded", nil, true)
  end
end

-- Shows or hides the rows inside the row's folder
---@param row ModFolderRow
function ModManagementScene:toggleExpanded(row)
  self:playValidationSfx()
  local collapsedKeys = self.collapsedKeys[self.tab]
  collapsedKeys[row.node.key] = not collapsedKeys[row.node.key] or nil
  self:rebuildRows(row.node, row.linkedFrom)
end

-- Sets the row's node's status unless the change would leave nothing to select, which puts its pick back
---@param row ModFolderRow
---@param status ModStatus
function ModManagementScene:setStatus(row, status)
  local changed, refusal = ModLoader.setModStatusAndRefresh(self.tab.loader, row.node, status)
  if changed then
    self:playValidationSfx()
    GAME.localPlayer:refreshDisabledSelections()
  else
    self:playCancelSfx()
    if refusal then
      GAME.notificationCenter:show(refusal)
    end
  end
  self:rebuildRows(row.node, row.linkedFrom)
end

-- Picks the row up to move it within its folder, or drops it; a sub mod listed under a bundle in another folder can't move
---@param row ModFolderRow
function ModManagementScene:toggleMoving(row)
  if self.movingNode then
    self:dropRow()
  elseif row.linkedFrom then
    self:playCancelSfx()
  else
    self:playValidationSfx()
    self.movingNode = row.node
    self:rebuildRows(row.node)
  end
end

-- Drops the row picked up where it is
function ModManagementScene:dropRow()
  local node = self.movingNode
  self.movingNode = nil
  self:playValidationSfx()
  self:rebuildRows(node)
end

-- Moves the row picked up within its folder, unless it is already first or last
---@param row ModFolderRow
---@param offset integer -1 to move up, 1 to move down
function ModManagementScene:moveRow(row, offset)
  if not ModLoader.moveModInDisplayOrder(self.tab.loader, row.node, offset) then
    self:playCancelSfx()
    return
  end
  self:playMoveSfx()
  self:rebuildRows(row.node)
end

-- Returns how many places within its folder a row dragged this far moves: past each row of its folder whose middle it passed
---@param item ModMenuItem
---@param row ModFolderRow
---@param offsetY number how far the row was dragged down, up when negative
---@return integer
function ModManagementScene:getDraggedPlaces(item, row, offsetY)
  local middleY = item.layoutRect.y + item.layoutRect.height / 2 + offsetY
  local places = 0
  for i, other in ipairs(self.rows) do
    if other.linkedFrom == nil and other.node.parent == row.node.parent and other.node ~= row.node then
      local rect = self.rowItems[i].layoutRect
      local otherMiddleY = rect.y + rect.height / 2
      if other.position > row.position and otherMiddleY < middleY then
        places = places + 1
      elseif other.position < row.position and otherMiddleY > middleY then
        places = places - 1
      end
    end
  end
  return places
end

-- Moves the row a touch dragged by its grip past the rows of its folder whose middles it passed
---@param item ModMenuItem
---@param row ModFolderRow
---@param offsetY number how far the row was dragged down, up when negative
function ModManagementScene:dropDraggedRow(item, row, offsetY)
  local places = self:getDraggedPlaces(item, row, offsetY)
  if places ~= 0 and ModLoader.moveModInDisplayOrder(self.tab.loader, row.node, places) then
    self:playMoveSfx()
    self:rebuildRows(row.node)
  end
end

return ModManagementScene
