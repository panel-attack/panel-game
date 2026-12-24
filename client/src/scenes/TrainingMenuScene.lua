local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local CharacterSelectVsSelfScene = require("client.src.scenes.CharacterSelectVsSelfScene")
local GameModes = require("common.data.GameModes")
local GameBaseScene = require("client.src.scenes.GameBaseScene")
local save = require("client.src.save")
local InputSource = require("client.src.input.InputSource")
local TrainingPatternCard = require("client.src.scenes.components.TrainingPatternCard")
local TrainingPatternPicture = require("client.src.scenes.components.TrainingPatternPicture")

local BASIC_BLOCK_COUNT = 50
local BASIC_DELAY_BEFORE_START = 150
local BASIC_DELAY_BEFORE_REPEAT = 900
local CUSTOM_PATTERN_INDEX = 1
local COMBO_STORM_PATTERN_INDEX = 2
local MOST_CUSTOM_HEIGHT = 99

-- Returns the attack settings of a basic pattern: blocks of the size, one a frame
---@param width integer
---@param height integer
---@return table
local function createBasicAttackSettings(width, height)
  local attackPatterns = {}
  for i = 1, BASIC_BLOCK_COUNT do
    attackPatterns[i] = {width = width, height = height, startTime = i, metal = false, chain = false, endsChain = false}
  end
  return {delayBeforeStart = BASIC_DELAY_BEFORE_START, delayBeforeRepeat = BASIC_DELAY_BEFORE_REPEAT, attackPatterns = attackPatterns}
end

-- One of the garbage patterns Training offers
---@class TrainingPattern
---@field name string localization key of its name, or the name itself when translate is false
---@field translate boolean
---@field attackSettings table? the attack engine's settings it sends, nil for Custom, whose blocks are the sliders' size

-- Picks the garbage a training game sends, under a card showing it: a built in pattern, an attack file of the save's training
-- folder, or Custom blocks of the size on the sliders. It opens on Combo Storm. Go goes on to character select.
---@class TrainingMenuScene : Scene
---@field patterns TrainingPattern[] Custom, the built in patterns, then the attack files
---@field patternIndex integer the picked pattern's place in the patterns
---@field width integer the width of Custom's blocks, the picked pattern's when its blocks are all one size
---@field height integer the height of Custom's blocks, the picked pattern's when its blocks are all one size
---@field card TrainingPatternCard
---@field patternRow MenuRow
---@field sizeRows MenuRow[] the width and height rows, set back while Custom isn't picked
---@field page MenuPage
---@field menuRows MenuRows
local TrainingMenuScene = class(
  function(self, sceneParams)
    self:setMenuBackground()
    self.music = "inherit"
    self.patternIndex = COMBO_STORM_PATTERN_INDEX
    self.width = 1
    self.height = 1
    self:load(sceneParams)
  end,
  Scene
)

TrainingMenuScene.name = "TrainingMenuScene"

-- Starts training with the attack settings, returning the character select it goes on to, nil when the battle room couldn't be
-- made
---@param attackSettings table
---@return Scene?
function TrainingMenuScene:createCharacterSelect(attackSettings)
  GAME.battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_TRAINING), GameBaseScene)
  if GAME.battleRoom then
    GAME.localPlayer:setAttackEngineSettings(attackSettings)
    return CharacterSelectVsSelfScene({battleRoom = GAME.battleRoom})
  end
end

---@return table # the attack settings of the picked pattern, Custom's made from the sliders' size
function TrainingMenuScene:getPickedAttackSettings()
  return self.patterns[self.patternIndex].attackSettings or createBasicAttackSettings(self.width, self.height)
end

-- Shows the pattern at the index on the card, Custom with the sliders' size
---@param index integer
function TrainingMenuScene:showPattern(index)
  local pattern = self.patterns[index]
  local attackSettings = pattern.attackSettings or createBasicAttackSettings(self.width, self.height)
  self.card:showPattern(pattern.name, pattern.translate, attackSettings)
end

-- Sets Custom's size to the size of the pattern's blocks when they are all one size, so Custom starts from it
---@param index integer
function TrainingMenuScene:takeBlockSizeOf(index)
  local attackSettings = self.patterns[index].attackSettings
  if attackSettings then
    local width, height = TrainingPatternCard.getOneBlockSize(attackSettings.attackPatterns)
    if width then
      self.width = width
      self.height = math.min(height, MOST_CUSTOM_HEIGHT)
    end
  end
end

