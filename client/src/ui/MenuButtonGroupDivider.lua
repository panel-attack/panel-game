local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

---@class MenuButtonGroupDividerOptions
---@field choiceBefore MenuButtonGroupChoice the choice at the divider's left
---@field choiceAfter MenuButtonGroupChoice the choice at its right

-- Draws the line between two choices of a menu button group while neither of them is picked.
---@class MenuButtonGroupDivider : UiElement
---@field choiceBefore MenuButtonGroupChoice
---@field choiceAfter MenuButtonGroupChoice
---@overload fun(options: MenuButtonGroupDividerOptions): MenuButtonGroupDivider
local MenuButtonGroupDivider = class(
---@param self MenuButtonGroupDivider
---@param options MenuButtonGroupDividerOptions
function(self, options)
  self.choiceBefore = options.choiceBefore
  self.choiceAfter = options.choiceAfter
  -- of no width so the choices keep their even slots, and as high as the choices
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(0), vertical = Layout.GROW})
end, UIElement)

MenuButtonGroupDivider.TYPE = "MenuButtonGroupDivider"
MenuButtonGroupDivider.uiStyle = "MenuButtonGroupDivider"

-- Returns whether neither choice beside the divider is picked, which is when it is drawn
---@return boolean
function MenuButtonGroupDivider:isBetweenUnpickedChoices()
  return not (self.choiceBefore.isPicked or self.choiceAfter.isPicked)
end

-- Draws the divider's UI style file while neither choice beside it is picked
function MenuButtonGroupDivider:drawSelf()
  if self:isBetweenUnpickedChoices() then
    self:drawUIStyle()
  end
end

return MenuButtonGroupDivider
