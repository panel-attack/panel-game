local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local OpponentCard = require("client.src.scenes.characterSelect.OpponentCard")
local PlayerTexts = require("client.src.scenes.characterSelect.PlayerTexts")

local PADDING = {left = 14, right = 14, top = 12, bottom = 14}
local CARD_GAP = 8
local PART_GAP = 8
local HEADING_HEIGHT = 20
local HEADING_FONT_SIZE = 15
local NOTE_HEIGHT = 20
local NOTE_FONT_SIZE = 14
local NOTE_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local WARNING_ICON_SIZE = 17

---@class OpponentsPanelOptions : UiElementOptions
---@field players MatchParticipant[]
---@field room BattleRoom
---@field setup MatchSetup
---@field animator Animator
---@field width number
---@field mostHeight number

-- Everyone in the room who sets up their match elsewhere, together in one panel: a card each, a line each where the cards don't
-- fit, and what the connection to them means for the match and why it is ranked or not.
---@class OpponentsPanel : MenuCard
---@field options OpponentsPanelOptions
---@field players MatchParticipant[]
---@field countLabel Label how many are ready
---@field cards OpponentCard[]
---@field list UiElement holds the cards and the ranked note, scrolling where they don't fit
---@field warning UiElement? names the player whose connection makes rollback most likely, nil for an offline room
---@field warningLabel Label?
---@field slowestPlayer MatchParticipant? whom the warning names, nil while it is hidden
---@field rankedNote Label? whether the match is ranked and why, nil in a mode that can't be
---@overload fun(options: OpponentsPanelOptions): OpponentsPanel
local OpponentsPanel = class(
---@param self OpponentsPanel
---@param options OpponentsPanelOptions
function(self, options)
  self.options = options
  self.players = options.players
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(options.width), vertical = Layout.FIT})
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childGap", PART_GAP)
  self:addChild(self:createHeading())
  self:addCards()
  if options.room.online then
    self:addWarning()
  end
  for _, player in ipairs(self.players) do
    player:connectSignal("wantsReadyChanged", self, self.refreshReadyCount)
  end
end, ui.MenuCard)
OpponentsPanel.TYPE = "OpponentsPanel"

---@param text string already translated
---@param fontSize integer
---@param colorName ThemeTextColorName
---@return Label
local function createLabel(text, fontSize, colorName)
  return ui.Label({text = text, translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = fontSize, textColorName = colorName,
                   shrinksToFit = true})
end

