local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local Label = require("client.src.ui.Label")
local Layout = require("client.src.ui.Layout")
local UIElement = require("client.src.ui.UIElement")

local PADDING = Layout.padding(16)
local CHILD_GAP = 8
local TITLE_FONT_SIZE = 22
local TEXT_OUTLINE_COLOR = {0, 0, 0, 1}

---@class PauseScreenOptions : UiElementOptions
---@field menu Menu? what the player can do while paused, nil for a match resumed and left with presses of its own
---@field showsMatch boolean? whether the match stays visible behind the heading, rather than behind the theme's pause image

-- Covers a scene while its match is paused: a heading and a line under it over the pause menu, centered. It takes the touches
-- that miss the menu, so nothing under it is pressed.
---@class PauseScreen : UiElement
---@field title Label
---@field subtitle Label
---@field image love.Texture? the image covering the match, nil when the match stays visible
---@overload fun(options: PauseScreenOptions): PauseScreen
local PauseScreen = class(
---@param self PauseScreen
---@param options PauseScreenOptions
function(self, options)
  self:setLayoutRule("floating", Layout.floatAt("leftTop"))
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.GROW})
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childGap", CHILD_GAP)

  if not options.showsMatch then
    self.image = GAME.theme.images.pause
  end
  self.title = Label.createBody({text = "pause", fontSize = TITLE_FONT_SIZE, wraps = true, textAlign = "center"})
  self.subtitle = Label.createBody({text = "pl_pause_help", wraps = true, textAlign = "center"})
  for _, label in ipairs({self.title, self.subtitle}) do
    label:setOutlineColor(TEXT_OUTLINE_COLOR)
    self:addChild(label)
  end
  local menu = options.menu
  if menu then
    self:addChild(menu)
  end
end, UIElement)

PauseScreen.TYPE = "PauseScreen"

-- Shows the heading and the line under it, such as a warning before leaving
---@param title string localization key of the heading
---@param subtitle string? localization key of the line under it, none when nil
function PauseScreen:setHeading(title, subtitle)
  self.title:setText(title)
  self.subtitle:setHiddenAndFloating(subtitle == nil)
  if subtitle then
    self.subtitle:setText(subtitle)
  end
end

---@return boolean # true, so the touch goes no further
function PauseScreen:onTouch(x, y)
  return true
end

function PauseScreen:drawSelf()
  local image = self.image
  if image then
    local width, height = self.layoutRect.width, self.layoutRect.height
    local imageWidth, imageHeight = image:getDimensions()
    local coveringScale = math.max(width / imageWidth, height / imageHeight)
    GraphicsUtil.draw(image, width / 2, height / 2, 0, coveringScale, coveringScale, imageWidth / 2, imageHeight / 2)
  end
end

return PauseScreen
