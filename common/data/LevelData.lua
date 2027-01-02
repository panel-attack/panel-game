--[[
  level data is a data format that determines how a Stack operates
  level data does not cover EVERYTHING about a stack's behaviour (search allowAdjacentColors) - but almost
  level data is also used as an exchange format for server communication
]]--

local class = require("common.lib.class")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local consts = require("common.engine.consts")
require("common.lib.mathExtensions")

local MOST_PANELS_IN_STACK = consts.STACK_WIDTH * consts.STACK_HEIGHT

---@class StopData
---@field formula STOP_FORMULA
---@field comboConstant integer
---@field chainConstant integer
---@field dangerConstant integer
---@field coefficient integer
---@field dangerCoefficient integer
---@field framesBySize StopFramesBySize? Takes the place of the formula for the attacks it lists

-- How many frames of stop time each size of attack gives. Sizes past the end of a list give as much as its last one, and
-- an attack without a list gives what the formula says. Danger is being topped out.
---@class StopFramesBySize
---@field combo integer[]? out of danger, the first is for a combo of 4
---@field chain integer[]? out of danger, the first is for a 2-chain
---@field dangerCombo integer[]? in danger, the first is for a combo of 4
---@field dangerChain integer[]? in danger, the first is for a 2-chain

---@class FrameData
---@field HOVER integer
---@field GARBAGE_HOVER integer
---@field FLASH integer
---@field FACE integer
---@field POP integer


-- How much health each garbage block takes. Sizes past the end of a list take as much as its last one.
---@class GarbageDamage
---@field combo integer[] by the width of the block; a combo that sends several blocks takes health for each
---@field chain integer[] by the height of the block, which is 1 for a 2-chain
---@field metal integer for each block, of which a shock sends one per metal panel past the second

-- What each attack sends. Sizes past the end of a list send as much as its last one.
---@class GarbageSent
---@field combo integer[][] the widths of the blocks each combo sends, each 1 to 6, the first is for a combo of 4
---@field chain integer[] how many rows each link adds to the chain's block, the first is for the 2-chain. A chain without rows sends no block
---@field metal integer[] how many metal blocks a shock sends, the first is for 3 metal panels

---@class LevelData
---@field startingSpeed integer The speed the stack should start at
---@field speedIncreaseMode SPEED_INCREASE_MODE The manner in which speed increases throughout the game
---@field shockFrequency integer How many blocks need to be cleared to queue the next shock panel for panel generation
---@field shockCap integer How many shock panels can be queued at maximum; 0 disables shock blocks
---@field colors integer How many colors are used for panel generation
---@field adjacentDenialFrequency number How frequently horizontally adjacent panels of the same color are rerolled during panel generation
---@field maxHealth integer Unconditional invincibility frames that run out while topped out with no other type of invincibility frames available
---@field raiseKillsWhenToppedOut true? Raising while topped out puts the stack out at once instead of taking 1 health per frame
---@field healthLastsWholeMatch true? Lost health never comes back
---@field garbageDamage GarbageDamage? The health garbage sent to the stack takes, nil if it takes none. With it the stack is out as soon as it has no health left, even during shake time. An idea of Blinzer's
---@field garbageSent GarbageSent? What the stack's attacks send, nil sends what createDefaultGarbageSent says
---@field extraGarbagePercent integer? How much more garbage the stack's attacks add up to, sent as whole rows once there is enough for one, nil for none
---@field stop StopData Dictionary of number values used to award stop time
---@field frameConstants FrameData Dictionary of number values used to determine panel physics 

