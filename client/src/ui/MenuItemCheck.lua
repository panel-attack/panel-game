local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local SIZE = 24

-- The check at a menu row's right marking it the picked one of the rows beside it, such as the language in use, drawn from its
-- theme's UI style file.
---@class MenuItemCheck : UiElement
---@overload fun(options: UiElementOptions): MenuItemCheck
local MenuItemCheck = class(
---@param self MenuItemCheck
---@param options UiElementOptions
function(self, options)
  self:setLayoutRule("sizing", Layout.fixedSize(SIZE, SIZE))
end, UIElement)

MenuItemCheck.TYPE = "MenuItemCheck"
MenuItemCheck.uiStyle = "MenuItemCheck"

return MenuItemCheck
