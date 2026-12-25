local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local ModFolderTree = require("client.src.mods.ModFolderTree")
local CharacterLoader = require("client.src.mods.CharacterLoader")
local StageLoader = require("client.src.mods.StageLoader")
local PanelLoader = require("client.src.mods.PanelLoader")

local SHOCK_PANEL_COLOR = 8
local PANEL_GAP = 2

---@param image love.Texture
---@param width number
---@param height number
---@return ImageContainer
local function createPicture(image, width, height)
  return ui.ImageContainer({image = image, layoutRules = {sizing = Layout.fixedSize(width, height)}})
end

-- One of the kinds of mods a player picks for a match: where they are listed, how one is shown and what picking it sets
---@class PickableModKind
---@field title string localization key
---@field settingName "selectedCharacterId"|"selectedStageId"|"panelId" the player setting holding the picked mod's id
---@field changedSignal string the player's signal for a new pick
---@field randomId string? the id of the pick that is random each match, nil for a kind without one
---@field tilesPerLine integer how many tiles a wide column has side by side
---@field tileShape number a tile's height as a share of its width, without its name
---@field picturesPerFolder integer how many of its mods a folder's row shows
---@field getMods fun(): table<string, table> every mod by id
---@field getVisibleIds fun(): string[] the mods offered, in the player's order
---@field getTree fun(): ModFolderTree
---@field createPicture fun(id: string, height: number, colorCount: integer): UiElement its height fixed: the given one, or half of
--- it for panels, which show as many colors and shock
---@field getTilePictureHeight fun(tileWidth: number, colorCount: integer): number the height to give createPicture for a tile
---@field pictureHeightShare number how much of the height createPicture is given its picture takes
---@field pick fun(player: Player, id: string)

---@class PickableMods
local PickableMods = {}

---@type PickableModKind
PickableMods.character = {
  title = "character",
  settingName = "selectedCharacterId",
  changedSignal = "selectedCharacterIdChanged",
  randomId = consts.RANDOM_CHARACTER_SPECIAL_VALUE,
  tilesPerLine = 4,
  tileShape = 1.28,
  picturesPerFolder = 3,
  pictureHeightShare = 1,
  getMods = function()
    return characters
  end,
  getVisibleIds = function()
    return visibleCharacters
  end,
  getTree = function()
    return CharacterLoader.tree
  end,
  createPicture = function(id, height)
    return createPicture(characters[id].images.icon, height, height)
  end,
  getTilePictureHeight = function(tileWidth)
    return tileWidth - 26
  end,
  pick = function(player, id)
    player:setCharacter(id)
  end,
}

---@type PickableModKind
PickableMods.stage = {
  title = "stage",
  settingName = "selectedStageId",
  changedSignal = "selectedStageIdChanged",
  randomId = consts.RANDOM_STAGE_SPECIAL_VALUE,
  tilesPerLine = 3,
  tileShape = 0.82,
  picturesPerFolder = 2,
  pictureHeightShare = 1,
  getMods = function()
    return stages
  end,
  getVisibleIds = function()
    return visibleStages
  end,
  getTree = function()
    return StageLoader.tree
  end,
  createPicture = function(id, height)
    return createPicture(stages[id].images.thumbnail, height * 16 / 9, height)
  end,
  getTilePictureHeight = function(tileWidth)
    return (tileWidth - 22) * 9 / 16
  end,
  pick = function(player, id)
    player:setStage(id)
  end,
}

---@type PickableModKind
PickableMods.panels = {
  title = "panels",
  settingName = "panelId",
  changedSignal = "panelIdChanged",
  tilesPerLine = 2,
  tileShape = 0.42,
  picturesPerFolder = 1,
  pictureHeightShare = 0.5,
  getMods = function()
    return panels
  end,
  getVisibleIds = function()
    return visiblePanels
  end,
  getTree = function()
    return PanelLoader.tree
  end,
  createPicture = function(id, height, colorCount)
    local pictures = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.FIT, vertical = Layout.fixed(height / 2)},
                                                  childGap = PANEL_GAP}})
    local icons = panels[id].displayIcons
    for color = 1, colorCount do
      pictures:addChild(createPicture(icons[color], height / 2, height / 2))
    end
    pictures:addChild(createPicture(icons[SHOCK_PANEL_COLOR], height / 2, height / 2))
    return pictures
  end,
  getTilePictureHeight = function(tileWidth, colorCount)
    local panelCount = colorCount + 1
    local fittingWidth = math.floor((tileWidth - 8 - colorCount * PANEL_GAP) / panelCount)
    return 2 * math.min(28, fittingWidth)
  end,
  pick = function(player, id)
    player:setPanels(id)
  end,
}

-- Returns the mod's name and whether it is a localization key, as random's is
---@param kind PickableModKind
---@param id string
---@return string name
---@return boolean translate
function PickableMods.getName(kind, id)
  local mod = kind.getMods()[id]
  return mod.display_name or mod.name or id, id == kind.randomId
end

-- Picks the mod so many places after the player's pick, random coming before the first and after the last
---@param kind PickableModKind
---@param player Player
---@param offset integer
function PickableMods.step(kind, player, offset)
  local ids = shallowcpy(kind.getVisibleIds())
  if kind.randomId then
    table.insert(ids, 1, kind.randomId)
  end
  local index = tableUtils.indexOf(ids, player.settings[kind.settingName]) or 1
  kind.pick(player, ids[wrap(1, index + offset, #ids)])
end

-- A folder of the mods offered: the mods right in it, then the folders in it
---@class PickableModFolder
---@field node ModFolderNode
---@field modIds string[] the ids of the mods right in the folder
---@field folders PickableModFolder[]
---@field allIds string[] the ids of the mods in it at any depth

-- Returns the folder of the node with only what is offered in it
---@param tree ModFolderTree
---@param node ModFolderNode
---@param isVisible table<string, boolean> whether a mod is offered, by its id
---@return PickableModFolder
local function listFolder(tree, node, isVisible)
  local folder = {node = node, modIds = {}, folders = {}, allIds = {}}
  local function addMod(id)
    folder.modIds[#folder.modIds + 1] = id
    folder.allIds[#folder.allIds + 1] = id
  end
  local mod = node.mod
  if mod and isVisible[mod.id] then
    addMod(mod.id)
  end
  for _, child in ipairs(tree:getOrderedChildren(node)) do
    local childFolder = listFolder(tree, child, isVisible)
    local ids = childFolder.allIds
    if #ids == 1 then
      addMod(ids[1])
    elseif #ids > 1 then
      folder.folders[#folder.folders + 1] = childFolder
      for _, id in ipairs(ids) do
        folder.allIds[#folder.allIds + 1] = id
      end
    end
  end
  return folder
end

-- Returns the folder a picker opens on: the top one, or the first one down that holds more than a single folder
---@param kind PickableModKind
---@return PickableModFolder
function PickableMods.getTopFolder(kind)
  local isVisible = {}
  for _, id in ipairs(kind.getVisibleIds()) do
    isVisible[id] = true
  end
  local tree = kind.getTree()
  local folder = listFolder(tree, tree.root, isVisible)
  while #folder.modIds == 0 and #folder.folders == 1 do
    folder = folder.folders[1]
  end
  return folder
end

-- Returns the folder's name and whether it is a localization key, as the one of the game's own mods is
---@param folder PickableModFolder
---@return string name
---@return boolean translate
function PickableMods.getFolderName(folder)
  if folder.node.key == ModFolderTree.BUILTIN then
    return "mod_manage_builtin", true
  end
  return folder.node.name, false
end

return PickableMods
