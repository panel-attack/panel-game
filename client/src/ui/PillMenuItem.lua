local PATH = (...):gsub('%.[^%.]+$', '')
local ButtonMenuItem = require(PATH .. ".ButtonMenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local HEIGHT = 40
local MOST_WIDTH = 320
local PADDING = {left = 16, right = 16, top = 0, bottom = 0}
---@type MenuItemTextSizes
local TEXT_SIZES = {title = 16, subtitle = 12, icon = 18}

-- A small rounded button of a row of them whose lines wrap (see ButtonRowMenuItem.createWrapping), such as one of the filters a
-- search uses, drawn from its theme's UI style file. A title too long for it is written smaller.
---@class PillMenuItem : ButtonMenuItem
---@overload fun(options: ButtonMenuItemOptions): PillMenuItem
local PillMenuItem = class(
---@param self PillMenuItem
function(self)
  self:setLayoutRule("sizing", {horizontal = Layout.fit(nil, MOST_WIDTH), vertical = Layout.fixed(HEIGHT)})
  self:setLayoutRule("padding", PADDING)
end, ButtonMenuItem)

PillMenuItem.TYPE = "PillMenuItem"
PillMenuItem.uiStyle = "PillMenuItem"
PillMenuItem.HEIGHT = HEIGHT

-- Returns a pill of the already translated title, running the action when selected or tapped
---@param title string
---@param onClick fun(pill: ButtonMenuItem, inputSource: InputSource?, secondsHeld: number?)
---@return PillMenuItem
function PillMenuItem.create(title, onClick)
  return PillMenuItem({title = title, translate = false, textSizes = TEXT_SIZES, centersTexts = true, onClick = onClick})
end

return PillMenuItem