-- Picks the pattern at the index, showing it on the pattern row, the card and the sliders, and setting the size rows back
-- unless it is Custom
---@param index integer
function TrainingMenuScene:pickPattern(index)
  self.patternIndex = index
  self:takeBlockSizeOf(index)
  self.menuRows:findItem(self.patternRow).picker:setSelectedIndex(index)
  for i, field in ipairs({"width", "height"}) do
    local item = self.menuRows:findItem(self.sizeRows[i])
    item.slider:setValue(self[field])
    item:setSetBack(index ~= CUSTOM_PATTERN_INDEX)
  end
  self:showPattern(self.patternIndex)
end

-- Returns the row of a slider setting the size of Custom's blocks, which picks Custom when the player moves it and is set back
-- while another pattern is picked
---@param title string
---@param field "width"|"height"
---@param most integer
---@return MenuRow
function TrainingMenuScene:createSizeRow(title, field, most)
  local row = ui.SettingRows.createSliderRow(title, {min = 1, max = most, tickAmount = 1}, function()
    return self[field]
  end, function(size)
    local isPlayersMove = size ~= self[field]
    if isPlayersMove then
      self[field] = size
      self:pickPattern(CUSTOM_PATTERN_INDEX)
    end
  end)
  local createSliderItem = row.createItem
  row.createItem = function(options)
    options.isSetBack = self.patternIndex ~= CUSTOM_PATTERN_INDEX
    return createSliderItem(options)
  end
  return row
end

-- Returns the name to sort an attack file by: lower case, each number padded to 20 digits so challenge-1-2 sorts before
-- challenge-1-10
---@param name string
---@return string
local function getSortName(name)
  return (name:lower():gsub("%d+", function(digits)
    return string.rep("0", 20 - #digits) .. digits
  end))
end

-- Returns Custom, the built in patterns and the attack files of the save's training folder by name, numbers in order
---@return TrainingPattern[]
local function readPatterns()
  local attackFiles = save.readAttackFiles("training")
  table.sort(attackFiles, function(a, b)
    local aSortName, bSortName = getSortName(a.name), getSortName(b.name)
    if aSortName ~= bSortName then
      return aSortName < bSortName
    end
    return a.name < b.name
  end)
  local patterns = {
    {name = "training_custom", translate = true},
    {name = "combo_storm", translate = true, attackSettings = createBasicAttackSettings(4, 1)},
    {name = "factory", translate = true, attackSettings = createBasicAttackSettings(6, 2)},
    {name = "large_garbage", translate = true, attackSettings = createBasicAttackSettings(6, 12)},
  }
  for _, attackFile in ipairs(attackFiles) do
    patterns[#patterns + 1] = {name = attackFile.name, translate = false, attackSettings = attackFile}
  end
  return patterns
end

function TrainingMenuScene:load(sceneParams)
  self.patterns = readPatterns()
  self:takeBlockSizeOf(self.patternIndex)
  local choices = {}
  for i, pattern in ipairs(self.patterns) do
    choices[i] = {value = i, text = pattern.name, translate = pattern.translate}
  end
  self.patternRow = ui.SettingRows.createPickerRow("training_garbage_pattern", choices, function()
    return self.patternIndex
  end, function(index)
    self:pickPattern(index)
  end)
  local createPickerItem = self.patternRow.createItem
  self.patternRow.createItem = function(options)
    local item = createPickerItem(options)
    -- the card shows each pattern the open list highlights, so it can be seen before it is picked
    item.picker.onHighlight = function(_, index)
      self:showPattern(index)
    end
    return item
  end
  self.sizeRows = {self:createSizeRow("width", "width", TrainingPatternPicture.BOARD_COLUMNS),
                   self:createSizeRow("height", "height", MOST_CUSTOM_HEIGHT)}
  self.card = TrainingPatternCard({})
  self:showPattern(self.patternIndex)

  self.menuRows = ui.MenuRows({card = self.card, rows = {
    self.patternRow,
    self.sizeRows[1],
    self.sizeRows[2],
    {title = "go_", opens = function()
      return self:createCharacterSelect(self:getPickedAttackSettings())
    end},
  }})
  self.page = ui.MenuPage({content = self.menuRows, onBack = function()
    GAME.navigationStack:pop()
  end})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)
end

---@return string
function TrainingMenuScene:getTitle()
  return loc("menu_training")
end

-- Writes the card's size again in the new language along with the other texts
function TrainingMenuScene:refreshLocalization()
  self:showPattern(self.patternIndex)
  Scene.refreshLocalization(self)
end

return TrainingMenuScene