---@class LevelData
---@overload fun(): LevelData
---normally declaring @type in addition to @class isn't necessary
---we do it here because as an interop format, LevelData is assigned as the metatable in some places
---and LuaLS flags that because it somehow cannot believe LevelData is a table without this declaration
---@type LevelData
local LevelData = class(
function(self)
  -- the initial speed upon match start
  -- defines how many frames it takes to rise one row via the Stack's SPEED_TO_RISE_TIME table
  -- values are only valid within the range of indexes of SPEED_TO_RISE_TIME (so 1 - 99)
  self.startingSpeed = 1
  self.speedIncreaseMode = self.SPEED_INCREASE_MODES.TIME_INTERVAL

  -- how many blocks need to be cleared to queue the next shock panel for panel generation
  self.shockFrequency = 12
  -- how many shock panels can be queued at maximum; 0 disables shock blocks
  self.shockCap = 21

  -- how many colors are used for panel generation
  self.colors = 5
  self.adjacentDenialFrequency = 0

  -- unconditional invincibility frames that run out while topped out with no other type of invincibility frames available
  -- may refill once no longer topped out
  self.maxHealth = 121

  -- the stop table contains constants for calculating the awarded stop time from chains and combos
  self.stop = {
    formula = nil,
    --formula 1 & 2: unconditional constant awarded for any combo while not topped out
    comboConstant = nil,
    --formula 1: unconditional constant awarded for any chain while not topped and any combo while topped out
    --formula 2: unconditional constant awarded for any chain while not topped out
    chainConstant = nil,
    --formula 1: unconditional constant awarded for any chain while topped out
    --formula 2: unconditional costant awarded for any combo or chain while topped out
    dangerConstant = nil,
    --formula 1: additional stoptime is provided upon meeting certain thresholds for chain length / combo size, both regular and topped out
    --formula 2: does not use coefficients
    coefficient = nil,
    --equivalent to coefficient in use but may be different in danger
    dangerCoefficient = nil,
  }

  -- the frameConstants table contains information relevant for panels physics
  self.frameConstants = {
    -- for how long a panel stays above an empty space before falling down
    HOVER = nil,
    -- for how long garbage panels are in hover state after popping
    GARBAGE_HOVER = nil,
    -- for how long panels flash after being matched
    FLASH = nil,
    -- for how long panels show their matched face after completing the flash (before the pop timers of the panels start)
    -- this may not be directly referenced in favor of a MATCH constant that equals FLASH + FACE (the total time a panel stays in matched state)
    FACE = nil,
    -- how long it takes for 1 panel of a match to pop (go from popping to popped)
    POP = nil,
  }
end)

LevelData.TYPE = "LevelData"

-- the mechanism through which speed increases throughout the game
--   mode 1: in constant time intervals
--   mode 2: depending on how many panels were cleared according to the Stack's PANELS_TO_NEXT_SPEED table
---@enum SPEED_INCREASE_MODE
LevelData.SPEED_INCREASE_MODES = {
  TIME_INTERVAL = 1,
  CLEARED_PANEL_COUNT = 2,
}

-- represents the two different ways the Stack may calculate stop time
---@enum STOP_FORMULA
LevelData.STOP_FORMULAS = {
  MODERN = 1,
  CLASSIC = 2,
}

---@param a LevelData
---@param b LevelData
---@return boolean
function LevelData.__eq(a, b)
  return a.colors == b.colors and
         a.adjacentDenialFrequency == b.adjacentDenialFrequency and
         a.maxHealth == b.maxHealth and
         a.raiseKillsWhenToppedOut == b.raiseKillsWhenToppedOut and
         a.healthLastsWholeMatch == b.healthLastsWholeMatch and
         tableUtils.deep_content_equal(a.garbageDamage, b.garbageDamage) and
         tableUtils.deep_content_equal(a.garbageSent, b.garbageSent) and
         a.extraGarbagePercent == b.extraGarbagePercent and
         a.startingSpeed == b.startingSpeed and
         a.speedIncreaseMode == b.speedIncreaseMode and
         a.shockFrequency == b.shockFrequency and
         a.shockCap == b.shockCap and
         a.stop.formula == b.stop.formula and
         a.stop.comboConstant == b.stop.comboConstant and
         a.stop.chainConstant == b.stop.chainConstant and
         a.stop.dangerConstant == b.stop.dangerConstant and
         a.stop.coefficient == b.stop.coefficient and
         a.stop.dangerCoefficient == b.stop.dangerCoefficient and
         tableUtils.deep_content_equal(a.stop.framesBySize, b.stop.framesBySize) and
         a.frameConstants.HOVER == b.frameConstants.HOVER and
         a.frameConstants.GARBAGE_HOVER == b.frameConstants.GARBAGE_HOVER and
         a.frameConstants.FLASH == b.frameConstants.FLASH and
         a.frameConstants.FACE == b.frameConstants.FACE and
         a.frameConstants.POP == b.frameConstants.POP
