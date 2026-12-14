local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local TrainingPatternPicture = require("client.src.scenes.components.TrainingPatternPicture")

local HEADER_GAP = 20
local GROWING_WIDTH_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}

-- Returns the width and height in panels of the garbage the attack file's entry sends: a chain's grows across the board to as
-- many rows as it has links
---@param entry table an entry of an attack file's attackPatterns
---@return integer width
---@return integer height
local function getBlockSize(entry)
  if type(entry.chain) == "table" then
    return TrainingPatternPicture.BOARD_COLUMNS, #entry.chain
  elseif entry.chain then
    return TrainingPatternPicture.BOARD_COLUMNS, entry.height
  end
  return entry.width, entry.height or 1
end

-- The card over Training's rows: the picked garbage pattern's first garbage dropped on a board in the game's garbage art, the
-- pattern's name and its blocks' size.
---@class TrainingPatternCard : MenuCard
---@field picture TrainingPatternPicture
---@field smallLabel Label
---@field heading Label the pattern's name
---@field sizeTile MenuCardTile
---@overload fun(options: UiElementOptions): TrainingPatternCard
local TrainingPatternCard = class(
---@param self TrainingPatternCard
---@param options UiElementOptions
function(self, options)
  self.picture = TrainingPatternPicture({})
  self.smallLabel = ui.MenuCard.createSmallLabel({text = "training_garbage_pattern"})
  self.heading = ui.MenuCard.createHeading({text = "", translate = false})
  local names = ui.UiElement({layoutRules = {layoutDirection = "topToBottom", sizing = GROWING_WIDTH_SIZING}})
  names:addChild(self.smallLabel)
  names:addChild(self.heading)
  local header = ui.UiElement({layoutRules = {sizing = GROWING_WIDTH_SIZING, childGap = HEADER_GAP,
                                              childAlignment = Layout.CENTER_VERTICALLY}})
  header:addChild(self.picture)
  header:addChild(names)
  self.sizeTile = ui.MenuCardTile({caption = "training_size", value = ""})
  self:addChild(header)
  self:addChild(ui.MenuCard.createTileRow({self.sizeTile}))
end, ui.MenuCard)

TrainingPatternCard.TYPE = "TrainingPatternCard"

-- Returns the width and height in panels every block of the attack settings has, nil when they aren't all one size
---@param attackPatterns table[] the attack settings' attackPatterns
---@return integer? width
---@return integer? height
function TrainingPatternCard.getOneBlockSize(attackPatterns)
  local oneWidth, oneHeight
  for _, entry in ipairs(attackPatterns) do
    local width, height = getBlockSize(entry)
    if oneWidth and (width ~= oneWidth or height ~= oneHeight) then
      return nil
    end
    oneWidth, oneHeight = width, height
  end
  return oneWidth, oneHeight
end

-- Shows the pattern
---@param name string localization key of the pattern's name, or the name itself when translate is false
---@param translate boolean
---@param attackSettings table the attack engine's settings the pattern sends, see docs/training.txt
function TrainingPatternCard:showPattern(name, translate, attackSettings)
  local attackPatterns = attackSettings.attackPatterns
  self.heading:setText(name, nil, translate)
  self.picture:showAttackSettings(attackSettings)
  local width, height = TrainingPatternCard.getOneBlockSize(attackPatterns)
  self.sizeTile:setValue(width and (width .. " × " .. height) or loc("training_size_mixed"))
end

return TrainingPatternCard
