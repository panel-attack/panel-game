local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local PILL_HEIGHT = 24
-- the width of every pill whose binding fits, so the pills of a column of rows line up
local PILL_WIDTH = 110
-- the least room left and right of the binding in its pill
local PILL_PADDING = 10
local BINDING_FONT_SIZE = 15
-- what the binding shows while the row waits for its key
local WAITING_TEXT = "__"

-- Draws the pill a key binding row writes its bound key on, from its theme's UI style file.
---@class KeyBindingKey : UiElement
---@field isWaiting boolean whether the row waits for its key
local KeyBindingKey = class(
---@param self KeyBindingKey
function(self, options)
  self.isWaiting = false
end, UiElement)
KeyBindingKey.TYPE = "KeyBindingKey"
KeyBindingKey.uiStyle = "KeyBindingKey"
local KEY_DRAW_STATES = {"default", "waiting"}

---@return string[]
function KeyBindingKey:getAllDrawStates()
  return KEY_DRAW_STATES
end

-- Returns the waiting state while the row waits for its key
---@return string
function KeyBindingKey:getCurrentDrawState()
  return self.isWaiting and "waiting" or "default"
end

---@class KeyBindingMenuItemOptions : MenuItemOptions
---@field keyName string the input it binds, one of consts.KEY_NAMES, whose lowercase name is the title's localization key
---@field subtitle string? localization key of the line under the title, saying what else the input does
---@field bindingText string the name of the key it is bound to
---@field onActivate fun() what a select or a tap on the row does

-- Lays out a row of the input configuration that binds a key to one of the game's inputs, showing the bound key centered in a
-- pill at its right, which is as wide in every row unless the key's name needs more room.
---@class KeyBindingMenuItem : MenuItem
---@field title Label
---@field bindingText string the name of the key it is bound to
---@field isWaitingForKey boolean whether it waits for its key
---@field onActivate fun() what a select or a tap on the row does
---@field pill KeyBindingKey the pill the binding is written on
---@field bindingLabel Label the name of the key it is bound to, or __ while it waits for its key
---@overload fun(options: KeyBindingMenuItemOptions): KeyBindingMenuItem
local KeyBindingMenuItem = class(
---@param self KeyBindingMenuItem
---@param options KeyBindingMenuItemOptions
function(self, options)
  assert(options.keyName ~= nil, "A key binding row needs the input it binds")
  assert(options.bindingText ~= nil, "A key binding row needs the key it is bound to")
  self.bindingText = options.bindingText
  self.isWaitingForKey = false
  self.onActivate = options.onActivate
  self:addIconAndTexts({title = string.lower(options.keyName), subtitle = options.subtitle, leastWidth = options.leastWidth})
  self.pill = KeyBindingKey({layoutRules = {
    sizing = {horizontal = Layout.fit(PILL_WIDTH), vertical = Layout.fixed(PILL_HEIGHT)},
    padding = {left = PILL_PADDING, right = PILL_PADDING, top = 0, bottom = 0},
    childAlignment = Layout.CENTER
  }})
  self.bindingLabel = Label({text = options.bindingText, translate = false, fontName = Theme.FONT_NAMES.STRONG,
                             fontSize = BINDING_FONT_SIZE, textColorName = Theme.TEXT_COLOR_NAMES.KEY_BINDING})
  self.pill:addChild(self.bindingLabel)
  self:addChild(self.pill)
end, MenuItem)

KeyBindingMenuItem.TYPE = "KeyBindingMenuItem"
KeyBindingMenuItem.uiStyle = "KeyBindingMenuItem"

-- Writes the binding on the pill, or __ while the row waits for its key
function KeyBindingMenuItem:showBinding()
  self.bindingLabel:setText(self.isWaitingForKey and WAITING_TEXT or self.bindingText, nil, false)
  self.pill.isWaiting = self.isWaitingForKey
end

--- Sets the name of the key it is bound to, shown once it no longer waits for its key
---@param text string
function KeyBindingMenuItem:setBinding(text)
  self.bindingText = text
  self:showBinding()
end

--- Sets whether the row waits for its key
---@param isWaiting boolean
function KeyBindingMenuItem:setWaitingForKey(isWaiting)
  self.isWaitingForKey = isWaiting
  self:showBinding()
end

---A select, a click or a tap runs the row
---@param inputSource InputSource whose select it was; the any-player source for a click or a tap
function KeyBindingMenuItem:activate(inputSource)
  self.onActivate()
end

return KeyBindingMenuItem
