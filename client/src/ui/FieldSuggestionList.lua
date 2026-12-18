local PATH = (...):gsub('%.[^%.]+$', '')
local PopupPickerList = require(PATH .. ".PopupPickerList")
local MenuButtonGroupChoice = require(PATH .. ".MenuButtonGroupChoice")
local class = require("common.lib.class")
local util = require("common.lib.util")

---@class FieldSuggestion
---@field text string already translated
---@field detail string? already translated text set back beside it, such as a player's public id
---@field pick fun() what picking it does

-- The suggestions for what a field's text could be, listed under the field's row over the rows below while it is typed into: up and
-- down move the highlight, which a return picks, and a tap picks any. A field row shows it (see FieldMenuItemOptions), and whoever
-- made the field keeps it to give it the suggestions for each text.
---@class FieldSuggestionList : PopupPickerList
---@field suggestions FieldSuggestion[]
---@field highlightedIndex integer the suggestion a return picks
---@field placedFor number[] where the row it is under was and how big its screen was when it was placed, so it is placed again
--- only when they change
---@overload fun(options: PopupPickerListOptions): FieldSuggestionList
local FieldSuggestionList = class(
---@param self FieldSuggestionList
function(self)
  self.suggestions = {}
  self.highlightedIndex = 1
  self.placedFor = {}
end, PopupPickerList)

FieldSuggestionList.TYPE = "FieldSuggestionList"

-- Lists the suggestions, highlighting the first; the same texts keep their buttons and the highlight
---@param suggestions FieldSuggestion[]
function FieldSuggestionList:setSuggestions(suggestions)
  local isSameTexts = #suggestions == #self.suggestions
  for i, suggestion in ipairs(suggestions) do
    local shown = self.suggestions[i]
    if isSameTexts and (suggestion.text ~= shown.text or suggestion.detail ~= shown.detail) then
      isSameTexts = false
    end
  end
  self.suggestions = suggestions
  if isSameTexts then
    return
  end
  local buttons = {}
  for i, suggestion in ipairs(suggestions) do
    buttons[i] = MenuButtonGroupChoice({text = suggestion.text, detail = suggestion.detail, translate = false, onClick = function()
      self:pick(i)
    end})
    buttons[i]:setLayoutRule("sizing", PopupPickerList.CHOICE_SIZING)
  end
  self:setButtons(buttons)
  self.highlightedIndex = 1
  self:showPicked(1)
  self.placedFor = {}
end

---@return boolean # whether there is anything to suggest
function FieldSuggestionList:hasSuggestions()
  return #self.suggestions > 0
end

-- Moves the highlight to the suggestion above or below, staying on the first and last
---@param offset integer -1 for up, 1 for down
---@return boolean # whether it moved
function FieldSuggestionList:moveHighlight(offset)
  local index = util.bound(1, self.highlightedIndex + offset, #self.suggestions)
  if index == self.highlightedIndex then
    return false
  end
  self.highlightedIndex = index
  self:showPicked(index)
  return true
end

-- Picks the suggestion at the index, closing the list
---@param index integer
function FieldSuggestionList:pick(index)
  local suggestion = self.suggestions[index]
  self:hide()
  if suggestion then
    self:playValidationSfx()
    suggestion.pick()
  end
end

-- Picks the highlighted suggestion
function FieldSuggestionList:pickHighlighted()
  self:pick(self.highlightedIndex)
end

-- Returns whether any of the row shows in the parents that clip it, rather than all of it being scrolled away
---@param row UiElement
---@return boolean
local function isInView(row)
  local parent = row.parent
  while parent do
    if parent.layoutRules.clip then
      local _, y = row:getPositionRelativeToElement(parent)
      if y + row.layoutRect.height <= 0 or y >= parent.layoutRect.height then
        return false
      end
    end
    parent = parent.parent
  end
  return true
end

-- Shows the list as wide as the row and under it, or over it where there is more room, on the screen the row is on, and takes it
-- off while the row is scrolled out of view; a row not laid out yet, as one just made, is waited for
---@param row UiElement
function FieldSuggestionList:showUnder(row)
  if not row:hasCurrentLayout() then
    return
  end
  if not isInView(row) then
    self:hide()
    return
  end
  local screen = row:getSceneRoot()
  if self.parent ~= screen then
    self:detach()
    screen:addChild(self)
    self.placedFor = {}
  end
  local x, y = row:getPositionRelativeToElement(screen)
  local placedFor = self.placedFor
  if placedFor[1] ~= x or placedFor[2] ~= y or placedFor[3] ~= row.layoutRect.width or placedFor[4] ~= row.layoutRect.height
     or placedFor[5] ~= screen.layoutRect.width or placedFor[6] ~= screen.layoutRect.height then
    self:placeBeside(row, screen, row.layoutRect.width)
    placedFor[1], placedFor[2], placedFor[3], placedFor[4] = x, y, row.layoutRect.width, row.layoutRect.height
    placedFor[5], placedFor[6] = screen.layoutRect.width, screen.layoutRect.height
  end
end

-- Takes the list off its screen
function FieldSuggestionList:hide()
  if self.parent then
    self:detach()
  end
end

return FieldSuggestionList
