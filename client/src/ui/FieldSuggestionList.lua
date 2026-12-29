local PATH = (...):gsub('%.[^%.]+$', '')
local PopupPickerList = require(PATH .. ".PopupPickerList")
local MenuButtonGroupChoice = require(PATH .. ".MenuButtonGroupChoice")
local class = require("common.lib.class")

---@class FieldSuggestion
---@field text string already translated
---@field detail string? already translated text set back beside it, such as a player's public id
---@field pick fun() what picking it does

-- The suggestions for what a field's text could be, listed under the field's row over the rows below while it is typed into: up and
-- down move the highlight, which a return picks, and a tap picks any. A field row shows it (see FieldMenuItemOptions), and whoever
-- made the field keeps it to give it the suggestions for each text.
---@class FieldSuggestionList : PopupPickerList
---@field suggestions FieldSuggestion[]
---@overload fun(options: PopupPickerListOptions): FieldSuggestionList
local FieldSuggestionList = class(
---@param self FieldSuggestionList
function(self)
  self.suggestions = {}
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
  self:highlight(1)
end

---@return boolean # whether there is anything to suggest
function FieldSuggestionList:hasSuggestions()
  return #self.suggestions > 0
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
  end
  self:placeBeside(row, screen, row.layoutRect.width)
end

-- Takes the list off its screen
function FieldSuggestionList:hide()
  if self.parent then
    self:detach()
  end
end

return FieldSuggestionList
