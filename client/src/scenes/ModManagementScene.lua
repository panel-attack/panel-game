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
local consts = require("common.engine.consts")

local STATUSES = {"off", "hidden", "shown"}
-- the tabs, centered at the top of the screen
local TABS_Y = 28
local TAB_WIDTH = 150
-- the list of rows, at the left of the screen under the tabs
local ROWS_X = 96
local ROWS_Y = 110
local ROW_WIDTH = 720
-- the most height the list takes before it scrolls, which runs it to the screen's bottom edge
local MOST_ROWS_HEIGHT = consts.CANVAS_HEIGHT - ROWS_Y
-- the details of the selected row, right of the list
local DETAILS_X = 872
local DETAILS_WIDTH = 312
local DETAILS_GAP = 12
local IMAGE_SIZE = 240
local DETAILS_NAME_FONT_SIZE = 24
local DETAILS_ORIGIN_FONT_SIZE = 17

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

-- Lets the player set the status and order of every mod folder and mod, one tab per mod type: a menu of rows under the tabs,
-- each picking its status from those its folder allows, and the selected row's details beside it
---@class ModManagementScene : Scene
---@field TABS ModManagementTab[]
---@field tab ModManagementTab the tab on display
---@field collapsedKeys table<ModManagementTab, table<string, boolean>> keys of the collapsed folders per tab
---@field movingNode ModFolderNode? the folder or mod picked up to be moved within its folder, nil while none is
---@field isTabsFocused boolean whether the presses go to the tabs rather than the rows
---@field tabGroup MenuButtonGroup the tabs, one choice per tab
---@field tabsItem TabsMenuItem the tabs as a row the selection can be on
---@field rowsMenu Menu the rows of the tab on display and the back row
---@field rowItems ModMenuItem[] the rows of the tab on display, in the order of rows
---@field rows ModFolderRow[] what each row shows
---@field lastItems ButtonMenuItem[] the rows after the mods: opening the save folder where the system can, and leaving the screen
---@field details UiElement the selected mod's image, name and origin, hidden while a row after the mods is selected
---@field imageBox UiElement the room the selected mod's image is fitted into
---@field detailsImage ImageContainer? the selected mod's image, nil until a mod is first selected
---@field detailsName Label the selected row's name
---@field detailsOrigin Label whether the selected row came with the game or was downloaded
local ModManagementScene = class(function(self, options)
  self.music = "inherit"
  self.collapsedKeys = {}
  for _, tab in ipairs(TABS) do
    self.collapsedKeys[tab] = {}
  end
  self.isTabsFocused = false
  self.rows = {}
  self.rowItems = {}
  self:load(options and options.tab or TABS[1])
end,
Scene)

ModManagementScene.name = "ModManagementScene"
ModManagementScene.TABS = TABS

---@param firstTab ModManagementTab the tab shown first
function ModManagementScene:load(firstTab)
  self:createTabs()
  self.rowsMenu = ui.Menu({
    menuItems = {},
    wrapsAround = false,
    supportsBackButton = false,
    layoutRules = {floating = Layout.floatAt("leftTop", ROWS_X, ROWS_Y)},
  })
  -- a touch on a row brings the presses back to the rows
  self.rowsMenu.selectChild = function(menu, child)
    ui.Menu.selectChild(menu, child)
    if self.isTabsFocused then
      self:focusRows()
    end
  end
  -- the wheel moves the selection like a touch, but not off a row picked up
  self.rowsMenu.onScroll = function(menu, dx, dy)
    if self.movingNode then
      return
    end
    ui.Menu.onScroll(menu, dx, dy)
    if self.isTabsFocused then
      self:focusRows()
    end
  end
  self.uiRoot:addChild(self.rowsMenu)
  self.lastItems = {}
  if system.supportsFileBrowserOpen() then
    self.lastItems[#self.lastItems + 1] = self:createButtonRow("op_openSaveDir", function()
      love.system.openURL("file://" .. love.filesystem.getSaveDirectory())
    end)
  end
  self.lastItems[#self.lastItems + 1] = self:createButtonRow("back", function()
    self:leave()
  end)
  self:createDetails()
  self:openTab(firstTab)
  self:focusRows()
end

-- Returns a row after the mods that runs the action, which hides the details while it is selected
---@param title string localization key
---@param onClick fun()
---@return ButtonMenuItem
function ModManagementScene:createButtonRow(title, onClick)
  local item = ui.ButtonMenuItem({title = title, onClick = onClick})
  item.onSelectedFunction = function()
    self.details:setVisibility(false)
  end
  item:setLayoutRule("sizing", {horizontal = Layout.fit(ROW_WIDTH), vertical = item.layoutRules.sizing.vertical})
  return item
end

-- Creates the tabs centered at the top of the screen, a choice per tab
function ModManagementScene:createTabs()
  local choices = {}
  for i, tab in ipairs(TABS) do
    -- the group's change plays the tab's sound
    choices[i] = ui.MenuButtonGroupChoice({text = tab.title, onClick = function() end})
    choices[i]:setLayoutRule("sizing", Layout.fixedSize(TAB_WIDTH, Layout.TOUCH_TARGET_SIZE))
  end
  self.tabGroup = ui.MenuButtonGroup({
    buttons = choices,
    values = TABS,
    onChange = function(group, tab)
      group:playMoveSfx()
      self:openTab(tab)
    end,
  })
  self.tabGroup:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.FIT})
  self.tabsItem = ui.TabsMenuItem({buttonGroup = self.tabGroup, layoutRules = {floating = Layout.floatAt("centerTop", 0, TABS_Y)}})
  self.uiRoot:addChild(self.tabsItem)
end

