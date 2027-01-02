local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local OpponentCard = require("client.src.scenes.characterSelect.OpponentCard")
local RankedNote = require("client.src.scenes.characterSelect.RankedNote")

local CARD_GAP = 8

---@class OpponentListOptions : UiElementOptions
---@field players Player[]
---@field room BattleRoom
---@field setup MatchSetup
---@field width number
---@field mostHeight number
---@field hasOnlyRows boolean? whether it shows a row each even where whole cards fit

-- Everyone in the room who sets up their match elsewhere: a card each, or a row each where the cards don't all fit with the note
-- under them, scrolling only where the rows don't fit either.
---@class OpponentList : UiElement
---@field options OpponentListOptions
---@field cards OpponentCard[]
---@field cardArea UiElement holds the cards
---@field rankedNote RankedNote? nil in a room whose matches can't be ranked
---@overload fun(options: OpponentListOptions): OpponentList
local OpponentList = class(
---@param self OpponentList
---@param options OpponentListOptions
function(self, options)
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(options.width), vertical = Layout.fit(nil, options.mostHeight)})
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childGap", CARD_GAP)
  self:setLayoutRule("clip", {vertical = true})
  self.options = options
  self.cards = {}
  self.cardArea = ui.UiElement({layoutRules = {
    sizing = {horizontal = Layout.GROW, vertical = Layout.FIT}, layoutDirection = "topToBottom", childGap = CARD_GAP
  }})
  self:addChild(self.cardArea)
  if options.setup:canRoomBeRanked(options.room) then
    local note = RankedNote({room = options.room})
    self.rankedNote = note
    self:addChild(note)
    options.room:connectSignal("rankedStatusChanged", self, self.refreshNote)
  end
  self:showCards(not options.hasOnlyRows and self:canShowWholeCards())
end, ui.UiElement)
OpponentList.TYPE = "OpponentList"
OpponentList.LEAST_HEIGHT = OpponentCard.ROW_HEIGHT

---@return boolean # whether a whole card of everyone fits, with the note under them while it shows
function OpponentList:canShowWholeCards()
  local options = self.options
  local height = #options.players * (OpponentCard.HEIGHT + CARD_GAP) - CARD_GAP
  local note = self.rankedNote
  if note and note.isVisible then
    height = height + CARD_GAP + note:measureHeight(options.width)
  end
  return height <= options.mostHeight
end

---@param areWhole boolean whether they are whole cards rather than rows
function OpponentList:showCards(areWhole)
  local options = self.options
  for i, player in ipairs(options.players) do
    if self.cards[i] then
      self.cards[i]:detach()
    end
    self.cards[i] = OpponentCard({player = player, room = options.room, isRow = not areWhole, setup = options.setup,
                                  width = options.width})
    self.cardArea:addChild(self.cards[i])
  end
end

-- Shows or hides the note, changing between whole cards and rows where that makes the other one fit
function OpponentList:refreshNote()
  assert(self.rankedNote):refresh()
  local areWhole = self:canShowWholeCards()
  if areWhole == self.cards[1].isRow then
    self:showCards(areWhole)
  end
end

-- Shows what the room says of its opponent now, such as the challenge's next stage
function OpponentList:refreshDetails()
  for _, card in ipairs(self.cards) do
    card:refreshDetail()
  end
end

return OpponentList
