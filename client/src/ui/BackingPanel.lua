local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")

-- A dark rounded panel like a menu row's plate, put under text that sits on the menu background so it reads over any picture there.
---@class BackingPanel : UiElement
---@overload fun(options: UiElementOptions): BackingPanel
local BackingPanel = class(
---@param self BackingPanel
---@param options UiElementOptions
function(self, options)
end, UIElement)

BackingPanel.TYPE = "BackingPanel"
BackingPanel.uiStyle = "BackingPanel"

return BackingPanel
