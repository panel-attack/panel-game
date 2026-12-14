local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local class = require("common.lib.class")

---@class ButtonMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field onClick fun(row: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?) what running the row does
---@field badge string? the already translated value a badge at the row's right shows, such as the language in use
---@field badgeCaption string? the already translated line over the badge's value naming it, such as Best; nil for a badge of one
--- line
---@field isBadgeDashed boolean? whether the badge is drawn dashed, as a note on what the row is for rather than a value it shows
---@field isBadgeHighlighted boolean? whether the badge is drawn filled with the picked color, as for something the player is asked
--- to answer
---@field isChecked boolean? whether a check at the row's right marks it the picked one of the rows beside it

-- Makes a whole row of a menu a button, running its action when the row is selected or tapped.
---@class ButtonMenuItem : MenuItem
---@field title Label
---@field onClick fun(row: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?) what running the row does
---@overload fun(options: ButtonMenuItemOptions): ButtonMenuItem
local ButtonMenuItem = class(function(self, options)
  self.onClick = options.onClick
  self:addIconAndTexts(options)
  if options.badge then
    self:addBadge({value = options.badge, caption = options.badgeCaption, isDashed = options.isBadgeDashed,
                   isHighlighted = options.isBadgeHighlighted})
  end
  if options.isChecked then
    self:addCheck()
  end
end, MenuItem)

ButtonMenuItem.TYPE = "ButtonMenuItem"
ButtonMenuItem.uiStyle = "ButtonMenuItem"

-- Returns a row of the main menu, its title, subtitle and icon of the main menu's larger sizes
---@param options ButtonMenuItemOptions
---@return ButtonMenuItem
function ButtonMenuItem.createMainMenuRow(options)
  options.textSizes = MenuItem.MAIN_MENU_TEXT_SIZES
  return ButtonMenuItem(options)
end

-- Returns a button for a row of a few side by side (see ButtonRowMenuItem), its title centered in it
---@param options ButtonMenuItemOptions
---@return ButtonMenuItem
function ButtonMenuItem.createForButtonRow(options)
  options.centersTexts = true
  return ButtonMenuItem(options)
end

---A select, a click or a tap runs the row
---@param inputSource InputSource whose select it was; the any-player source for a click or a tap
---@param secondsHeld number? how long the click or tap was held
function ButtonMenuItem:activate(inputSource, secondsHeld)
  self:onClick(inputSource, secondsHeld)
end

return ButtonMenuItem