end

---@param speedIncreaseMode SPEED_INCREASE_MODE
---@return self LevelData the modified LevelData (same object the function was called on)
function LevelData:setSpeedIncreaseMode(speedIncreaseMode)
  if speedIncreaseMode ~= self.SPEED_INCREASE_MODES.TIME_INTERVAL and speedIncreaseMode ~= self.SPEED_INCREASE_MODES.CLEARED_PANEL_COUNT then
    logger.warn("Tried to set invalid speedIncreaseMode " .. tostring(speedIncreaseMode))
  else
    self.speedIncreaseMode = speedIncreaseMode
  end
  return self
end

---@param startingSpeed number the starting speed to use for the stack
function LevelData:setStartingSpeed(startingSpeed)
  if startingSpeed < 0 or startingSpeed > 99 then
    logger.warn("Tried to set invalid starting speed " .. tostring(startingSpeed))
  else
    self.startingSpeed = startingSpeed
  end
  return self
end

function LevelData:setShockFrequency(frequency)
  self.shockFrequency = frequency
  return self
end

function LevelData:setShockCap(cap)
  self.shockCap = cap
  return self
end

function LevelData:setColorCount(colorCount)
  if colorCount < 4 or colorCount > 7 then
    logger.warn("Tried to set invalid color count " .. tostring(colorCount))
  else
    self.colors = colorCount
  end
  return self
end

function LevelData:setAdjacentDenialFrequency(adjacentDenialFrequency)
  if adjacentDenialFrequency < 0 or adjacentDenialFrequency > 1 then
    logger.warn("Tried to set nonsensical adjacent color denial frequency " .. tostring(adjacentDenialFrequency))
  else
    self.adjacentDenialFrequency = adjacentDenialFrequency
  end
  return self
end

function LevelData:setMaxHealth(maxHealth)
  if maxHealth < 1 then
    logger.warn("Tried to set invalid max health " .. tostring(maxHealth))
  else
    self.maxHealth = maxHealth
  end
  return self
end

-- Makes the attacks add up to some times the garbage they send otherwise, to the nearest percent
---@param multiplier number at least 1
---@return LevelData
function LevelData:setAttackMultiplier(multiplier)
  local extraGarbagePercent = math.round((multiplier - 1) * 100)
  if extraGarbagePercent > 0 then
    self.extraGarbagePercent = extraGarbagePercent
  end
  return self
end