-- Creates the image, name and origin of the selected row, stacked down the right of the screen
function ModManagementScene:createDetails()
  self.details = ui.UiElement({
    layoutRules = {
      sizing = {horizontal = Layout.fixed(DETAILS_WIDTH)},
      layoutDirection = "topToBottom",
      childAlignment = Layout.CENTER_HORIZONTALLY,
      childGap = DETAILS_GAP,
      floating = Layout.floatAt("leftTop", DETAILS_X, ROWS_Y),
    }
  })
  self.imageBox = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(IMAGE_SIZE, IMAGE_SIZE)}})
  self.details:addChild(self.imageBox)
  self.detailsName = ui.Label({text = "", translate = false, fontName = Theme.FONT_NAMES.HEADING, fontSize = DETAILS_NAME_FONT_SIZE,
                               textColorName = Theme.TEXT_COLOR_NAMES.NORMAL, wrapWidth = DETAILS_WIDTH, textAlign = "center"})
  self.details:addChild(self.detailsName)
  self.detailsOrigin = ui.Label({text = "", translate = false, fontName = Theme.FONT_NAMES.BODY, fontSize = DETAILS_ORIGIN_FONT_SIZE,
                                 textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
  self.details:addChild(self.detailsOrigin)
  self.uiRoot:addChild(self.details)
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
  self.isTabsFocused = true
  self.rowsMenu.menuItems[self.rowsMenu.selectedIndex]:setSelected(false)
  self.tabsItem:setSelected(true)
  self.uiRoot:focusChild(self.tabsItem, InputSource.anyPlayer)
  self.tabsItem:playMoveSfx()
end

-- Moves the presses from the tabs to the rows, and the selection with them
function ModManagementScene:focusRows()
  self.isTabsFocused = false
  self.tabsItem:setSelected(false)
  self.rowsMenu.menuItems[self.rowsMenu.selectedIndex]:setSelected(true)
  self.uiRoot:focusChild(self.rowsMenu, InputSource.anyPlayer)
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

  -- the menu is as high as its rows, up to its most height, so a short list starts at the top
  self.rowsMenu:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.fit(0, MOST_ROWS_HEIGHT)})
  self.rowsMenu:setMenuItems(menuItems)
  self.rowsMenu:setSelectedIndex(selectedIndex)
  if self.isTabsFocused then
    menuItems[selectedIndex]:setSelected(false)
  end
end

-- Returns whether the node is inside the folder, at any depth
---@param node ModFolderNode
---@param folder ModFolderNode
---@return boolean
local function isInside(node, folder)
  local parent = node.parent
  while parent do
    if parent == folder then
      return true
    end
    parent = parent.parent
  end
  return false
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
  if node.mod then
    return node.mod.display_name or node.mod.name or node.mod.id, false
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

-- Returns the group of the statuses the row's node can be given, its own picked
---@param tree ModFolderTree
---@param row ModFolderRow
---@param status ModStatus the node's effective status
---@return MenuButtonGroup
function ModManagementScene:createStatusGroup(tree, row, status)
  local allowed = ModManagementScene.getAllowedStatuses(tree, row.node)
  local choices = {}
  local selectedIndex = 1
  for i, allowedStatus in ipairs(allowed) do
    -- setting the status plays its sound, which tells whether it was set
    choices[i] = ui.MenuButtonGroupChoice({text = "mod_manage_" .. allowedStatus, onClick = function() end})
    if allowedStatus == status then
      selectedIndex = i
    end
  end
  return ui.MenuButtonGroup({
    buttons = choices,
    values = allowed,
    selectedIndex = selectedIndex,
    onChange = function(group, value)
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
  local isMoving = self.movingNode ~= nil
  local isOutsideMovingFolder = isMoving and (row.linkedFrom ~= nil or not isInside(node, self.movingNode.parent))
  -- a sub mod listed under a bundle in another folder is listed again in its own, the row that moves
  local isMovingRow = node == self.movingNode and row.linkedFrom == nil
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
    options.statusText = "mod_manage_" .. status
  else
    options.statusGroup = self:createStatusGroup(tree, row, status)
  end
  if options.isExpandable then
    options.onToggleExpanded = function()
      self:toggleExpanded(row)
    end
  end
  local item = ui.ModMenuItem(options)
  item:setLayoutRule("sizing", {horizontal = Layout.fit(ROW_WIDTH), vertical = item.layoutRules.sizing.vertical})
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

-- Shows the row's image, name and origin beside the list
---@param row ModFolderRow
function ModManagementScene:showDetails(row)
  local node = row.node
  self.details:setVisibility(true)
  if node.mod then
    local image = self.tab.getIcon(node.mod)
    if self.detailsImage then
      self.detailsImage:setImage(image)
    else
      self.detailsImage = ui.ImageContainer({
        image = image,
        layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, childAlignment = Layout.CENTER},
      })
      self.imageBox:addChild(self.detailsImage)
    end
  end
  if self.detailsImage then
    self.detailsImage:setVisibility(node.mod ~= nil)
  end
  local name, translate = getName(node)
  self.detailsName:setText(name, nil, translate)
  self.detailsOrigin:setText(isBuiltin(node) and "mod_manage_builtin" or "mod_manage_downloaded", nil, true)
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
  if ModLoader.setModStatusAndRefresh(self.tab.loader, row.node, status) then
    self:playValidationSfx()
    GAME.localPlayer:refreshDisabledSelections()
  else
    self:playCancelSfx()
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

function ModManagementScene:draw()
  themes[config.theme].images.bg_main:draw()
  self.uiRoot:draw()
end

function ModManagementScene:update(dt)
  themes[config.theme].images.bg_main:play(self.animator)
end

return ModManagementScene
