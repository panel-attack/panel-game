local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local BoostSummary = require(PATH .. ".BoostSummary")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local DateFormat = require("client.src.DateFormat")
local Theme = require("client.src.mods.Theme")

---@class StackPlateOptions : UiElementOptions
---@field stack ClientStack
---@field match ClientMatch? to show the place of the stack once it has one

-- What the plates with the name, the boost and the health of a stack share. The place of a stack that is out replaces its health.
-- That of a winner, or of any stack without room for health, is before the name.
---@class StackPlate : UiElement
---@field stack ClientStack
---@field match ClientMatch?
---@field nameLabel Label? nil without room for a name
---@field healthNumber HealthNumber? nil without room for health
---@overload fun(options: StackPlateOptions): StackPlate
local StackPlate = class(
---@param self StackPlate
---@param options StackPlateOptions
function(self, options)
  self.stack = options.stack
  self.match = options.match
end, UiElement)

StackPlate.TYPE = "StackPlate"

-- Creates the room for the name, which takes all the room that the health leaves, with the name over its boost in its middle
---@param fontSize integer
---@param boostFontSize integer 0 for no boost
---@return UiElement
function StackPlate:createNameRoom(fontSize, boostFontSize)
  self.nameLabel = Label({
    text = self.stack.player.name,
    translate = false,
    fontSize = fontSize,
    shrinksToFit = true,
    textAlign = "center",
    layoutRules = {sizing = {horizontal = Layout.GROW}}
  }, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  local nameRoom = UiElement({
    layoutRules = {
      sizing = {horizontal = Layout.GROW, vertical = Layout.GROW},
      layoutDirection = "topToBottom",
      childAlignment = Layout.CENTER
    }
  })
  nameRoom:addChild(self.nameLabel)
  local boost = self.stack.player.boost
  if boost and boostFontSize > 0 then
    nameRoom:addChild(BoostSummary({boost = boost, fontSize = boostFontSize}))
  end
  return nameRoom
end

-- Returns whether the plate shows health, rather than a place in its room or only a name
---@return boolean
function StackPlate:isShowingHealth()
  local healthNumber = self.healthNumber
  if not healthNumber or not healthNumber.isVisible then
    return false
  end
  return healthNumber.place == nil
end

-- Returns whether the plate shows the place in the room for health
---@return boolean
function StackPlate:isShowingPlaceForHealth()
  local healthNumber = self.healthNumber
  return healthNumber ~= nil and healthNumber.place ~= nil
end

-- Shows the stack's place where it belongs, and dims the name of a stack that is out
function StackPlate:updateSelf()
  local stack, match = self.stack, self.match
  local place = match and match.engine:getPlaceOfStack(stack.engine.which)
  local hasHealthToSpare, isOut = stack:hasHealthToSpare(), stack:game_ended()
  local healthNumber = self.healthNumber
  if healthNumber then
    local placeForHealth
    if isOut or not hasHealthToSpare then
      placeForHealth, place = place, nil
    end
    healthNumber:setPlace(placeForHealth)
    healthNumber:setHiddenAndFloating(not placeForHealth and not hasHealthToSpare)
  end

  local nameLabel = self.nameLabel
  if nameLabel then
    if place then
      nameLabel:setText(DateFormat.formatOrdinal(place) .. "  " .. stack.player.name)
    else
      nameLabel:setText(stack.player.name)
    end
    if isOut then
      nameLabel:setTextColorName(Theme.TEXT_COLOR_NAMES.DIMMED)
    else
      nameLabel:setTextColorName(Theme.TEXT_COLOR_NAMES.NORMAL)
    end
  end
end

return StackPlate
