local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local HintGlyph = require(PATH .. ".HintGlyph")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")

local HEIGHT = 48

---@alias TypingHintAction "typingConfirm" | "typingCancel" | "typingPick" | "typingDone"
---@alias MatchHintAction "pause" | "resume" | "leaveMatch" | "resetPuzzle" | "puzzleHint" | "puzzleSolution"
---@alias HintAction "back" | "leave" | "open" | "done" | "tab" | "next" | "similar" | "continue" | "unready" | TypingHintAction | MatchHintAction

local TYPING_RETURN_KEY = {typingKey = "return"}
local TYPING_ESCAPE_KEY = {typingKey = "escape"}

local ACTION_NAMES = {back = "back", leave = "hint_leave", open = "menu_open", done = "hint_done", tab = "menu_tab", next = "next_button",
                      similar = "hint_similar",
                      typingConfirm = "hint_confirm", typingCancel = "hint_cancel", typingPick = "hint_pick", typingDone = "hint_done",
                      continue = "hint_continue", unready = "hint_unready", pause = "pause", resume = "pause_resume", leaveMatch = "leave",
                      resetPuzzle = "puzzle_reset_button", puzzleHint = "puzzle_help_hint_button",
                      puzzleSolution = "puzzle_help_solution_button"}
local ACTION_PRESSES = {back = {UIKeyPress.BACK}, leave = {UIKeyPress.BACK}, open = {UIKeyPress.SELECT}, done = {UIKeyPress.SELECT},
                        tab = {UIKeyPress.PREVIOUS_PAGE, UIKeyPress.NEXT_PAGE}, next = {UIKeyPress.SELECT},
                        similar = {UIKeyPress.SHOW_SIMILAR_REPLAYS},
                        typingConfirm = {TYPING_RETURN_KEY}, typingCancel = {TYPING_ESCAPE_KEY}, typingPick = {TYPING_RETURN_KEY}, typingDone = {TYPING_ESCAPE_KEY},
                        continue = {UIKeyPress.SELECT}, unready = {UIKeyPress.BACK}, pause = {UIKeyPress.PAUSE},
                        resume = {UIKeyPress.PAUSE}, leaveMatch = {UIKeyPress.BACK}, resetPuzzle = {UIKeyPress.RESET_PUZZLE},
                        puzzleHint = {UIKeyPress.SHOW_PUZZLE_HELP}, puzzleSolution = {UIKeyPress.SHOW_PUZZLE_HELP}}
local KEY_CAPS = {escape = "Esc", ["return"] = "Enter"}

local BAR_SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(HEIGHT)}
local COMPACT_BAR_SIZING = {horizontal = Layout.FIT, vertical = Layout.fixed(HEIGHT)}
local COMPACT_BAR_PADDING = {left = 16, right = 16, top = 0, bottom = 0}
local BUTTON_BAR_SIZING = {horizontal = Layout.FIT, vertical = Layout.FIT}
local BUTTON_BAR_PADDING = Layout.padding(8)
local BUTTON_BAR_GAP = 8
local BUTTON_SIZING = {horizontal = Layout.fit(80), vertical = Layout.fixed(52)}
local BUTTON_PADDING = {left = 12, right = 12, top = 0, bottom = 0}
local BUTTON_NAME_FONT_SIZE = 17
local HINT_DRAW_STATES = {"default", "button", "pressed"}
local BAR_ALIGNMENT = {x = "right", y = "center"}
local BAR_PADDING = {left = 0, right = 36, top = 0, bottom = 0}
local BAR_GAP = 24
local HINT_GAP = 8
local NAME_FONT_SIZE = 15
local BAR_DRAW_STATES = {"default", "hidden"}

---@class HintBarHintOptions : UiElementOptions
---@field action HintAction

