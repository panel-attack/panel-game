local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

---@class StackPanelOptions : UiElementOptions
---@field alignment "left"|"top" left stacks the children in a row, top in a column

-- An element that stacks its children in a row or a column and fits them along it, unless its sizing along it is given
---@class StackPanel : UiElement
---@operator call(StackPanelOptions): StackPanel
local StackPanel = class(
---@param stackPanel StackPanel
---@param options StackPanelOptions
function(stackPanel, options)
  local sizing = stackPanel.layoutRules.sizing or {}
  if options.alignment == "left" then
    stackPanel:setLayoutRule("layoutDirection", "leftToRight")
    stackPanel:setLayoutRule("sizing", {horizontal = sizing.horizontal or Layout.FIT, vertical = sizing.vertical})
  else
    stackPanel:setLayoutRule("layoutDirection", "topToBottom")
    stackPanel:setLayoutRule("sizing", {horizontal = sizing.horizontal, vertical = sizing.vertical or Layout.FIT})
  end
end,
UiElement, "StackPanel")

return StackPanel