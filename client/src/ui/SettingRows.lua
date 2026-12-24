local PATH = (...):gsub('%.[^%.]+$', '')
local MenuSwitch = require(PATH .. ".MenuSwitch")
local SwitchMenuItem = require(PATH .. ".SwitchMenuItem")
local MenuSlider = require(PATH .. ".MenuSlider")
local SliderMenuItem = require(PATH .. ".SliderMenuItem")
local MenuButtonGroup = require(PATH .. ".MenuButtonGroup")
local MenuButtonGroupChoice = require(PATH .. ".MenuButtonGroupChoice")
local ButtonGroupMenuItem = require(PATH .. ".ButtonGroupMenuItem")
local PopupPicker = require(PATH .. ".PopupPicker")
local PopupPickerMenuItem = require(PATH .. ".PopupPickerMenuItem")
local tableUtils = require("common.lib.tableUtils")

-- Makes the rows of a menu page that change a setting with a control at their right: a switch, a slider, a few choices side by
-- side or a popup picker. A row's item shows the setting as it is when the item is made and each time its
-- menu updates the row, and moving the control sets it.
local SettingRows = {}

-- A row whose item sets something with a control
---@class SettingRow : MenuRow
---@field createItem fun(options: MenuItemOptions): MenuItem

-- One of the values a setting row offers, and its name
---@class SettingChoice : ChoiceName
---@field value any the value picking it sets

-- Returns the names and the values of the choices, each in the choices' order
---@param choices SettingChoice[]
---@return ChoiceName[] names
---@return any[] values
function SettingRows.splitChoices(choices)
  local names, values = {}, {}
  for i, choice in ipairs(choices) do
    names[i] = {text = choice.text, translate = choice.translate}
    values[i] = choice.value
  end
  return names, values
end

-- Returns whether the picker offers the choices, in their order
---@param picker PopupPicker
---@param names ChoiceName[]
---@param values any[]
---@return boolean
local function isOffering(picker, names, values)
  if #values ~= #picker.values then
    return false
  end
  for i, name in ipairs(names) do
    local shownName = picker.choiceTexts[i]
    if values[i] ~= picker.values[i] or name.text ~= shownName.text or name.translate ~= shownName.translate then
      return false
    end
  end
  return true
end

-- Returns a row turning something on or off with a switch
---@param title string localization key of the row's title
---@param isOn fun(): boolean whether the switch shows on
---@param setOn fun(isOn: boolean)
---@return SettingRow
function SettingRows.createSwitchRow(title, isOn, setOn)
  return {title = title, createItem = function(options)
    local switch = MenuSwitch({startValue = isOn(), onValueChange = function(switch, value)
      setOn(value)
    end})
    local item = SwitchMenuItem(options, switch)
    item.showSetting = function()
      switch:setValue(isOn())
    end
    return item
  end}
end

-- Returns a row turning the config field on or off with a switch
---@param title string localization key of the row's title
---@param field string
---@param onChange fun(value: boolean)? called after the field changed
---@return SettingRow
function SettingRows.createConfigSwitchRow(title, field, onChange)
  return SettingRows.createSwitchRow(title, function()
    return config[field] == true
  end, function(value)
    config[field] = value
    if onChange then
      onChange(value)
    end
  end)
end

-- Returns a row setting an amount with a slider
---@param title string localization key of the row's title
---@param range SliderControlOptions the slider's min, max, tickAmount, onlyChangeOnRelease and formatValue
---@param getAmount fun(): number the amount the slider shows
---@param setAmount fun(amount: number)
---@param onActivate fun()? what a select or a tap on the row does, nothing when nil
---@return SettingRow
function SettingRows.createSliderRow(title, range, getAmount, setAmount, onActivate)
  return {title = title, createItem = function(options)
    local slider = MenuSlider({min = range.min, max = range.max, tickAmount = range.tickAmount,
                                 onlyChangeOnRelease = range.onlyChangeOnRelease, formatValue = range.formatValue,
                                 value = getAmount(),
                                 onValueChange = function(slider)
                                   setAmount(slider.value)
                                 end})
    local item = SliderMenuItem(options, slider, onActivate)
    item.showSetting = function()
      slider:setValue(getAmount())
    end
    return item
  end}
