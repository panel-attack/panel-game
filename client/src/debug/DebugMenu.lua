local ui = require("client.src.ui")
local DebugSettings = require("client.src.debug.DebugSettings")

local function createDebugSwitch(debugKey)
  return ui.MenuSwitch({
    startValue = DebugSettings.get(debugKey) --[[@as boolean]],
    onValueChange = function(selfElement, value)
      selfElement:playMoveSfx()
      DebugSettings.set(debugKey, value)
    end
  })
end

local function createDebugSlider(debugKey, min, max)
  return ui.MenuSlider({
    min = min,
    max = max,
    value = DebugSettings.get(debugKey) --[[@as number]],
    onValueChange = function(slider)
      DebugSettings.set(debugKey, slider.value)
    end
  })
end

-- Makes the menu rows that change the debug settings
local DebugMenu = {}

-- Returns the menu item changing the debug setting: a switch row for a boolean, a slider row for a number
---@param definition DebugSettingDefinition
---@param options MenuItemOptions the row's options, such as its title
---@return MenuItem
function DebugMenu.createSettingItem(definition, options)
  if definition.type == "boolean" then
    ---@cast options SwitchMenuItemOptions
    options.switch = createDebugSwitch(definition.key)
    return ui.SwitchMenuItem(options)
  else
    ---@cast options SliderMenuItemOptions
    local sliderMin = definition.min or 0
    local sliderMax = definition.max or 100
    options.slider = createDebugSlider(definition.key, sliderMin, sliderMax)
    return ui.SliderMenuItem(options)
  end
end

return DebugMenu
