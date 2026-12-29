local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

---@alias ButtonMenuItemAction fun(row: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?)

-- Makes a whole row of a menu a button, running its action when the row is selected or tapped.
---@class ButtonMenuItem : MenuItem
---@field title Label
---@field onClick ButtonMenuItemAction what running the row does
---@overload fun(options: MenuItemOptions, onClick: ButtonMenuItemAction): ButtonMenuItem
local ButtonMenuItem = class(
---@param self ButtonMenuItem
---@param options MenuItemOptions
---@param onClick ButtonMenuItemAction what running the row does
function(self, options, onClick)
  self.onClick = onClick
  self:addIconAndTexts(options)
end, MenuItem)

ButtonMenuItem.TYPE = "ButtonMenuItem"
ButtonMenuItem.uiStyle = "ButtonMenuItem"

-- Returns a button for a row of a few side by side (see ButtonRowMenuItem), its title centered in it
---@param options MenuItemOptions
---@param onClick ButtonMenuItemAction what running the button does
---@return ButtonMenuItem
function ButtonMenuItem.createForButtonRow(options, onClick)
  options.centersTexts = true
  return ButtonMenuItem(options, onClick)
end

---A select, a click or a tap runs the row
---@param inputSource InputSource whose select it was; the any-player source for a click or a tap
---@param secondsHeld number? how long the click or tap was held
function ButtonMenuItem:activate(inputSource, secondsHeld)
  self:onClick(inputSource, secondsHeld)
end

return ButtonMenuItem
