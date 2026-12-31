local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local AttackEngine = require("common.engine.AttackEngine")
local GarbageQueue = require("common.engine.GarbageQueue")
local Stack = require("common.engine.Stack")

local PANEL_SIZE = 20
local BOARD_COLUMNS = 6
local PICTURE_ROWS = 6
local STACK_PANEL_SIZE = 16
local SENT_TO_LANDED_FRAMES = GARBAGE_TRANSIT_TIME + GARBAGE_TELEGRAPH_TIME + 1 + GARBAGE_DELAY_LAND_TIME

-- Returns the local player's character, whose garbage art the picture draws, nil while it isn't loaded
---@return Character?
local function getLoadedPlayerCharacter()
  local character = characters[GAME.localPlayer.settings.characterId]
  if character and character.fullyLoaded then
    return character
  end
  return nil
end

-- A piece of garbage lying on the picture's board
---@class DroppedGarbage
---@field width integer in panels
---@field height integer in panels
---@field column integer its leftmost column, 1 at the left
---@field row integer its bottom row, 1 at the bottom

-- Returns the row a piece of the width dropped at the column comes to rest on, and raises those columns by its height
---@param columnHeights integer[] how many rows each column of the board is filled to, changed
---@param column integer
---@param width integer
---@param height integer
---@return integer row
local function landGarbage(columnHeights, column, width, height)
  local highest = 0
  for c = column, column + width - 1 do
    highest = math.max(highest, columnHeights[c])
  end
  for c = column, column + width - 1 do
    columnHeights[c] = highest + height
  end
  return highest + 1
end

-- A training pattern's first pass of garbage, dropped onto an empty board in the order and columns a stack drops it in,
-- drawn with the local player's character's garbage art in a well drawn from its theme's UI style file.
---@class TrainingPatternPicture : UiElement
---@field pieces DroppedGarbage[] the garbage shown, in the order it dropped
---@overload fun(options: UiElementOptions): TrainingPatternPicture
local TrainingPatternPicture = class(
---@param self TrainingPatternPicture
---@param options UiElementOptions
function(self, options)
  self:setLayoutRule("sizing", Layout.fixedSize(PANEL_SIZE * BOARD_COLUMNS, PANEL_SIZE * PICTURE_ROWS))
  self.pieces = {}
end, ui.UiElement)

TrainingPatternPicture.TYPE = "TrainingPatternPicture"
TrainingPatternPicture.uiStyle = "TrainingPatternPicture"
TrainingPatternPicture.BOARD_COLUMNS = BOARD_COLUMNS

-- Returns the garbage the attack settings send in their first pass, dropped on an empty board as a stack drops it: in the order
-- the attack engine and the garbage queues deliver it, each piece at the next of its width's drop columns. The first piece is
-- always shown; the rest stop before the first that would reach above the picture's rows.
---@param attackSettings table the attack engine's settings, see docs/training.txt
---@return DroppedGarbage[]
function TrainingPatternPicture.dropFirstGarbage(attackSettings)
  local outgoing = GarbageQueue()
  local attackEngine = AttackEngine({
    delayBeforeStart = attackSettings.delayBeforeStart,
    delayBeforeRepeat = attackSettings.delayBeforeRepeat,
    disableQueueLimit = attackSettings.disableQueueLimit,
    mergeComboMetalQueue = attackSettings.mergeComboMetalQueue,
    attackPatterns = attackSettings.attackPatterns,
    countdownAdjusted = true,
  }, outgoing)
  local incoming = GarbageQueue()
  local lastSendTime = 0
  for _, attackPattern in ipairs(attackEngine.attackPatterns) do
    lastSendTime = math.max(lastSendTime, attackPattern.startTime)
  end
  local columnHeights = {}
  local dropColumnIndexes = {}
  for i = 1, BOARD_COLUMNS do
    columnHeights[i] = 0
    dropColumnIndexes[i] = 1
  end
  local pieces = {}
  for clock = 0, lastSendTime + SENT_TO_LANDED_FRAMES do
    if clock <= lastSendTime then
      attackEngine:run()
    end
    outgoing:processStagedGarbageForClock(clock)
    if outgoing:getOldestFinishedTransitTime() == clock then
      incoming:pushTable(outgoing.garbageInTransit[clock])
      outgoing:removeTransit(clock)
    end
    while incoming:len() > 0 do
      local garbage = incoming:pop()
      local column = Stack.takeGarbageDropColumn(Stack.GARBAGE_DROP_COLUMNS, dropColumnIndexes, garbage.width)
      local row = landGarbage(columnHeights, column, garbage.width, garbage.height)
      if #pieces > 0 and row + garbage.height - 1 > PICTURE_ROWS then
        return pieces
      end
      pieces[#pieces + 1] = {width = garbage.width, height = garbage.height, column = column, row = row}
    end
  end
  return pieces
end

-- Shows the garbage the attack settings send first, dropped
---@param attackSettings table the attack engine's settings, see docs/training.txt
function TrainingPatternPicture:showAttackSettings(attackSettings)
  self.pieces = TrainingPatternPicture.dropFirstGarbage(attackSettings)
end

-- Draws the well, then each piece where it lies with the character's art through the code the stack draws garbage with, the
-- part of a piece above the picture's rows left out
function TrainingPatternPicture:drawSelf()
  self:drawUIStyle()
  local character = getLoadedPlayerCharacter()
  if not character then
    return
  end
  local panelSize = self.layoutRect.width / BOARD_COLUMNS
  local scale = panelSize / STACK_PANEL_SIZE
  for _, piece in ipairs(self.pieces) do
    local shownHeight = math.min(piece.height, PICTURE_ROWS - piece.row + 1)
    local left = (piece.column - 1) * panelSize
    local top = (PICTURE_ROWS - piece.row + 1 - shownHeight) * panelSize
    character:drawGarbage(left / scale, top / scale, piece.width, shownHeight, scale)
  end
end

return TrainingPatternPicture