-- Returns what a setting has for the size, which is its last value for sizes past the end
---@generic T
---@param valuesBySize T[]
---@param sizeIndex integer 1 for the smallest size the setting has
---@return T
function LevelData.getValueForSize(valuesBySize, sizeIndex)
  return valuesBySize[math.min(sizeIndex, #valuesBySize)]
end

-- Returns if a setting is a list of valid values by size, with at least one
---@param valuesBySize any
---@param isValid fun(value: any): boolean
---@return boolean
local function hasOnlyValidSizes(valuesBySize, isValid)
  if type(valuesBySize) ~= "table" or #valuesBySize == 0 then
    return false
  end
  return tableUtils.trueForAll(valuesBySize, isValid)
end

-- Returns if a setting says in whole numbers how much health each kind of garbage takes
---@param garbageDamage any
---@return boolean
local function isValidGarbageDamage(garbageDamage)
  return type(garbageDamage) == "table"
         and hasOnlyValidSizes(garbageDamage.combo, math.isWholeNumber)
         and hasOnlyValidSizes(garbageDamage.chain, math.isWholeNumber)
         and math.isWholeNumber(garbageDamage.metal)
end

-- Creates what attacks send unless the level data says otherwise
---@return GarbageSent
function LevelData.createDefaultGarbageSent()
  local metal = {}
  for metalPanelCount = 3, MOST_PANELS_IN_STACK do
    metal[metalPanelCount - 2] = metalPanelCount - 2
  end

  local widthsByComboSize = {
    [4] = {3}, [5] = {4}, [6] = {5}, [7] = {6}, [8] = {3, 4}, [9] = {4, 4}, [10] = {5, 5}, [11] = {5, 6}, [12] = {6, 6},
    [13] = {6, 6, 6}, [14] = {6, 6, 6, 6}, [20] = {6, 6, 6, 6, 6, 6}, [27] = {6, 6, 6, 6, 6, 6, 6, 6},
  }
  local combo = {}
  local widths
  for comboSize = 4, 27 do
    widths = widthsByComboSize[comboSize] or widths
    combo[comboSize - 3] = {unpack(widths)}
  end

  return {combo = combo, chain = {1}, metal = metal}
end

-- Returns if a block of garbage can have the width
---@param width any
---@return boolean
local function isValidGarbageWidth(width)
  if not math.isWholeNumber(width) then
    return false
  end
  return width >= 1 and width <= consts.STACK_WIDTH
end

-- Returns if a setting is a list of widths that blocks of garbage can have, which may be empty
---@param widths any
---@return boolean
local function hasOnlyValidGarbageWidths(widths)
  return type(widths) == "table" and tableUtils.trueForAll(widths, isValidGarbageWidth)
end

-- Returns if a setting says for every kind and size of attack what garbage it sends
---@param garbageSent any
---@return boolean
local function isValidGarbageSent(garbageSent)
  return type(garbageSent) == "table"
         and hasOnlyValidSizes(garbageSent.combo, hasOnlyValidGarbageWidths)
         and hasOnlyValidSizes(garbageSent.chain, math.isWholeNumber)
         and hasOnlyValidSizes(garbageSent.metal, math.isWholeNumber)
end

---@param formula STOP_FORMULA
function LevelData:setStopFormula(formula)
  if formula ~= self.STOP_FORMULAS.MODERN and formula ~= self.STOP_FORMULAS.CLASSIC then
    logger.warn("Tried to set invalid stop formula " .. tostring(formula))
  else
    self.stop.formula = formula
  end
  return self
end

function LevelData:setStopComboConstant(comboConstant)
  self.stop.comboConstant = comboConstant
  return self
end

function LevelData:setStopChainConstant(chainConstant)
  self.stop.chainConstant = chainConstant
  return self
end

function LevelData:setStopDangerConstant(dangerConstant)
  self.stop.dangerConstant = dangerConstant
  return self
end

function LevelData:setStopCoefficient(coefficient)
  self.stop.coefficient = coefficient
  return self
end

function LevelData:setStopDangerCoefficient(dangerCoefficient)
  self.stop.dangerCoefficient = dangerCoefficient
  return self
end

-- Returns if a setting is a valid list of stop times by size, or unset so that the formula applies
---@param frames any
---@return boolean
local function isValidStopFrames(frames)
  return frames == nil or hasOnlyValidSizes(frames, math.isWholeNumber)
end

-- Returns if every list of stop times in a setting is valid
---@param framesBySize any
---@return boolean
local function isValidStopFramesBySize(framesBySize)
  return type(framesBySize) == "table"
         and isValidStopFrames(framesBySize.combo)
         and isValidStopFrames(framesBySize.chain)
         and isValidStopFrames(framesBySize.dangerCombo)
         and isValidStopFrames(framesBySize.dangerChain)
end

function LevelData:setHover(hover)
  self.frameConstants.HOVER = hover
  return self
end

function LevelData:setGarbageHover(garbageHover)
  self.frameConstants.GARBAGE_HOVER = garbageHover
  return self
end

function LevelData:setFlash(flash)
  self.frameConstants.FLASH = flash
  return self
end

function LevelData:setFace(face)
  self.frameConstants.FACE = face
  return self
end

function LevelData:setPop(pop)
  self.frameConstants.POP = pop
  return self
end

function LevelData.validate(data)
  if not data.startingSpeed or type(data.startingSpeed) ~= "number" then
    return false
  elseif data.startingSpeed < 0 or data.startingSpeed > 99 then
    return false
  elseif not data.speedIncreaseMode or type(data.speedIncreaseMode) ~= "number" then
    return false
  elseif data.speedIncreaseMode ~= LevelData.SPEED_INCREASE_MODES.TIME_INTERVAL and data.speedIncreaseMode ~= LevelData.SPEED_INCREASE_MODES.CLEARED_PANEL_COUNT then
    return false
  elseif not data.shockCap or type(data.shockCap) ~= "number" then
    return false
  elseif not data.shockFrequency or type(data.shockFrequency) ~= "number" then
    return false
  elseif not data.colors or type(data.colors) ~= "number" then
    return false
  elseif data.colors < 4 or data.colors > 7 then
    return false
  elseif data.adjacentDenialFrequency and (type(data.adjacentDenialFrequency) ~= "number" or data.adjacentDenialFrequency < 0) then
    return false
  elseif not data.maxHealth or type(data.maxHealth) ~= "number" then
    return false
  elseif data.maxHealth < 1 then
    return false
  elseif data.raiseKillsWhenToppedOut ~= nil and data.raiseKillsWhenToppedOut ~= true then
    return false
  elseif data.healthLastsWholeMatch ~= nil and data.healthLastsWholeMatch ~= true then
    return false
  elseif data.garbageDamage ~= nil and not isValidGarbageDamage(data.garbageDamage) then
    return false
  elseif data.garbageSent ~= nil and not isValidGarbageSent(data.garbageSent) then
    return false
  elseif data.extraGarbagePercent ~= nil and not math.isWholeNumber(data.extraGarbagePercent) then
    return false
  elseif not data.stop or type(data.stop) ~= "table" then
    return false
  elseif not data.stop.formula or type(data.stop.formula) ~= "number" then
    return false
  elseif data.stop.formula ~= LevelData.STOP_FORMULAS.CLASSIC and data.stop.formula ~= LevelData.STOP_FORMULAS.MODERN then
    return false
  elseif not data.stop.comboConstant or type(data.stop.comboConstant) ~= "number" then
    return false
  elseif not data.stop.chainConstant or type(data.stop.chainConstant) ~= "number" then
    return false
  elseif not data.stop.dangerConstant or type(data.stop.dangerConstant) ~= "number" then
    return false
  elseif not data.stop.coefficient or type(data.stop.coefficient) ~= "number" then
    return false
  elseif not data.stop.dangerCoefficient or type(data.stop.dangerCoefficient) ~= "number" then
    return false
  elseif not data.stop.comboConstant or type(data.stop.comboConstant) ~= "number" then
    return false
  elseif data.stop.framesBySize ~= nil and not isValidStopFramesBySize(data.stop.framesBySize) then
    return false
  elseif not data.frameConstants or type(data.frameConstants) ~= "table" then
    return false
  elseif not data.frameConstants.HOVER or type(data.frameConstants.HOVER) ~= "number" then
    return false
  -- GARBAGE_HOVER can be nil
  elseif not data.frameConstants.FLASH or type(data.frameConstants.FLASH) ~= "number" then
    return false
  elseif not data.frameConstants.FACE or type(data.frameConstants.FACE) ~= "number" then
    return false
  elseif not data.frameConstants.POP or type(data.frameConstants.POP) ~= "number" then
    return false
  end

  return true
end

return LevelData