local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

local FIELD_SIZING = {horizontal = Layout.grow(180), vertical = Layout.fit(40)}

---@class FieldMenuItemOptions : MenuItemOptions
---@field title string localization key of the row's title, or the text itself when translate is false
---@field field InputField the field typed into, which whoever made the row keeps to read its value and edit it
---@field showsLength boolean? shows under the title how much of the field's limit its value takes

-- Lays out a row of a menu with a field typed into at its right, which select or a tap starts typing into.
-- The field outlives the row, so a menu showing its rows again moves the same field into the new row.
---@class FieldMenuItem : MenuItem
---@field title Label
---@field field InputField
---@field showsLength boolean whether the line under the title shows how much of the field's limit its value takes
---@field shownLength integer? the length of the value the line under the title shows, while it shows one
---@overload fun(options: FieldMenuItemOptions): FieldMenuItem
local FieldMenuItem = class(
---@param self FieldMenuItem
---@param options FieldMenuItemOptions
function(self, options)
  assert(options.field ~= nil, "A field row needs a field")
  self.field = options.field
  self.showsLength = options.showsLength == true
  if self.showsLength then
    self.shownLength = self.field.value:len()
    options.subtitle = self:getLengthText()
    options.translateSubtitle = false
  end
  self:addIconAndTexts(options)
  self.field:detach()
  self.field:setLayoutRule("sizing", FIELD_SIZING)
  self:addControl(self.field)
end, MenuItem)

FieldMenuItem.TYPE = "FieldMenuItem"
FieldMenuItem.uiStyle = "FieldMenuItem"

-- A tap anywhere on the row starts typing into its field, as a select on the row does
FieldMenuItem.activate = MenuItem.activateControl

---@return string # how much of its limit the field's value takes, in bytes as the name's limit was always counted
function FieldMenuItem:getLengthText()
  return "(" .. self.field.value:len() .. "/" .. self.field.charLimit .. ")"
end

-- Shows the value's new length under the title once typing changed it, making its text only then
---@param dt number
function FieldMenuItem:updateSelf(dt)
  if self.showsLength and self.shownLength ~= self.field.value:len() then
    self.shownLength = self.field.value:len()
    self.subtitle:setText(self:getLengthText())
  end
end

return FieldMenuItem
