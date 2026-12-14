local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local BackingPanel = require(PATH .. ".BackingPanel")
local Label = require(PATH .. ".Label")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local ROOM_LEFT = 4
local FONT_SIZE = 15
local BACKING_PADDING = {left = 12, right = 12, top = 6, bottom = 6}

---@class MenuSectionHeadingOptions : UiElementOptions
---@field text string localization key of the heading, or the text itself when translate is false
---@field translate boolean? whether text is a localization key, true when nil
---@field roomAbove number the room above the backing, on top of the room the rows' flow leaves between its parts

-- A short heading in a menu's flow of rows, such as over a section of them, on a backing so it reads over the menu background.
---@class MenuSectionHeading : UiElement
---@field label Label the heading's text, which shrinks to fit a narrow menu
---@overload fun(options: MenuSectionHeadingOptions): MenuSectionHeading
local MenuSectionHeading = class(
---@param self MenuSectionHeading
---@param options MenuSectionHeadingOptions
function(self, options)
  self:setLayoutRule("padding", {left = ROOM_LEFT, right = 0, top = options.roomAbove, bottom = 0})
  local backing = BackingPanel({layoutRules = {padding = BACKING_PADDING}})
  self.label = Label({text = options.text, translate = options.translate, fontName = Theme.FONT_NAMES.STRONG,
                      fontSize = FONT_SIZE, shrinksToFit = true, textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
  backing:addChild(self.label)
  self:addChild(backing)
end, UIElement)

MenuSectionHeading.TYPE = "MenuSectionHeading"

return MenuSectionHeading