-- The buttons that do an action and the action's name, or a button with the name to tap.
---@class HintBarHint : UiElement
---@field action HintAction
---@field glyphs HintGlyph[] a button for each press that does the action, in the order of ACTION_PRESSES
---@field label Label the name of the action
---@field activate fun()? does the action, nil while the hint is not a button
---@field shownBindings (string|false)[] the binding each glyph shows, false for a key every keyboard has
---@overload fun(options: HintBarHintOptions): HintBarHint
local Hint = class(
---@param self HintBarHint
---@param options HintBarHintOptions
function(self, options)
  self.action = options.action
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:setLayoutRule("childGap", HINT_GAP)
  self.glyphs = {}
  self.shownBindings = {}
  for i = 1, #ACTION_PRESSES[options.action] do
    self.glyphs[i] = HintGlyph({})
    self:addChild(self.glyphs[i])
  end
  self.label = Label({text = ACTION_NAMES[options.action], fontSize = NAME_FONT_SIZE, shrinksToFit = true},
                     Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  self:addChild(self.label)
end, UIElement)
Hint.TYPE = "HintBarHint"
Hint.uiStyle = "HintBarHint"

---@param onTap fun(action: HintAction)? what a tap does, nil to name the keys or buttons instead
function Hint:setTapHandler(onTap)
  local isButton = onTap ~= nil
  self.activate = nil
  if onTap then
    self.activate = function()
      onTap(self.action)
    end
  end
  for _, glyph in ipairs(self.glyphs) do
    glyph:setHiddenAndFloating(isButton)
  end
  if isButton then
    self:setLayoutRule("sizing", BUTTON_SIZING)
    self:setLayoutRule("padding", BUTTON_PADDING)
    self:setLayoutRule("childAlignment", Layout.CENTER)
    self.label:setFontSize(BUTTON_NAME_FONT_SIZE)
  else
    self:setLayoutRule("sizing", nil)
    self:setLayoutRule("padding", nil)
    self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
    self.label:setFontSize(NAME_FONT_SIZE)
  end
end

---@return string[]
function Hint:getAllDrawStates()
  return HINT_DRAW_STATES
end

---@return string
function Hint:getCurrentDrawState()
  if not self.activate then
    return "default"
  end
  return self.isPressed and "pressed" or "button"
end

function Hint:drawSelf()
  self:drawUIStyle()
end

-- Returns whether the action has a button to name for the configuration: without one, only an action every keyboard does
---@param configuration InputConfiguration?
---@return boolean
function Hint:hasButtonsFor(configuration)
  local press = ACTION_PRESSES[self.action][1]
  return configuration ~= nil or press.fallbackKeys ~= nil or press.typingKey ~= nil
end

-- Shows the buttons that do the action: the keys or buttons the configuration binds to it, or without a configuration the key
-- every keyboard does it with
---@param configuration InputConfiguration?
function Hint:showButtonsOf(configuration)
  for i, press in ipairs(ACTION_PRESSES[self.action]) do
    if press.typingKey then
      self.glyphs[i]:showButton(KEY_CAPS[press.typingKey], false)
      self.shownBindings[i] = false
    elseif configuration then
      self.glyphs[i]:showPress(configuration, press)
      self.shownBindings[i] = configuration[press.keyName] or false
    else
      local fallbackKeys = press.fallbackKeys
      if fallbackKeys then
        self.glyphs[i]:showButton(KEY_CAPS[fallbackKeys[1]], false)
      end
      self.shownBindings[i] = false
    end
  end
end

-- Returns whether the glyphs show the bindings the configuration has now, as showButtonsOf last showed them
---@param configuration InputConfiguration?
---@return boolean
function Hint:isShowingBindingsOf(configuration)
  for i, press in ipairs(ACTION_PRESSES[self.action]) do
    local binding = false
    if configuration and press.keyName and configuration[press.keyName] then
      binding = configuration[press.keyName]
    end
    if self.shownBindings[i] ~= binding then
      return false
    end
  end
  return true
end

---@class HintBarOptions : UiElementOptions
---@field inputManager InputManager the input manager telling the device and configuration the player used last

-- The bar along the bottom of the screen naming the buttons for what the scene shown offers, as the configuration
-- used last binds them, or the keyboard's Esc and Enter before one is used. Touch, a controller no configuration
-- binds and a scene that offers nothing get no hints. A scene played by touch gets buttons to tap in their place.
---@class HintBar : UiElement
---@field inputManager InputManager
---@field hints HintBarHint[] the hints shown, left to right
---@field hintsByAction table<HintAction, HintBarHint> every hint made, kept for when its action is named again, so moving between
--- rows that offer different actions makes none
---@field shownDeviceType InputDeviceType? the device type the hints were last shown for
---@field shownConfiguration InputConfiguration|false|nil the configuration the hints were last shown for, false for none, nil
--- before they were shown or after a joystick was added or removed or the language changed, which can rename its buttons
---@field shownLanguageCode LanguageCode the language the names are written in
---@field roomOnRight number how far the hints are kept from the bar's right edge
---@field isCompact boolean whether the bar is only as wide as its hints
---@field onTap fun(action: HintAction)? what tapping a hint does, nil while the hints name keys or buttons
---@overload fun(options: HintBarOptions): HintBar
local HintBar = class(
---@param self HintBar
---@param options HintBarOptions
function(self, options)
  self.inputManager = options.inputManager
  self.hints = {}
  self.hintsByAction = {}
  self.shownLanguageCode = Localization:get_language()
  self.roomOnRight = BAR_PADDING.right
  self.isCompact = false
  self:setVisibility(false)
  self:setLayoutRule("sizing", BAR_SIZING)
  self:setLayoutRule("childAlignment", BAR_ALIGNMENT)
  self:setLayoutRule("padding", BAR_PADDING)
  self:setLayoutRule("childGap", BAR_GAP)
  self.inputManager:connectSignal("joystickAddedOrRemoved", self, self.forgetShownButtons)
end, UIElement)

HintBar.HEIGHT = HEIGHT

HintBar.TYPE = "HintBar"
HintBar.uiStyle = "HintBar"

-- Sets the actions the bar names, left to right, keeping its hints when it names those already and reusing those it named before
---@param actions HintAction[]
function HintBar:setActions(actions)
  if #actions == #self.hints then
    local isNamingThem = true
    for i, action in ipairs(actions) do
      isNamingThem = isNamingThem and self.hints[i].action == action
    end
    if isNamingThem then
      return
    end
  end
  for _, hint in ipairs(self.hints) do
    hint:detach()
  end
  for i = #self.hints, 1, -1 do
    self.hints[i] = nil
  end
  for i, action in ipairs(actions) do
    local hint = self.hintsByAction[action]
    if not hint then
      hint = Hint({action = action})
      self.hintsByAction[action] = hint
    end
    self.hints[i] = hint
    self:addChild(hint)
  end
  self:setVisibility(#actions > 0)
  self:showButtons()
end

-- Keeps the hints this far from the bar's right edge in place of its own room there, clear of something drawn beside them, or
-- gives them the bar's own room again
---@param width number? the bar's own room when nil
function HintBar:setRoomOnRight(width)
  width = width or BAR_PADDING.right
  if width ~= self.roomOnRight then
    self.roomOnRight = width
    self:applyWidth()
  end
end

-- Makes the bar only as wide as its hints, clear of what a match shows along the bottom, or as wide as the screen again
---@param isCompact boolean
function HintBar:setCompact(isCompact)
  if isCompact ~= self.isCompact then
    self.isCompact = isCompact
    self:applyWidth()
  end
end

-- Makes the hints buttons to tap, whatever device was used last, or makes them name keys or buttons again
---@param onTap fun(action: HintAction)?
function HintBar:setTapHandler(onTap)
  if onTap ~= self.onTap then
    self.onTap = onTap
    self:applyWidth()
    self:showButtons()
  end
end

function HintBar:applyWidth()
  self:setLayoutRule("childGap", self.onTap and BUTTON_BAR_GAP or BAR_GAP)
  if self.onTap then
    self:setLayoutRule("sizing", BUTTON_BAR_SIZING)
    self:setLayoutRule("padding", BUTTON_BAR_PADDING)
  elseif self.isCompact then
    self:setLayoutRule("sizing", COMPACT_BAR_SIZING)
    self:setLayoutRule("padding", COMPACT_BAR_PADDING)
  else
    self:setLayoutRule("sizing", BAR_SIZING)
    self:setLayoutRule("padding", {left = BAR_PADDING.left, right = self.roomOnRight, top = BAR_PADDING.top, bottom = BAR_PADDING.bottom})
  end
end

---@return InputConfiguration? # the configuration whose key or button the player pressed last, nil before one was
function HintBar:getLastConfiguration()
  local configurationIndex = self.inputManager.lastConfigurationIndex
  return configurationIndex and self.inputManager.inputConfigurations[configurationIndex]
end

-- Returns whether the player last used a device the bar names buttons for: not touch, and not a controller no configuration
-- binds. It is read from the input manager each time, so the bar is drawn for the device on the frame the player changes it.
---@return boolean
function HintBar:isShowingButtons()
  local deviceType = self.inputManager.lastDeviceType
  return deviceType ~= "touch" and (deviceType ~= "controller" or self:getLastConfiguration() ~= nil)
end

-- Shows the buttons of the configuration the player last used, or hides the hints when the player last used a device the bar
-- names no buttons for, and a hint without a button for it
function HintBar:showButtons()
  local isShowingButtons = self:isShowingButtons()
  local configuration = self:getLastConfiguration()
  self.shownDeviceType = self.inputManager.lastDeviceType
  self.shownConfiguration = configuration or false
  for _, hint in ipairs(self.hints) do
    local isShown = self.onTap ~= nil
    if not isShown then
      isShown = isShowingButtons and hint:hasButtonsFor(configuration)
    end
    hint:setTapHandler(self.onTap)
    hint:setHiddenAndFloating(not isShown)
    if isShown and not self.onTap then
      hint:showButtonsOf(configuration)
    end
  end
end

-- Makes the next update show the buttons again, as a joystick added or removed can rename them
function HintBar:forgetShownButtons()
  self.shownConfiguration = nil
end

-- Names the buttons again in the new language too, as an unbound one is named by a translated text
function HintBar:refreshLocalization()
  UIElement.refreshLocalization(self)
  for _, hint in pairs(self.hintsByAction) do
    if not hint.parent then
      hint:refreshLocalization()
    end
  end
  self.shownLanguageCode = Localization:get_language()
  self:forgetShownButtons()
end

-- Returns whether the hints show the buttons of the device and configuration the player last used, with its bindings now
---@return boolean
function HintBar:isShowingCurrentButtons()
  if self.onTap and self.shownConfiguration ~= nil then
    return true
  end
  local configuration = self:getLastConfiguration()
  if self.shownDeviceType ~= self.inputManager.lastDeviceType or self.shownConfiguration ~= (configuration or false) then
    return false
  end
  for _, hint in ipairs(self.hints) do
    if hint.isVisible and not hint:isShowingBindingsOf(configuration) then
      return false
    end
  end
  return true
end

-- Follows the language, the device and configuration the player last used, that configuration's bindings and the joysticks
-- plugged in, naming the buttons again only when one of them changed. The bar is over every scene, so it follows the language
-- itself rather than wait for the scenes to be written again in it.
---@param dt number
function HintBar:updateSelf(dt)
  if self.shownLanguageCode ~= Localization:get_language() then
    self:refreshLocalization()
  end
  if not self:isShowingCurrentButtons() then
    self:showButtons()
  end
end

---@return string[]
function HintBar:getAllDrawStates()
  return BAR_DRAW_STATES
end

-- Returns the hidden state for buttons to tap, which draw themselves, and while the player last used a device the bar names no
-- buttons for
---@return string
function HintBar:getCurrentDrawState()
  local isHidden = self.onTap ~= nil or not self:isShowingButtons()
  return isHidden and "hidden" or "default"
end

return HintBar
