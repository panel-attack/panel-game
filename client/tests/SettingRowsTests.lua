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

-- A row's item shows the setting again after something other than its control changed it
local function testShowingTheSettingAgainFollowsAChangeMadeElsewhere()
  local isOn, amount, size = false, 10, 1
  local choices = {{value = 1, text = "Small", translate = false}, {value = 2, text = "Large", translate = false}}
  local function getSize()
    return size
  end
  local function ignoreChange()
  end
  local options = {title = "Setting", translate = false}
  local switchItem = SettingRows.createSwitchRow("Setting", function()
    return isOn
  end, ignoreChange).createItem(options)
  local sliderItem = SettingRows.createSliderRow("Setting", {min = 0, max = 100}, function()
    return amount
  end, ignoreChange).createItem(options)
  local groupItem = SettingRows.createButtonGroupRow("Setting", choices, getSize, ignoreChange).createItem(options)
  local pickerItem = SettingRows.createPickerRow("Setting", choices, getSize, ignoreChange).createItem(options)

  isOn, amount, size = true, 60, 2
  for _, item in ipairs({switchItem, sliderItem, groupItem, pickerItem}) do
    item:showSetting()
  end
  assertEqual(switchItem.switch.value, true, "The switch")
  assertEqual(sliderItem.slider.value, 60, "The slider")
  assertEqual(groupItem.buttonGroup.value, 2, "The button group")
  assertEqual(pickerItem.picker.value, 2, "The picker")
  logger.trace("passed test testShowingTheSettingAgainFollowsAChangeMadeElsewhere")
end

-- A picker keeps its open list while its choices stay the same, and offers the new ones once they changed
local function testShowingAPickersSettingAgainRemakesOnlyChangedChoices()
  local choices = {{value = "a.wav", text = "a.wav", translate = false}, {value = "b.wav", text = "b.wav", translate = false}}
  local picked = "a.wav"
  local item = SettingRows.createPickerRow("Sound", choices, function()
    return picked
  end, function() end).createItem({title = "Sound", translate = false})
  local shownChoices = item.picker.choices
  item:showSetting()
  assert(item.picker.choices == shownChoices, "the same choices keep their buttons")

  choices[1] = {value = "c.wav", text = "c.wav", translate = false}
  picked = "c.wav"
  item:showSetting()
  assertEqual(item.picker.value, "c.wav", "The value picked from the changed choices")
  assertEqual(item.picker.choiceTexts[1].text, "c.wav", "The name of the changed choice")
  logger.trace("passed test testShowingAPickersSettingAgainRemakesOnlyChangedChoices")
end

logger.info("running SettingRowsTests")
testShowingTheSettingAgainFollowsAChangeMadeElsewhere()
testShowingAPickersSettingAgainRemakesOnlyChangedChoices()
testPickingAButtonGroupChoicePlaysOnlyTheMoveSound()
testPickingAPopupPickerChoicePlaysOnlyTheMoveSound()
