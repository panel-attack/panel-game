local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")

---@class ButtonOptions : UiElementOptions
---@field onClick fun(button: Button?, inputSource: InputSource?, timeHeld: number?)?

-- Runs an action when it is clicked or selected, drawing itself from its theme's UI style file based on its current state.
---@class Button : UiElement
---@field isPicked boolean whether the button is the one chosen among the buttons it is shown with, see setPicked
---@field onClick fun(button: Button?, inputSource: InputSource?, timeHeld: number?) what activating the button does
local Button = class(
  function(self, options)
    self.isPicked = false

    self.onClick = options.onClick
  end,
  UIElement
)

Button.TYPE = "Button"
Button.uiStyle = "Button"
local DRAW_STATES = {"default", "pressed", "picked", "pickedPressed"}
Button.WIDTH_PADDING = 3
Button.HEIGHT_PADDING = 3

function Button:onClick()
  self:playValidationSfx()
end

---A select, a click or a tap clicks the button
---@param inputSource InputSource whose select it was; the any-player source for a click or a tap
---@param secondsHeld number? how long the click or tap was held
function Button:activate(inputSource, secondsHeld)
  self:onClick(inputSource, secondsHeld)
end

-- Marks the button as the one chosen among the buttons it is shown with, or no longer that: the option of a button group that is
-- in effect, the tool in use on a palette
---@param isPicked boolean
function Button:setPicked(isPicked)
  self.isPicked = isPicked
end

---@return string[]
function Button:getAllDrawStates()
  return DRAW_STATES
end

-- A button is pressed while a touch holds it down, and a picked button has its own state for each
---@return string
function Button:getCurrentDrawState()
  if self.isPicked then
    return self.isPressed and "pickedPressed" or "picked"
  end
  return self.isPressed and "pressed" or "default"
end

-- Draws the button from its UI style file
function Button:drawSelf()
  self:drawUIStyle()
end

return Button
