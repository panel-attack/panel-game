local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")

local BOARD_GAP = 22
local BOARD_SCALE = 1
local TEXTS_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local TEXTS_PADDING = {left = 0, right = 44, top = 0, bottom = 0}
local TEXTS_GAP = 8
local EDIT_BUTTON_SIZE = 40
local EDIT_BUTTON_INSET = 16

-- The card over the puzzle menu's rows showing the selected puzzle, or the first puzzle the selected row plays: its board beside
-- its name and its description, with a button at the top right opening a single puzzle in the editor.
---@class PuzzleCard : MenuCard
---@field board StackElement
---@field heading Label
---@field description Label out of the flow while there is no description
---@field editButton ImageButton hidden while there is no puzzle to edit
---@field onEdit fun()? what the edit button does, while it is shown
---@overload fun(options: UiElementOptions): PuzzleCard
local PuzzleCard = class(
---@param self PuzzleCard
---@param options UiElementOptions
function(self, options)
  self:setLayoutRule("layoutDirection", "leftToRight")
  self:setLayoutRule("childGap", BOARD_GAP)
  self.board = ui.StackElement({scale = BOARD_SCALE})
  local texts = ui.UiElement({layoutRules = {layoutDirection = "topToBottom", sizing = TEXTS_SIZING, padding = TEXTS_PADDING,
                                             childGap = TEXTS_GAP}})
  self.heading = ui.MenuCard.createHeading({text = "", translate = false})
  self.description = ui.MenuCard.createDescription({text = "", translate = false})
  self.editButton = ui.ImageButton({
    image = GAME.theme.images.edit,
    layoutRules = {sizing = Layout.fixedSize(EDIT_BUTTON_SIZE, EDIT_BUTTON_SIZE),
                   floating = Layout.floatAt("rightTop", -EDIT_BUTTON_INSET, EDIT_BUTTON_INSET)},
    onClick = function()
      local onEdit = self.onEdit
      if onEdit then
        self:playValidationSfx()
        onEdit()
      end
    end
  })
  texts:addChild(self.heading)
  texts:addChild(self.description)
  self:addChild(self.board)
  self:addChild(texts)
  self:addChild(self.editButton)
  self:show(nil, "", nil, nil)
end, ui.MenuCard)

PuzzleCard.TYPE = "PuzzleCard"

-- Shows the board beside its name and description, and the edit button while there is something to edit
---@param stack PlayerStack? the board of the puzzle shown
---@param title string the already translated name of the puzzle or set
---@param description string? already translated
---@param onEdit fun()? opens the puzzle in the editor
function PuzzleCard:show(stack, title, description, onEdit)
  self.board:setStack(stack)
  self.heading:setText(title, nil, false)
  local hasDescription = description ~= nil and description ~= ""
  self.description:setText(hasDescription and description or "", nil, false)
  self.description:setHiddenAndFloating(not hasDescription)
  self.onEdit = onEdit
  self.editButton:setVisibility(onEdit ~= nil)
end

return PuzzleCard
