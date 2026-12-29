local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local UIKeyPress = require("client.src.input.UIKeyPress")
local inputManager = require("client.src.inputManager")

local FIELD_SIZING = {horizontal = Layout.grow(180), vertical = Layout.fit(40)}
local WRAPPING_FIELD_SIZING = {horizontal = Layout.grow(180), vertical = Layout.fit(150)}
local TITLE_SIZING_BESIDE_WRAPPING_FIELD = {horizontal = Layout.FIT}

---@class FieldTypingOptions
---@field showsLength boolean? shows under the title how much of the field's limit its value takes
---@field typingHintActions HintAction[]? what the hint bar names while the field is typed into; Enter confirming and Esc
--- canceling when nil
---@field suggestionList FieldSuggestionList? what the field's text could be, listed under the row while the field is typed into
--- and there is something to suggest

-- Lays out a row of a menu with a field typed into at its right, which select or a tap starts typing into.
-- The field outlives the row, so a menu showing its rows again moves the same field into the new row.
---@class FieldMenuItem : MenuItem
---@field title Label
---@field field InputField
---@field showsLength boolean whether the line under the title shows how much of the field's limit its value takes
---@field shownLength integer? the length of the value the line under the title shows, while it shows one
---@field typingHintActions HintAction[]
---@field suggestionList FieldSuggestionList?
---@field wasEditing boolean whether the field was typed into when the row last updated
---@overload fun(options: MenuItemOptions, field: InputField, typingOptions: FieldTypingOptions?): FieldMenuItem
local FieldMenuItem = class(
---@param self FieldMenuItem
---@param options MenuItemOptions
---@param field InputField the field typed into, which whoever made the row keeps to read its value and edit it
---@param typingOptions FieldTypingOptions?
function(self, options, field, typingOptions)
  typingOptions = typingOptions or {}
  assert(field ~= nil, "A field row needs a field")
  self.field = field
  self.showsLength = typingOptions.showsLength == true
  self.typingHintActions = typingOptions.typingHintActions or {"typingConfirm", "typingCancel"}
  self.suggestionList = typingOptions.suggestionList
  self.wasEditing = self.field.isEditing == true
  if self.showsLength then
    self.shownLength = self.field.value:len()
    options.subtitle = self:getLengthText()
    options.translateSubtitle = false
  end
  self:addIconAndTexts(options)
  self.field.typingAreas = {self, self.suggestionList}
  self.field:detach()
  if self.field.wrapsText then
    self.title.parent:setLayoutRule("sizing", TITLE_SIZING_BESIDE_WRAPPING_FIELD)
    self.field:setLayoutRule("sizing", WRAPPING_FIELD_SIZING)
  else
    self.field:setLayoutRule("sizing", FIELD_SIZING)
  end
  self:addControl(self.field)
end, MenuItem)

FieldMenuItem.TYPE = "FieldMenuItem"
FieldMenuItem.uiStyle = "FieldMenuItem"

-- A tap anywhere on the row starts typing into its field, as a select on the row does
FieldMenuItem.activate = MenuItem.activateControl

-- Returns whether the keyboard's arrow key up or down is down, which a press of the menu's up or down needs to leave the field, so
-- typing a letter bound to up or down types it
---@return boolean
local function isArrowUpOrDownKeyHeld()
  local keys = inputManager.allKeys
  if keys.isDown.up or keys.isPressed.up then
    return true
  end
  return keys.isDown.down ~= nil or keys.isPressed.down ~= nil
end

-- Takes the keyboard's presses while its field is typed into, as typing takes the keys a menu opens and backs with. The arrow
-- keys up and down, which type nothing, move the suggestions' highlight while there are any, else they stop the typing and go on
-- to the menu as any controller press does.
---@param inputSource InputSource
---@param dt number
---@return boolean
function FieldMenuItem:handlePress(inputSource, dt)
  if not self.field.isEditing then
    return false
  end
  if inputManager.lastDeviceType == "controller" and inputSource:isAnyPressed() then
    self.field:stopEditing()
    return false
  end
  local direction = 0
  if inputSource:isPressedOrRepeating(UIKeyPress.UP) then
    direction = -1
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN) then
    direction = 1
  end
  if direction == 0 or not isArrowUpOrDownKeyHeld() then
    return true
  end
  local suggestionList = self.suggestionList
  if suggestionList and self:isShowingSuggestions() then
    if suggestionList:moveHighlight(direction) then
      self:playMoveSfx()
    end
    return true
  end
  self.field:stopEditing()
  return false
end

---@return boolean # whether the field is typed into with something to suggest, so the suggestions are listed
function FieldMenuItem:isShowingSuggestions()
  local suggestionList = self.suggestionList
  return suggestionList ~= nil and self.field.isEditing and suggestionList:hasSuggestions()
end

-- Returns what the hint bar names while the field is typed into, nil while it isn't
---@return HintAction[]?
function FieldMenuItem:getOwnHintActions()
  return self.field.isEditing and self.typingHintActions or nil
end

---@return string # how much of its limit the field's value takes, in bytes as the name's limit was always counted
function FieldMenuItem:getLengthText()
  return "(" .. self.field.value:len() .. "/" .. self.field.charLimit .. ")"
end

-- Lists the suggestions while the field is typed into, and shows the value's new length under the title once typing changed it,
-- making its text only then
---@param dt number
function FieldMenuItem:updateSelf(dt)
  if self.wasEditing ~= self.field.isEditing then
    self.wasEditing = self.field.isEditing
    local onHintsChanged = self.onHintsChanged
    if onHintsChanged then
      onHintsChanged()
    end
  end
  local suggestionList = self.suggestionList
  if suggestionList and self:isShowingSuggestions() then
    suggestionList:showUnder(self)
  elseif suggestionList then
    suggestionList:hide()
  end
  if self.showsLength and self.shownLength ~= self.field.value:len() then
    self.shownLength = self.field.value:len()
    self:setSubtitle(self:getLengthText(), false)
  end
end

return FieldMenuItem