---@return UiElement
function OpponentsPanel:createHeading()
  local title = loc("ss_opponents", #self.players)
  if self.options.room.spectating then
    title = loc("lb_players")
  elseif #self.players == 1 then
    title = loc("ss_opponent")
  end
  local heading = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(HEADING_HEIGHT)},
                                               childAlignment = Layout.CENTER_VERTICALLY}})
  local titleLabel = createLabel(title, HEADING_FONT_SIZE, Theme.TEXT_COLOR_NAMES.ACCENT)
  titleLabel:setLayoutRule("sizing", {horizontal = Layout.GROW})
  self.countLabel = createLabel("", HEADING_FONT_SIZE, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  heading:addChild(titleLabel)
  heading:addChild(self.countLabel)
  self:refreshReadyCount()
  return heading
end

-- Counts the ready players over more than one, as a single one's card says it already
function OpponentsPanel:refreshReadyCount()
  if #self.players > 1 then
    local readyPlayers = tableUtils.filter(self.players, function(player)
      return player.settings.wantsReady
    end)
    self.countLabel:setText(loc("ss_ready_count", #readyPlayers), nil, false)
  end
end

---@param room BattleRoom
---@return number # the height of everything in a panel but its list
local function getHeightAroundList(room)
  local height = PADDING.top + PADDING.bottom + HEADING_HEIGHT + PART_GAP
  if room.online then
    height = height + NOTE_HEIGHT + PART_GAP
  end
  return height
end

---@param room BattleRoom
---@return number # the least height of a panel that shows a whole card
function OpponentsPanel.getLeastHeight(room)
  return getHeightAroundList(room) + OpponentCard.getHeight(true)
end

-- Adds a card for each player, one line each where whole cards would not all fit, and under them the ranked note
function OpponentsPanel:addCards()
  local options = self.options
  local mostHeight = options.mostHeight - getHeightAroundList(options.room)
  local isCompact = #self.players * (OpponentCard.getHeight(false) + CARD_GAP) - CARD_GAP > mostHeight
  self.list = ui.UiElement({layoutRules = {
    sizing = {horizontal = Layout.GROW, vertical = Layout.fit(nil, mostHeight)}, layoutDirection = "topToBottom", childGap = CARD_GAP,
    clip = {vertical = true}
  }})
  self:addChild(self.list)
  self.cards = {}
  for i, player in ipairs(self.players) do
    self.cards[i] = OpponentCard({player = player, room = options.room, animator = options.animator, isCompact = isCompact,
                                  countsWins = options.setup.countsWins, getText = options.setup.getOpponentText})
    self.list:addChild(self.cards[i])
  end
  if options.room.online and options.setup.canBeRanked then
    self:addRankedNote()
  end
end

function OpponentsPanel:refreshStats()
  for _, card in ipairs(self.cards) do
    card:showStats()
  end
end

function OpponentsPanel:addWarning()
  self.warning = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(NOTE_HEIGHT)}, childGap = 6,
                                              childAlignment = Layout.CENTER_VERTICALLY}})
  self.warning:addChild(ui.ImageContainer({image = GAME.theme.images.IMG_connectionWarning,
                                           layoutRules = {sizing = Layout.fixedSize(WARNING_ICON_SIZE, WARNING_ICON_SIZE)}}))
  self.warningLabel = createLabel("", NOTE_FONT_SIZE, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  self.warningLabel.textColor = ui.ConnectionWarning.WARNING_COLOR
  self.warning:addChild(self.warningLabel)
  self:addChild(self.warning)
  self:refreshWarning()
end

---@return MatchParticipant? # the player with the highest ping of those whose connection makes rollback likely
function OpponentsPanel:findSlowestPlayer()
  local slowest, highestAverage = nil, 0
  for _, player in ipairs(self.players) do
    local ping = GAME.netClient:pingOf(player.publicId)
    if ui.ConnectionWarning.rollbackLikely(ping) and ping.average > highestAverage then
      slowest, highestAverage = player, ping.average
    end
  end
  return slowest
end

function OpponentsPanel:refreshWarning()
  local slowest = self:findSlowestPlayer()
  if slowest ~= self.slowestPlayer then
    self.slowestPlayer = slowest
    if slowest then
      self.warningLabel:setText(loc("ss_rollback_likely_with", PlayerTexts.getName(slowest)), nil, false)
    end
  end
  self.warning:setHiddenAndFloating(slowest == nil)
end

function OpponentsPanel:updateSelf()
  if self.warning then
    self:refreshWarning()
  end
end

function OpponentsPanel:addRankedNote()
  local room = self.options.room
  self.rankedNote = ui.Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = NOTE_FONT_SIZE,
                              textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE, wraps = true, layoutRules = {sizing = NOTE_SIZING}})
  self.list:addChild(self.rankedNote)
  self:showRankedStatus(room.ranked, room.rankedComments)
  room:connectSignal("rankedStatusChanged", self, OpponentsPanel.showRankedStatus)
end

---@param isRanked boolean
---@param comments string? the server's reasons, one a line
function OpponentsPanel:showRankedStatus(isRanked, comments)
  local lines = {loc("ss_casual")}
  if isRanked then
    lines[1] = loc("ss_ranked")
  end
  if comments and comments ~= "" then
    lines[2] = comments
  end
  self.rankedNote:setText(table.concat(lines, "\n"), nil, false)
end

return OpponentsPanel
