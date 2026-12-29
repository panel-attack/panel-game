local class = require("common.lib.class")
local ui = require("client.src.ui")

local LENGTH_LIMIT = 30

---@class ReplaySearchFieldOptions
---@field subtitle string? localization key of the line under its title
---@field typingHintActions HintAction[]
---@field suggestionList FieldSuggestionList? what its text could be, listed under it while it is typed into
---@field onTextChange fun()

-- The row of a search's menu with the field its names are typed into. What return or escape asks for waits for the menu's update, so
-- the press of the same key doesn't reach the menu.
---@class ReplaySearchField
---@field field InputField
---@field row ReplayBrowserRow
---@field pressedKey ("return"|"escape")?
---@overload fun(options: ReplaySearchFieldOptions): ReplaySearchField
local ReplaySearchField = class(
---@param self ReplaySearchField
---@param options ReplaySearchFieldOptions
function(self, options)
  self.field = ui.InputField({charLimit = LENGTH_LIMIT, filter = ui.InputField.Filter.NONE, onValueChange = options.onTextChange,
                              onConfirm = function()
                                self.pressedKey = "return"
                              end,
                              onCancel = function()
                                self.pressedKey = "escape"
                              end})
  self.row = {title = "rp_filter", subtitle = options.subtitle, translate = true, createItem = function(itemOptions)
    ---@cast itemOptions FieldMenuItemOptions
    itemOptions.field = self.field
    itemOptions.typingHintActions = options.typingHintActions
    itemOptions.suggestionList = options.suggestionList
    return ui.FieldMenuItem(itemOptions)
  end}
end)

---@return string # the text typed without the spaces around it
function ReplaySearchField:getText()
  return self.field.value:match("^%s*(.-)%s*$")
end

-- Stops typing once return or escape was pressed
---@return ("return"|"escape")? # the key pressed
function ReplaySearchField:takePressedKey()
  local pressedKey = self.pressedKey
  self.pressedKey = nil
  if pressedKey then
    self.field:stopEditing()
  end
  return pressedKey
end

return ReplaySearchField
