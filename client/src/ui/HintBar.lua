local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local HintGlyph = require(PATH .. ".HintGlyph")
local Label = require(PATH .. ".Label")
local TextButton = require(PATH .. ".TextButton")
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
local BAR_ALIGNMENT = {x = "right", y = "center"}
local BAR_PADDING = {left = 0, right = 36, top = 0, bottom = 0}
local BAR_GAP = 24
local HINT_GAP = 8
local NAME_FONT_SIZE = 15
local BAR_DRAW_STATES = {"default", "hidden"}

---@class HintBarHintOptions : UiElementOptions
---@field action HintAction

-- The buttons that do an action and the action's name.
---@class HintBarHint : UiElement
---@field action HintAction
---@field glyphs HintGlyph[] a button for each press that does the action, in the order of ACTION_PRESSES
---@field label Label the name of the action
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

---@class HintButtonOptions : TextButtonOptions
---@field action HintAction

-- A button a touch player taps to do an action, in place of the hint naming its keys.
---@class HintButton : TextButton
---@field action HintAction
---@overload fun(options: HintButtonOptions): HintButton
local HintButton = class(
---@param self HintButton
---@param options HintButtonOptions
function(self, options)
  self.action = options.action
end, TextButton)
HintButton.TYPE = "HintButton"
HintButton.uiStyle = "HintButton"

---@class HintBarOptions : UiElementOptions
---@field inputManager InputManager the input manager telling the device and configuration the player used last

-- The bar along the bottom of the screen naming the buttons for what the scene shown offers, as the configuration
-- used last binds them, or the keyboard's Esc and Enter before one is used. Touch, a controller no configuration
-- binds and a scene that offers nothing get no hints. A scene played by touch gets buttons to tap in their place.
---@class HintBar : UiElement
---@field inputManager InputManager
---@field actions HintAction[] the actions named, left to right
---@field hints HintBarHint[] the hints shown, none while the bar shows buttons to tap
---@field buttons HintButton[] the buttons to tap shown, none while the bar shows hints
---@field hintsByAction table<HintAction, HintBarHint> every hint made, kept for when its action is named again, so moving between
--- rows that offer different actions makes none
---@field buttonsByAction table<HintAction, HintButton> every button made, kept like the hints
---@field shownDeviceType InputDeviceType? the device type the hints were last shown for
---@field shownConfiguration InputConfiguration|false|nil the configuration the hints were last shown for, false for none, nil
--- before they were shown or after a joystick was added or removed or the language changed, which can rename its buttons
---@field shownLanguageCode LanguageCode the language the names are written in
---@field roomOnRight number how far the hints are kept from the bar's right edge
---@field isCompact boolean whether the bar is only as wide as its hints
---@field onTap fun(action: HintAction)? what tapping a button does, nil while the bar shows hints
---@overload fun(options: HintBarOptions): HintBar
local HintBar = class(
---@param self HintBar
---@param options HintBarOptions
function(self, options)
  self.inputManager = options.inputManager
  self.actions = {}
  self.hints = {}
  self.buttons = {}
  self.hintsByAction = {}
  self.buttonsByAction = {}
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
  if table.concat(actions, " ") ~= table.concat(self.actions, " ") then
    self.actions = shallowcpy(actions)
    self:showActions()
  end
end

-- Puts the actions' hints on the bar in place of what it has, or their buttons while a tap does something
function HintBar:showActions()
  for _, shown in ipairs({self.hints, self.buttons}) do
    for _, element in ipairs(shown) do
      element:detach()
    end
  end
  self.hints, self.buttons = {}, {}
  for i, action in ipairs(self.actions) do
    if self.onTap then
      self.buttons[i] = self:getButton(action)
      self:addChild(self.buttons[i])
    else
      self.hints[i] = self:getHint(action)
      self:addChild(self.hints[i])
    end
  end
  self:setVisibility(#self.actions > 0)
  self:showButtons()
end

---@param action HintAction
---@return HintBarHint
function HintBar:getHint(action)
  local hint = self.hintsByAction[action]
  if not hint then
    hint = Hint({action = action})
    self.hintsByAction[action] = hint
  end
  return hint
end

---@param action HintAction
---@return HintButton
function HintBar:getButton(action)
  local button = self.buttonsByAction[action]
  if not button then
    button = HintButton({
      action = action,
      label = Label({text = ACTION_NAMES[action], fontSize = BUTTON_NAME_FONT_SIZE}, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL),
      layoutRules = {sizing = BUTTON_SIZING, padding = BUTTON_PADDING},
      onClick = function()
        local onTap = self.onTap
        if onTap then
          onTap(action)
        end
      end
    })
    self.buttonsByAction[action] = button
  end
  return button
end

-- Keeps the hints this far from the bar's right edge in place of its own room there, clear of something drawn beside them, or
-- gives them the bar's own room again
---@param width number? the bar's own room when nil
function HintBar:setRoomOnRight(width)
  width = width or BAR_PADDING.right
  if width ~= self.roomOnRight then
    self.roomOnRight = width
    self:applyLayoutRules()
  end
end

-- Makes the bar only as wide as its hints, clear of what a match shows along the bottom, or as wide as the screen again
---@param isCompact boolean
function HintBar:setCompact(isCompact)
  if isCompact ~= self.isCompact then
    self.isCompact = isCompact
    self:applyLayoutRules()
  end
end

-- Shows buttons to tap in place of the hints, whatever device was used last, or the hints again
---@param onTap fun(action: HintAction)? what a tap does, nil for hints
function HintBar:setTapHandler(onTap)
  local hadButtons = self.onTap ~= nil
  self.onTap = onTap
  if hadButtons ~= (onTap ~= nil) then
    self:applyLayoutRules()
    self:showActions()
  end
end

-- Sizes and spaces the bar for the buttons or hints it shows
function HintBar:applyLayoutRules()
  self:setLayoutRule("childGap", BAR_GAP)
  if self.onTap then
    self:setLayoutRule("childGap", BUTTON_BAR_GAP)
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
    local isShown = isShowingButtons and hint:hasButtonsFor(configuration)
    hint:setHiddenAndFloating(not isShown)
    if isShown then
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
  for _, hintsByAction in ipairs({self.hintsByAction, self.buttonsByAction}) do
    for _, hint in pairs(hintsByAction) do
      if not hint.parent then
        hint:refreshLocalization()
      end
    end
  end
  self.shownLanguageCode = Localization:get_language()
  self:forgetShownButtons()
end

-- Returns whether the hints show the buttons of the device and configuration the player last used, with its bindings now
---@return boolean
function HintBar:isShowingCurrentButtons()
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
  if self.onTap or not self:isShowingButtons() then
    return "hidden"
  end
  return "default"
end

return HintBar
