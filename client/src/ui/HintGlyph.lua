local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")
local InputConfiguration = require("client.src.input.InputConfiguration")

local GLYPH_SIZING = {horizontal = Layout.fit(28), vertical = Layout.fixed(28)}
local GLYPH_PADDING = {left = 7, right = 7, top = 0, bottom = 0}
local GLYPH_FONT_SIZE = 14
local GLYPH_DRAW_STATES = {"keycap", "controllerButton"}

-- A key or a controller's button drawn with its name on it, from its theme's UI style file.
---@class HintGlyph : UiElement
---@field label Label the name of the key or button
---@field isControllerButton boolean whether it is drawn as a controller's button rather than a key
---@overload fun(options: UiElementOptions): HintGlyph
local HintGlyph = class(
---@param self HintGlyph
function(self, options)
  self.isControllerButton = false
  self:setLayoutRule("sizing", GLYPH_SIZING)
  self:setLayoutRule("padding", GLYPH_PADDING)
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self.label = Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = GLYPH_FONT_SIZE,
                      textColorName = Theme.TEXT_COLOR_NAMES.KEY_BINDING})
  self:addChild(self.label)
end, UIElement)
HintGlyph.TYPE = "HintGlyph"
HintGlyph.uiStyle = "HintGlyph"

-- Shows the name, on a key or on a controller's button
---@param name string
---@param isControllerButton boolean
function HintGlyph:showButton(name, isControllerButton)
  self.isControllerButton = isControllerButton
  self.label:setText(name, nil, false)
  self.label:setTextColorName(isControllerButton and Theme.TEXT_COLOR_NAMES.NORMAL or Theme.TEXT_COLOR_NAMES.KEY_BINDING)
end

---@return string[]
function HintGlyph:getAllDrawStates()
  return GLYPH_DRAW_STATES
end

-- Returns the controller button state for a controller's button, the keycap state for a key
---@return string
function HintGlyph:getCurrentDrawState()
  return self.isControllerButton and "controllerButton" or "keycap"
end

-- Shows the key or button the configuration binds to the press
---@param configuration InputConfiguration
---@param press UIKeyPress
function HintGlyph:showPress(configuration, press)
  local binding = configuration[press.keyName]
  self:showButton(configuration:getButtonDisplayName(binding), InputConfiguration.parseBindingString(binding) ~= nil)
end

return HintGlyph
