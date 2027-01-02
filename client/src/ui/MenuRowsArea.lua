local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")

local DRAW_STATES = {"default", "table"}

-- The room holding a card over the rows it is about, drawing the plate of a table from its theme's UI style file when the
-- card heads a table whose lines are the rows.
---@class MenuRowsArea : UiElement
---@field isTable boolean whether the card heads a table whose lines are the rows
---@overload fun(options: UiElementOptions): MenuRowsArea
local MenuRowsArea = class(
---@param self MenuRowsArea
function(self)
  self.isTable = false
end, UIElement)

MenuRowsArea.TYPE = "MenuRowsArea"
MenuRowsArea.uiStyle = "MenuPageRowsArea"

---@return string[]
function MenuRowsArea:getAllDrawStates()
  return DRAW_STATES
end

---@return string # the table state while the card heads a table, else the default one
function MenuRowsArea:getCurrentDrawState()
  if self.isTable then
    return "table"
  end
  return "default"
end

return MenuRowsArea
