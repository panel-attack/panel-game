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
-- side or a popup picker. A row's item shows the setting as it is when the item is made, and moving the control sets it.
local SettingRows = {}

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

-- Returns a row turning something on or off with a switch
---@param title string localization key of the row's title
---@param isOn fun(): boolean whether the switch shows on
---@param setOn fun(isOn: boolean)
---@return MenuRow
function SettingRows.createSwitchRow(title, isOn, setOn)
  return {title = title, createItem = function(options)
    ---@cast options SwitchMenuItemOptions
    options.switch = MenuSwitch({startValue = isOn(), onValueChange = function(switch, value)
      setOn(value)
    end})
    return SwitchMenuItem(options)
  end}
end

-- Returns a row turning the config field on or off with a switch
---@param title string localization key of the row's title
---@param field string
---@param onChange fun(value: boolean)? called after the field changed
---@return MenuRow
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
---@return MenuRow
function SettingRows.createSliderRow(title, range, getAmount, setAmount, onActivate)
  return {title = title, createItem = function(options)
    ---@cast options SliderMenuItemOptions
    options.slider = MenuSlider({min = range.min, max = range.max, tickAmount = range.tickAmount,
                                 onlyChangeOnRelease = range.onlyChangeOnRelease, formatValue = range.formatValue,
                                 value = getAmount(),
                                 onValueChange = function(slider)
                                   setAmount(slider.value)
                                 end})
    options.onActivate = onActivate
    return SliderMenuItem(options)
  end}
end

-- Returns a row setting the config field to an amount from 0 to 100 with a slider
---@param title string localization key of the row's title
---@param field string
---@param onChange fun(amount: number)? called after the field changed
---@return MenuRow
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
---@return MenuRow
function SettingRows.createButtonGroupRow(title, choices, getValue, setValue)
  return {title = title, createItem = function(options)
    ---@cast options ButtonGroupMenuItemOptions
    local buttons, values = {}, {}
    for i, choice in ipairs(choices) do
      buttons[i] = MenuButtonGroupChoice({text = choice.text, translate = choice.translate, onClick = function() end})
      values[i] = choice.value
    end
    options.buttonGroup = MenuButtonGroup({buttons = buttons, values = values, selectedIndex = tableUtils.indexOf(values, getValue()),
                                           onChange = function(group, value)
                                             group:playMoveSfx()
                                             setValue(value, group)
                                           end})
    return ButtonGroupMenuItem(options)
  end}
end

-- Returns a row picking one of a list of choices with a popup picker, which takes little room whatever the choices' names;
-- a pick plays the move sound alone
---@param title string localization key of the row's title
---@param choices SettingChoice[] the choices, read each time the row's item is made
---@param getValue fun(): any the value of the choice picked
---@param setValue fun(value: any)
---@return MenuRow
function SettingRows.createPickerRow(title, choices, getValue, setValue)
  return {title = title, createItem = function(options)
    ---@cast options PopupPickerMenuItemOptions
    local names, values = SettingRows.splitChoices(choices)
    options.picker = PopupPicker({choices = names, values = values, selectedIndex = tableUtils.indexOf(values, getValue()),
                                  onChange = function(picker, value)
                                    picker:playMoveSfx()
                                    setValue(value)
                                  end})
    return PopupPickerMenuItem(options)
  end}
end

-- Returns a row picking the config field's value from a list of choices with a popup picker
---@param title string localization key of the row's title
---@param field string
---@param choices SettingChoice[]
---@param onChange fun(value: any)? called after the field changed
---@return MenuRow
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