end

-- Returns a row setting the config field to an amount from 0 to 100 with a slider
---@param title string localization key of the row's title
---@param field string
---@param onChange fun(amount: number)? called after the field changed
---@return SettingRow
function SettingRows.createConfigPercentRow(title, field, onChange)
  return SettingRows.createSliderRow(title, {min = 0, max = 100}, function()
    return config[field] or 0
  end, function(amount)
    config[field] = amount
    if onChange then
      onChange(amount)
    end
  end)
end

-- Returns a row picking one of a few choices laid out side by side; a pick plays the move sound alone
---@param title string localization key of the row's title
---@param choices SettingChoice[] the choices, read each time the row's item is made
---@param getValue fun(): any the value of the choice picked
---@param setValue fun(value: any, group: MenuButtonGroup) called with the group the choice was picked in
---@return SettingRow
function SettingRows.createButtonGroupRow(title, choices, getValue, setValue)
  return {title = title, createItem = function(options)
    local buttons, values = {}, {}
    for i, choice in ipairs(choices) do
      buttons[i] = MenuButtonGroupChoice({text = choice.text, translate = choice.translate, onClick = function() end})
      values[i] = choice.value
    end
    local buttonGroup = MenuButtonGroup({buttons = buttons, values = values, selectedIndex = tableUtils.indexOf(values, getValue()),
                                           onChange = function(group, value)
                                             group:playMoveSfx()
                                             setValue(value, group)
                                           end})
    local item = ButtonGroupMenuItem(options, buttonGroup)
    item.showSetting = function()
      buttonGroup:setSelectedIndex(tableUtils.indexOf(values, getValue()) or 1)
    end
    return item
  end}
end

-- Returns a row picking one of a list of choices with a popup picker, which takes little room whatever the choices' names;
-- a pick plays the move sound alone
---@param title string localization key of the row's title
---@param choices SettingChoice[] the choices, read each time the row's item is made or updated
---@param getValue fun(): any the value of the choice picked
---@param setValue fun(value: any)
---@param onHighlight fun(value: any)? called with the value of each choice the open list highlights, and with the picked one's
--- when it closes
---@return SettingRow
function SettingRows.createPickerRow(title, choices, getValue, setValue, onHighlight)
  return {title = title, createItem = function(options)
    local names, values = SettingRows.splitChoices(choices)
    local picker = PopupPicker({choices = names, values = values, selectedIndex = tableUtils.indexOf(values, getValue()),
                                  onChange = function(picker, value)
                                    picker:playMoveSfx()
                                    setValue(value)
                                  end,
                                  onHighlight = onHighlight and function(picker, value)
                                    onHighlight(value)
                                  end})
    local item = PopupPickerMenuItem(options, picker)
    item.showSetting = function()
      local shownNames, shownValues = SettingRows.splitChoices(choices)
      local index = tableUtils.indexOf(shownValues, getValue()) or 1
      if isOffering(picker, shownNames, shownValues) then
        picker:setSelectedIndex(index)
      else
        picker:setChoices(shownNames, shownValues, index)
      end
    end
    return item
  end}
end

-- Returns a row picking the config field's value from a list of choices with a popup picker
---@param title string localization key of the row's title
---@param field string
---@param choices SettingChoice[]
---@param onChange fun(value: any)? called after the field changed
---@return SettingRow
function SettingRows.createConfigPickerRow(title, field, choices, onChange)
  return SettingRows.createPickerRow(title, choices, function()
    return config[field]
  end, function(value)
    config[field] = value
    if onChange then
      onChange(value)
    end
  end)
end

return SettingRows
