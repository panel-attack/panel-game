local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")

-- Draws a bar across the screen from its theme's UI style file, which holds the parts of a screen that stay put while a list
-- scrolls behind it, such as the buttons under the list.
---@class ScreenBar : UiElement
---@overload fun(options: UiElementOptions): ScreenBar
local ScreenBar = class(
---@param self ScreenBar
function(self, options)
end, UIElement)

ScreenBar.TYPE = "ScreenBar"
ScreenBar.uiStyle = "ScreenBar"

return ScreenBar
