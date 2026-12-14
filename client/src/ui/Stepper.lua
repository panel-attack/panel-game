local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local util = require("common.lib.util")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local DebugSettings = require("client.src.debug.DebugSettings")
local UIKeyPress = require("client.src.input.UIKeyPress")
local Theme = require("client.src.mods.Theme")

-- the width and height of each arrow
local ARROW_SIZE = 24
-- the room between each arrow and the choice's name
local CHOICE_GAP = 4
local CHOICE_FONT_SIZE = 20

-- The name of one of a stepper's choices
---@class StepperChoiceName
---@field text string localization key of the name, or the name itself when translate is false
---@field translate boolean? whether to translate the text, true when nil

-- Shows the choice the stepper is on, writing its name, or nothing and no arrows when it has no choices
---@param self Stepper
local function showChoice(self)
  local hasChoices = #self.names > 0
  self.leftArrow:setVisibility(hasChoices)
  self.rightArrow:setVisibility(hasChoices)
  if hasChoices then
    local name = self.names[self.selectedIndex]
    self.choice:setText(name.text, nil, name.translate ~= false)
  else
    self.choice:setText("", nil, false)
  end
end

-- Gives the stepper the choices of the names and values and puts it on the one at the index
---@param self Stepper
---@param names StepperChoiceName[]
---@param values any[]
---@param selectedIndex integer
local function setChoices(self, names, values, selectedIndex)
  self.selectedIndex = selectedIndex
  self.values = values
  self.names = names
  self.value = values[selectedIndex]
  showChoice(self)
end

-- Steps to the choice at the index, as left, right and a tap on an arrow do, staying put past either end of the list
local function setState(self, i)
  local new_index = util.bound(1, i, #self.names)
  if i ~= new_index then
    return
  end

  self.selectedIndex = new_index
  self.value = self.values[new_index]
  showChoice(self)
  self.onChange(self.value)
end

---@class StepperOptions : UiElementOptions
---@field names StepperChoiceName[] the names of the choices, in the order of their values
---@field values any[] the choices' values
---@field selectedIndex integer? the choice it starts on, the first when nil
---@field onChange fun(value: any)? told the value of each choice stepped to

-- Picks one of a list of choices by stepping left or right, writing the current choice's name between two arrows.
---@class Stepper : UiElement
---@field names StepperChoiceName[] the names of the choices, in the order of their values
---@field values any[] the choices' values
---@field selectedIndex integer the index of the choice it is on
---@field value any the value of the choice it is on
---@field onChange fun(value: any) told the value of each choice stepped to
---@field leftArrow ImageContainer the arrow to the choice before, which a tap takes
---@field choice Label the name of the choice it is on
---@field rightArrow ImageContainer the arrow to the choice after, which a tap takes
---@overload fun(options: StepperOptions): Stepper
local Stepper = class(
  function(self, options)
    self.onChange = options.onChange or function() end
    self:setLayoutRule("childGap", CHOICE_GAP)
    self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)

    self.leftArrow = ImageContainer({image = GAME.theme:loadMenuImage("ArrowLeft"),
                                     layoutRules = {sizing = Layout.fixedSize(ARROW_SIZE, ARROW_SIZE)}})
    self.leftArrow.activate = function()
      self:setState(self.selectedIndex - 1)
    end
    self.choice = Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = CHOICE_FONT_SIZE,
                         textColorName = Theme.TEXT_COLOR_NAMES.NORMAL})
    self.rightArrow = ImageContainer({image = GAME.theme:loadMenuImage("ArrowRight"),
                                      layoutRules = {sizing = Layout.fixedSize(ARROW_SIZE, ARROW_SIZE)}})
    self.rightArrow.activate = function()
      self:setState(self.selectedIndex + 1)
    end
    self:addChild(self.leftArrow)
    self:addChild(self.choice)
    self:addChild(self.rightArrow)
    self:applyRowSelectionColors(false)

    self.color = {.5, .5, 1, .7}
    self.borderColor = {.7, .7, 1, .7}

    setChoices(self, options.names, options.values, options.selectedIndex or 1)

    self.TYPE = "Stepper"
  end,
  UIElement
)

Stepper.setChoices = setChoices
Stepper.setState = setState

-- Left and right step to the neighboring value
---@param inputSource InputSource
---@param dt number
---@return boolean
function Stepper:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.LEFT) then
    self:setState(self.selectedIndex - 1)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.RIGHT) then
    self:setState(self.selectedIndex + 1)
  else
    return false
  end
  return true
end

-- Writes the choice's name in the theme's selected color and tints the arrows with it while the selection is on the stepper's
-- row, and otherwise writes the name in the normal text color and tints the arrows in the subtitle color
---@param isRowSelected boolean
function Stepper:applyRowSelectionColors(isRowSelected)
  local choiceColorName = isRowSelected and Theme.TEXT_COLOR_NAMES.SELECTED or Theme.TEXT_COLOR_NAMES.NORMAL
  local arrowColorName = isRowSelected and Theme.TEXT_COLOR_NAMES.SELECTED or Theme.TEXT_COLOR_NAMES.SUBTITLE
  self.choice:setTextColorName(choiceColorName)
  self.leftArrow.color = Theme.getTextColor(arrowColorName)
  self.rightArrow.color = Theme.getTextColor(arrowColorName)
end

function Stepper:drawSelf()
  if DebugSettings.showUIElementBorders() then
    GraphicsUtil.setColor(self.color)
    GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height)
    GraphicsUtil.setColor(self.borderColor)
    GraphicsUtil.drawRectangle("line", 0, 0, self.layoutRect.width, self.layoutRect.height)
    GraphicsUtil.setColor(1, 1, 1, 1)
  end
end

return Stepper
