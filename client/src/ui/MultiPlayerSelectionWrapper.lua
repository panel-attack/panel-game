local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local StackPanel = require(PATH .. ".StackPanel")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local UIKeyPress = require("client.src.input.UIKeyPress")

-- Holds an element per player, side by side or stacked, for a grid cell the players share. A player's selector with an
-- activate action, such as a toggle, is focused whenever the wrapper is, so a select acts on it in place. Any other, such
-- as a carousel or slider, uses the directions, so a select focuses it and it resigns the focus back to the wrapper.
---@class MultiPlayerSelectionWrapper : StackPanel
---@field wrappedElements table<Player, UiElement> what each player has in the wrapper
---@field selectors table<Player, UiElement> what the wrapper focuses for a player: the element added for them, or a part of it
local MultiPlayerSelectionWrapper = class(function(wrapper, options)
  wrapper.activeElement = nil
  wrapper.wrappedElements = {}
  wrapper.selectors = {}

  wrapper.TYPE = "MultiPlayerSelectionWrapper"
end,
StackPanel)

---@param uiElement UiElement
---@param player Player
---@param selector UiElement? the part of uiElement the wrapper focuses for the player, uiElement itself by default
function MultiPlayerSelectionWrapper:addElement(uiElement, player, selector)
  self.wrappedElements[player] = uiElement
  self.selectors[player] = selector or uiElement
  StackPanel.addElement(self, uiElement)
end

---@param uiElement UiElement
---@param index integer
---@param player Player
---@param selector UiElement?
function MultiPlayerSelectionWrapper:insertElementAtIndex(uiElement, index, player, selector)
  self:addElement(uiElement, player, selector)
  self:moveChild(uiElement, index)
end

---@param inputSource InputSource
function MultiPlayerSelectionWrapper:onFocus(inputSource)
  local selector = self.selectors[inputSource.player]
  if selector and selector.activate then
    self:focusChild(selector, inputSource)
  end
end

---A select focuses the selector of the input source's player if it has no activate action
---@param inputSource InputSource
---@param dt number
---@return boolean
function MultiPlayerSelectionWrapper:handlePress(inputSource, dt)
  local selector = self.selectors[inputSource.player]
  if selector and not selector.activate and inputSource:isPressed(UIKeyPress.SELECT) then
    self:playValidationSfx()
    self:focusChild(selector, inputSource)
    return true
  end
  return false
end

-- the title centered across the wrapper above the elements it stacks in a column
local TITLE_ROW_RULES = {sizing = {horizontal = Layout.GROW}, childAlignment = Layout.CENTER_HORIZONTALLY}

local COLORS = {
  border = {1.0, 0.8, 0.1, 0.4}, -- Bright gold border  
  white = {1, 1, 1, 1}
}
---@return boolean # if a player has entered their selector: it has their focus, given by a select
function MultiPlayerSelectionWrapper:isAPlayerSelecting()
  for player, selector in pairs(self.selectors) do
    if not selector.activate and selector:hasFocus(player.inputSource) then
      return true
    end
  end
  return false
end

function MultiPlayerSelectionWrapper:drawSelf()
  if self:isAPlayerSelecting() then
    love.graphics.setLineWidth(6)
    GraphicsUtil.setColor(COLORS.border)
    love.graphics.rectangle("line", 0, 0, self.layoutRect.width, self.layoutRect.height)
    GraphicsUtil.setColor(COLORS.white)
    love.graphics.setLineWidth(1)
  end
end

function MultiPlayerSelectionWrapper:setTitle(string)
  if self.alignment == "top" then
    self.title = Label({text = string})
    local titleRow = UiElement({layoutRules = TITLE_ROW_RULES})
    titleRow:addChild(self.title)
    StackPanel.insertElementAtIndex(self, titleRow, 1)
  else
    self.title = Label({text = string, layoutRules = {floating = Layout.floatAt("centerTop")}})
    self:addChild(self.title)
  end
end

return MultiPlayerSelectionWrapper