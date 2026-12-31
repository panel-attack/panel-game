local consts = require("common.engine.consts")
local utf8 = require("common.lib.utf8Additions")

-- Represents an encoding scheme that saves a panel column, row, and raise data into a single unicode character
-- so it can be somewhat understood in the replay file and easy to trasmit over the network.
local TouchDataEncoding = {}

-- Start at a unicode point that is mostly printable characters that are distinguishable
local START_LATIN_NUMBER = 256

-- Given a stack width and number, returns which panel it is in the stack, left to right, bottom to top
local function panelNumberToRowAndCol(num, width)
  if num == 0 then
    return 0,0
  end
  local row = math.floor((num - 1) / width) + 1
  local column =  num - ((row - 1) * width)

  return row, column
end

-- Given an encoded latin unicode character, decodes it back into a raise, column, and row
function TouchDataEncoding.latinStringToTouchData(latinString, width)
  local raise = false
  local row = 0
  local column = 0
  local codePoint = 0
  for p, c in utf8.codes(latinString) do
    codePoint = c - START_LATIN_NUMBER
    break
  end

  if codePoint > 0 then
    if codePoint % 2 == 1 then
      raise = true
    end
    local panelNumber = math.floor(codePoint / 2)

    row, column = panelNumberToRowAndCol(panelNumber, width)
  end
  return raise, row, column
end

-- Given a raise, column and row, encodes it as a single latin unicode character
function TouchDataEncoding.touchDataToLatinString(raise, row, column, width)
  local codePoint = ((raise and 1) or 0)
  if row ~= 0 or column ~= 0 then
    local panelNumber = ((row - 1) * width) + column
    codePoint = codePoint + panelNumber * 2
  end
  codePoint = codePoint + START_LATIN_NUMBER
  local result = utf8.char(codePoint)
  return result
end

TouchDataEncoding.idle = TouchDataEncoding.touchDataToLatinString(false, 0, 0, consts.STACK_WIDTH)

-- Creates the set of inputs that touches of a full size stack can make
---@return table<string, boolean>
local function createValidInputs()
  local validInputs = {}
  for _, isRaising in ipairs({true, false}) do
    validInputs[TouchDataEncoding.touchDataToLatinString(isRaising, 0, 0, consts.STACK_WIDTH)] = true
    for row = 1, consts.STACK_HEIGHT do
      for column = 1, consts.STACK_WIDTH do
        validInputs[TouchDataEncoding.touchDataToLatinString(isRaising, row, column, consts.STACK_WIDTH)] = true
      end
    end
  end
  return validInputs
end

local VALID_INPUTS = createValidInputs()

-- Returns if the input is one a touch of the stack can make, which giving up isn't
---@param input string
---@return boolean
function TouchDataEncoding.isValidInput(input)
  return VALID_INPUTS[input] == true
end

return TouchDataEncoding