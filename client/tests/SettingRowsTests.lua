local SettingRows = require("client.src.ui.SettingRows")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

-- Runs the test with the theme's validation and move sounds recorded instead of played
---@param testFunction fun(sounds: string[])
local function withSoundsRecorded(testFunction)
  local theme = GAME.theme
  local playValidationSfx, playMoveSfx = rawget(theme, "playValidationSfx"), rawget(theme, "playMoveSfx")
  local sounds = {}
  rawset(theme, "playValidationSfx", function()
    sounds[#sounds + 1] = "validation"
  end)
  rawset(theme, "playMoveSfx", function()
    sounds[#sounds + 1] = "move"
  end)
  local ok, err = pcall(testFunction, sounds)
  rawset(theme, "playValidationSfx", playValidationSfx)
  rawset(theme, "playMoveSfx", playMoveSfx)
  assert(ok, err)
end

-- Picking a choice of a button group row, by clicking it or by left and right, plays the move sound alone
local function testPickingAButtonGroupChoicePlaysOnlyTheMoveSound()
  withSoundsRecorded(function(sounds)
    local picked
    local row = SettingRows.createButtonGroupRow("Size", {{value = 1, text = "Small", translate = false},
                                                          {value = 2, text = "Large", translate = false}}, function()
      return 1
    end, function(value)
      picked = value
    end)
    local item = row.createItem({title = row.title, translate = false})
    ---@cast item ButtonGroupMenuItem
    item.buttonGroup.buttons[2]:onClick(nil, 0)
    assertEqual(picked, 2, "The value picked by a click")
    item.buttonGroup:choose(1)
    assertEqual(picked, 1, "The value picked by a press")
    assertEqual(table.concat(sounds, ","), "move,move", "The sounds the picks played")
  end)
  logger.trace("passed test testPickingAButtonGroupChoicePlaysOnlyTheMoveSound")
end

-- Picking a choice of a popup picker row, from its list or by left and right, plays the move sound alone
local function testPickingAPopupPickerChoicePlaysOnlyTheMoveSound()
  withSoundsRecorded(function(sounds)
    local picked
    local choices = {{value = "stage", text = "Stage", translate = false}, {value = "characters", text = "Characters", translate = false}}
    local row = SettingRows.createPickerRow("Music from", choices, function()
      return "stage"
    end, function(value)
      picked = value
    end)
    local item = row.createItem({title = row.title, translate = false})
    ---@cast item PopupPickerMenuItem
    assertEqual(item:getControl(), item.picker, "The row's control")
    assertEqual(item.picker.value, "stage", "The value the picker starts on")
    item.picker:pick(2)
    assertEqual(picked, "characters", "The value picked from the list")
    item.picker:step(-1)
    assertEqual(picked, "stage", "The value picked by a press")
    assertEqual(table.concat(sounds, ","), "move,move", "The sounds the picks played")
  end)
  logger.trace("passed test testPickingAPopupPickerChoicePlaysOnlyTheMoveSound")
end

logger.info("running SettingRowsTests")
testPickingAButtonGroupChoicePlaysOnlyTheMoveSound()
testPickingAPopupPickerChoicePlaysOnlyTheMoveSound()
