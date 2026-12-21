local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local PopInElement = require("client.src.scenes.characterSelect.PopInElement")

local HEIGHT = 46
local PADDING = {left = 20, right = 22, top = 0, bottom = 0}
local FONT_SIZE = 17
local FILL_COLOR = {0.839, 0.659, 0.235, 0.75}

---@class HoldPromptOptions : UiElementOptions
---@field press UIKeyPress the press to hold
---@field text string localization key of what holding it does
---@field height number? 46 when nil
---@field fontSize number? 17 when nil

-- Says what holding a button does, after the button, and fills up from the left while it is held.
---@class HoldPrompt : PopInElement
---@field press UIKeyPress
---@field progress number how far the hold has come, from 0 to 1
---@field nameLabel Label who holds, out of the flow while no name is shown
---@field glyph HintGlyph the button, out of the flow for a device without one, such as touch
---@field label Label
---@overload fun(options: HoldPromptOptions): HoldPrompt
local HoldPrompt = class(
---@param self HoldPrompt
---@param options HoldPromptOptions
function(self, options)
  self.press = options.press
  self.progress = 0
  self:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.fixed(options.height or HEIGHT)})
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:setLayoutRule("childGap", 8)
  local fontSize = options.fontSize or FONT_SIZE
  self.nameLabel = ui.Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = fontSize,
                             textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
  self.glyph = ui.HintGlyph({})
  self.label = ui.Label({text = options.text, fontName = Theme.FONT_NAMES.STRONG, fontSize = fontSize, shrinksToFit = true,
                         textColorName = Theme.TEXT_COLOR_NAMES.NORMAL})
  self:addChild(self.nameLabel)
  self:addChild(self.glyph)
  self:addChild(self.label)
  self:showPlayer(nil, nil)
end, PopInElement)
HoldPrompt.TYPE = "HoldPrompt"
HoldPrompt.uiStyle = "TopBarPath"

-- Shows the button of the configuration to hold and whose hold it is
---@param configuration InputConfiguration? nil for a device without buttons
---@param playerName string? nil where only one player can hold
function HoldPrompt:showPlayer(configuration, playerName)
  local hasButton = configuration ~= nil and configuration[self.press.keyName] ~= nil
  self.glyph:setHiddenAndFloating(not hasButton)
  if hasButton then
    ---@cast configuration InputConfiguration
    self.glyph:showPress(configuration, self.press)
  end
  self.nameLabel:setHiddenAndFloating(playerName == nil)
  self.nameLabel:setText(playerName or "", nil, false)
end

function HoldPrompt:drawSelf()
  self:drawUIStyle()
  if self.progress <= 0 then
    return
  end
  local width, height = self.layoutRect.width, self.layoutRect.height
  GraphicsUtil.clipStack:pushRectangle(0, 0, width * self.progress, height)
  GraphicsUtil.setColor(FILL_COLOR)
  love.graphics.rectangle("fill", 1, 1, width - 2, height - 2, height / 2 - 1, height / 2 - 1)
  GraphicsUtil.setColor(1, 1, 1, 1)
  GraphicsUtil.clipStack:pop()
end

return HoldPrompt
