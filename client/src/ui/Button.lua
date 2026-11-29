local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

-- what a button drawn in code is filled and outlined with where its code gave it only the other color
local CODE_DRAWN_BACKGROUND_COLOR = {.3, .3, .3, .7}
local CODE_DRAWN_OUTLINE_COLOR = {.5, .5, .5, .7}

---@class ButtonOptions : UiElementOptions
---@field backgroundColor number[]? red, green, blue and alpha to fill the button with in code, see Button
---@field outlineColor number[]? red, green, blue and alpha to outline the button with in code, see Button
---@field onClick fun(button: Button?, inputSource: InputSource?, timeHeld: number?)?

-- Runs an action when it is clicked or selected, drawing itself from its theme's UI style file based on its current state.
---@class Button : UiElement
---@field backgroundColor number[]? the fill color the button's code gave it, nil while it has none
---@field outlineColor number[]? the outline color the button's code gave it, nil while it has none
---@field isPicked boolean whether the button is the one chosen among the buttons it is shown with, see setPicked
---@field onClick fun(button: Button?, inputSource: InputSource?, timeHeld: number?) what activating the button does
local Button = class(
  function(self, options)
    self.backgroundColor = options.backgroundColor
    self.outlineColor = options.outlineColor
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

-- Draws the button from its UI style file, or in code if its code gave it a color, as a file takes no values from code: filled,
-- solid while pressed, and then outlined. A fill with no alpha fills nothing, pressed or not.
function Button:drawSelf()
  if self.backgroundColor or self.outlineColor then
    local width, height = self.layoutRect.width, self.layoutRect.height
    local fill = self.backgroundColor or CODE_DRAWN_BACKGROUND_COLOR
    if fill[4] > 0 then
      local alpha = self.isPressed and 1 or fill[4]
      GraphicsUtil.drawRectangle("fill", 0, 0, width, height, fill[1], fill[2], fill[3], alpha)
    end
    local outline = self.outlineColor or CODE_DRAWN_OUTLINE_COLOR
    GraphicsUtil.drawRectangle("line", 0, 0, width, height, outline[1], outline[2], outline[3], outline[4])
  else
    self:drawUIStyle()
  end
end

return Button
