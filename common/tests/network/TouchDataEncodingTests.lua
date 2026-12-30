local KeyDataEncoding = require("common.data.KeyDataEncoding")

local TouchDataEncoding = require("common.data.TouchDataEncoding")

local function testWithBoardSize(width, height)
  for z = 0, 1 do
    local raise = false
    if z == 1 then
      raise = true
    end
    for column = 1, width do
      for row = 1, height do
        local latinString = TouchDataEncoding.touchDataToLatinString(raise, row, column, width)
        local raise2, row2, column2 = TouchDataEncoding.latinStringToTouchData(latinString, width)
        assert(raise == raise2)
        assert(column == column2)
        assert(row == row2)
      end
    end
  end
end

testWithBoardSize(6, 12)
testWithBoardSize(12, 12)
testWithBoardSize(6, 20)

local function testOnlyInputsATouchCanMakeAreValid()
  assert(TouchDataEncoding.isValidInput(TouchDataEncoding.idle))
  assert(TouchDataEncoding.isValidInput(TouchDataEncoding.touchDataToLatinString(true, 12, 6, 6)))
  assert(not TouchDataEncoding.isValidInput(TouchDataEncoding.touchDataToLatinString(false, 13, 1, 6)), "above the stack")
  for _, input in ipairs({KeyDataEncoding.idle, KeyDataEncoding.giveUp, "\255", ""}) do
    assert(not TouchDataEncoding.isValidInput(input), input)
  end
end

local function testOnlyInputsAControllerCanMakeAreValid()
  assert(KeyDataEncoding.isValidInput(KeyDataEncoding.idle) and KeyDataEncoding.isValidInput("/"))
  for _, input in ipairs({TouchDataEncoding.idle, KeyDataEncoding.giveUp, ",", ""}) do
    assert(not KeyDataEncoding.isValidInput(input), input)
  end
end

testOnlyInputsATouchCanMakeAreValid()
testOnlyInputsAControllerCanMakeAreValid()
