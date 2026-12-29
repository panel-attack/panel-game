local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")
local PopInElement = require("client.src.scenes.characterSelect.PopInElement")
local HoldPrompt = require("client.src.scenes.characterSelect.HoldPrompt")
local PickableMods = require("client.src.scenes.characterSelect.PickableMods")
local ModTile = require("client.src.scenes.characterSelect.ModTile")

local ROW_GAP = 8
local HEADING_HEIGHT = 46
local PROMPT_HEIGHT = 36
local PROMPT_FONT_SIZE = 15
local FOLDER_PICTURE_HEIGHT = 36
local FOLDER_ROW_SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(56)}
local FOLDER_ROW_PADDING = {left = 20, right = 20, top = 0, bottom = 0}
local SELECTION_FRAME_REACH = 18
local LIST_PADDING = {left = 0, right = 0, top = SELECTION_FRAME_REACH, bottom = SELECTION_FRAME_REACH}
local FILLS = {horizontal = Layout.GROW, vertical = Layout.GROW}
local LEAST_WIDTH_FOR_ALL_TILES = 360
local LEAST_TILE_WIDTH = 66
local LEAST_WIDTH_FOR_FOLDER_PICTURES = 290
local SMALL_FOLDER_PICTURE_HEIGHT = 24

---@class ModPickerPageOptions : UiElementOptions
---@field kind PickableModKind
---@field folder PickableModFolder
---@field pickerBelow ModPickerPage? the page a back shows again, nil for the picker's first, which offers random
---@field player Player
---@field colorCount integer how many colors the player's level has
---@field width number
---@field onPick fun(id: string, isSuperSelect: boolean)
---@field onOpenFolder fun(folder: PickableModFolder)
---@field onBack fun()

-- A row of tiles side by side
---@class ModTileLine
---@field row ButtonRowMenuItem
---@field tiles ModTile[]

-- One folder of the mods a player picks from: a row for each folder in it, then its mods as tiles.
---@class ModPickerPage : PopInElement
---@field options ModPickerPageOptions
---@field menu Menu
---@field tileLines ModTileLine[] the lines of tiles, whose selections move sideways together
---@field isMovingLines boolean whether the selections are being moved together right now
---@field prompt HoldPrompt? says what holding the selected character does, nil for a folder without a super select
---@field promptedTile ModTile? the tile the prompt was last written for
---@overload fun(options: ModPickerPageOptions): ModPickerPage
local ModPickerPage = class(
---@param self ModPickerPage
---@param options ModPickerPageOptions
function(self, options)
  self.options = options
  self.tileLines = {}
  self.isMovingLines = false
  self:setLayoutRule("sizing", FILLS)
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", Layout.CENTER_HORIZONTALLY)
  self:addChild(self:createHeading())
  local items, selectedIndex = self:createItems()
  self.menu = ui.Menu({menuItems = items, supportsBackButton = false,
                       layoutRules = {sizing = FILLS, childGap = ROW_GAP, padding = LIST_PADDING}})
  self:addChild(self.menu)
  if self:hasSuperSelect() then
    local prompt = HoldPrompt({press = UIKeyPress.SELECT, text = "ss_super_select_both", height = PROMPT_HEIGHT,
                               fontSize = PROMPT_FONT_SIZE})
    prompt:showPlayer(options.player.inputConfiguration, nil)
    prompt:setVisibility(false)
    self:addChild(prompt)
    self.prompt = prompt
  end
  self.menu:setSelectedIndex(selectedIndex)
  self:refreshPrompt()
end, PopInElement)
ModPickerPage.TYPE = "ModPickerPage"

---@return UiElement
function ModPickerPage:createHeading()
  local options = self.options
  local name, translate = options.kind.title, true
  if options.pickerBelow then
    name, translate = PickableMods.getFolderName(options.folder)
  end
  local heading = ui.UiElement({layoutRules = {
    sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(HEADING_HEIGHT)},
    childAlignment = Layout.CENTER_VERTICALLY,
    childGap = 12
  }})
  heading:addChild(ui.RoundIconButton({image = GAME.theme:loadMenuImage("icons/back"), onClick = function()
    self:back()
  end}))
  heading:addChild(ui.Label({text = name, translate = translate, fontSize = 24, shrinksToFit = true},
                            Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL))
  return heading
end

---@return string
function ModPickerPage:getPickedId()
  local options = self.options
  return options.player.settings[options.kind.settingName]
end

---@param title string
---@param translate boolean
---@param subtitle string?
---@param pictures UiElement[]
---@param onClick fun()
---@return ButtonMenuItem
function ModPickerPage:createRow(title, translate, subtitle, pictures, onClick)
  local row = ui.ButtonMenuItem({title = title, translate = translate, subtitle = subtitle, translateSubtitle = false, leastWidth = 0},
                                function(item)
                                  item:playValidationSfx()
                                  onClick()
                                end)
  row:setLayoutRule("sizing", FOLDER_ROW_SIZING)
  row:setLayoutRule("padding", FOLDER_ROW_PADDING)
  row:setLayoutRule("childGap", 6)
  for _, picture in ipairs(pictures) do
    row:addChild(picture)
  end
  return row
end

---@param folder PickableModFolder
---@return ButtonMenuItem
function ModPickerPage:createFolderRow(folder)
  local kind = self.options.kind
  local pictures = {}
  local pictureCount = math.min(kind.picturesPerFolder, #folder.allIds)
  if self.options.width < LEAST_WIDTH_FOR_FOLDER_PICTURES then
    pictureCount = 0
  end
  for i = 1, pictureCount do
    pictures[i] = kind.createPicture(folder.allIds[i], FOLDER_PICTURE_HEIGHT, self.options.colorCount)
  end
  pictures[#pictures + 1] = ui.ImageContainer({image = GAME.theme:loadMenuImage("ArrowRight"),
                                               layoutRules = {sizing = Layout.fixedSize(20, 20)}})
  local name, translate = PickableMods.getFolderName(folder)
  return self:createRow(name, translate, loc("mod_manage_mod_count", #folder.allIds), pictures, function()
    self.options.onOpenFolder(folder)
  end)
end

-- Returns the rows of the folders, random over them, then the lines of tiles, random first where there are no folders, and the
-- index of the one with the player's pick
---@return MenuItem[] items
---@return integer selectedIndex
function ModPickerPage:createItems()
  local options = self.options
  local pickedId = self:getPickedId()
  local randomId
  if not options.pickerBelow then
    randomId = options.kind.randomId
  end
  local folders = options.folder.folders
  local tileIds = shallowcpy(options.folder.modIds)
  local items, selectedIndex = {}, 1
  if randomId and #folders == 0 then
    table.insert(tileIds, 1, randomId)
  elseif randomId then
    local name, translate = PickableMods.getName(options.kind, randomId)
    local pictureHeight = FOLDER_PICTURE_HEIGHT
    if options.width < LEAST_WIDTH_FOR_FOLDER_PICTURES then
      pictureHeight = SMALL_FOLDER_PICTURE_HEIGHT
    end
    local picture = options.kind.createPicture(randomId, pictureHeight, options.colorCount)
    items[1] = self:createRow(name, translate, nil, {picture}, function()
      options.onPick(randomId, false)
    end)
  end
  for _, folder in ipairs(folders) do
    items[#items + 1] = self:createFolderRow(folder)
    if tableUtils.contains(folder.allIds, pickedId) then
      selectedIndex = #items
    end
  end
  local pickedLine = self:addTileLines(items, tileIds)
  return items, pickedLine or selectedIndex
end

-- Adds the lines of tiles after the items, returning the index of the one with the player's pick
---@param items MenuItem[]
---@param ids string[]
---@return integer?
function ModPickerPage:addTileLines(items, ids)
  local options = self.options
  local pickedId = self:getPickedId()
  local perLine = options.kind.tilesPerLine
  if options.width < LEAST_WIDTH_FOR_ALL_TILES then
    perLine = perLine - 1
  end
  perLine = math.min(perLine, math.floor((options.width + ROW_GAP) / (LEAST_TILE_WIDTH + ROW_GAP)))
  local tileWidth = math.floor((options.width - (perLine - 1) * ROW_GAP) / perLine)
  local pickedLine, pickedPlace
  for first = 1, #ids, perLine do
    local tiles = {}
    for i = first, math.min(first + perLine - 1, #ids) do
      tiles[#tiles + 1] = ModTile({kind = options.kind, modId = ids[i], colorCount = options.colorCount, width = tileWidth,
                                   isPicked = ids[i] == pickedId,
                                   onPick = function(tile, isSuperSelect)
                                     options.onPick(tile.modId, isSuperSelect)
                                   end})
      if ids[i] == pickedId then
        pickedLine, pickedPlace = #items + 1, #tiles
      end
    end
    local row = ui.ButtonRowMenuItem.createWrapping(tiles, 1, function(place)
      self:selectPlaceInEveryLine(place)
    end)
    row:setLayoutRule("wraps", nil)
    row:setLayoutRule("padding", nil)
    self.tileLines[#self.tileLines + 1] = {row = row, tiles = tiles}
    items[#items + 1] = row
  end
  if pickedPlace then
    self:selectPlaceInEveryLine(pickedPlace)
  end
  return pickedLine
end

-- Moves the selection of every line of tiles to the place, or to its last tile for a shorter line, so up and down stay in a column
---@param place integer
function ModPickerPage:selectPlaceInEveryLine(place)
  if self.isMovingLines then
    return
  end
  self.isMovingLines = true
  for _, line in ipairs(self.tileLines) do
    local placeInLine = math.min(place, #line.tiles)
    if line.row.selectedButtonIndex ~= placeInLine then
      line.row:selectButton(placeInLine)
    end
  end
  self.isMovingLines = false
end

---@return boolean
function ModPickerPage:hasSuperSelect()
  if self.options.kind ~= PickableMods.character then
    return false
  end
  return tableUtils.trueForAny(self.options.folder.modIds, function(id)
    return characters[id]:canSuperSelect()
  end)
end

---@return ModTile? # the tile the selection is on, nil while it is on a folder's row
function ModPickerPage:getSelectedTile()
  local item = self.menu.menuItems[self.menu.selectedIndex]
  for _, line in ipairs(self.tileLines) do
    if line.row == item then
      return line.tiles[line.row.selectedButtonIndex]
    end
  end
end

-- Puts the selection on the mod or folder it is on in another page of the same folder, whose lines may hold more or fewer tiles
---@param page ModPickerPage
function ModPickerPage:selectSameAs(page)
  local selectedTile = page:getSelectedTile()
  if not selectedTile then
    self.menu:setSelectedIndex(page.menu.selectedIndex)
    return
  end
  for _, line in ipairs(self.tileLines) do
    for place, tile in ipairs(line.tiles) do
      if tile.modId == selectedTile.modId then
        self.menu:setSelectedIndex(tableUtils.indexOf(self.menu.menuItems, line.row))
        line.row:selectButton(place)
      end
    end
  end
end

---@param character Character
---@return string # localization key of what holding the character brings
local function getSuperSelectText(character)
  local hasStage = character.stage ~= nil and stages[character.stage] ~= nil
  local hasPanels = character.panels ~= nil and panels[character.panels] ~= nil
  if hasStage and hasPanels then
    return "ss_super_select_both"
  end
  return hasStage and "ss_super_select_stage" or "ss_super_select_panels"
end

-- Shows what holding the selected character does and how far the hold has come, keeping the prompt's room for a character
-- without a super select
function ModPickerPage:refreshPrompt()
  local prompt = self.prompt
  if not prompt then
    return
  end
  local tile = self:getSelectedTile()
  if tile ~= self.promptedTile then
    self.promptedTile = tile
    if tile and tile.superSelectImage then
      prompt.label:setText(getSuperSelectText(characters[tile.modId]))
      prompt:setVisibility(true)
    else
      prompt:setVisibility(false)
    end
  end
  if tile then
    prompt.progress = tile:getSuperSelectProgress()
  end
end

function ModPickerPage:updateSelf()
  self:refreshPrompt()
end

---@param inputSource InputSource
function ModPickerPage:onFocus(inputSource)
  self:focusChild(self.menu, inputSource)
end

function ModPickerPage:back()
  self:playCancelSfx()
  self.options.onBack()
end

return ModPickerPage
