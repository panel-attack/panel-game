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
local RANKED_NOTE_HEIGHT = 36
local NOTE_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local WARNING_ICON_SIZE = 17
local WARNING_HEIGHT = NOTE_HEIGHT + PART_GAP
local HEIGHT_AROUND_LIST = PADDING.top + PADDING.bottom + HEADING_HEIGHT + PART_GAP

---@class OpponentsPanelOptions : UiElementOptions
---@field players Player[]
---@field room BattleRoom
---@field setup MatchSetup
---@field width number
---@field mostHeight number

-- Everyone in the room who sets up their match elsewhere, together in one panel: a card each, a line each where the cards don't
-- fit, and what the connection to them means for the match and why it is ranked or not.
---@class OpponentsPanel : MenuCard
---@field options OpponentsPanelOptions
---@field players Player[]
---@field countLabel Label how many are ready
---@field cards OpponentCard[]
---@field list UiElement holds the cards and the ranked note, scrolling where they don't fit
---@field mostListHeight number the list's most height while the warning is hidden
---@field warning UiElement? names the player whose connection makes rollback most likely, nil for an offline room
---@field warningLabel Label?
---@field slowestPlayer Player? whom the warning names, nil while it is hidden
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
  return ui.Label({text = text, translate = false, fontSize = fontSize, shrinksToFit = true}, Theme.FONT_NAMES.STRONG, colorName)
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

-- Says whether a single player is ready, or how many of several are
function OpponentsPanel:refreshReadyCount()
  local readyPlayers = tableUtils.filter(self.players, function(player)
    return player.settings.wantsReady
  end)
  if #self.players > 1 then
    self.countLabel:setText(loc("ss_ready_count", #readyPlayers), nil, false)
  else
    self.countLabel:setText(#readyPlayers == 1 and loc("ready") or "", nil, false)
  end
end

---@param room BattleRoom
---@return number # the least height of a panel that shows a whole card
function OpponentsPanel.getLeastHeight(room)
  local height = HEIGHT_AROUND_LIST + OpponentCard.getHeight(true)
  if room.online then
    height = height + WARNING_HEIGHT
  end
  return height
end

-- Adds a card for each player, one line each where whole cards, the ranked note under them and the warning would not all fit
function OpponentsPanel:addCards()
  local options = self.options
  self.mostListHeight = options.mostHeight - HEIGHT_AROUND_LIST
  local showsRankedNote = options.room.online and options.setup.canBeRanked
  local wholeHeight = #self.players * (OpponentCard.getHeight(false) + CARD_GAP) - CARD_GAP
  if options.room.online then
    wholeHeight = wholeHeight + WARNING_HEIGHT
  end
  if showsRankedNote then
    wholeHeight = wholeHeight + CARD_GAP + RANKED_NOTE_HEIGHT
  end
  local isCompact = wholeHeight > self.mostListHeight
  self.list = ui.UiElement({layoutRules = {
    sizing = {horizontal = Layout.GROW, vertical = Layout.fit(nil, self.mostListHeight)}, layoutDirection = "topToBottom",
    childGap = CARD_GAP, clip = {vertical = true}
  }})
  self:addChild(self.list)
  self.cards = {}
  for i, player in ipairs(self.players) do
    self.cards[i] = OpponentCard({player = player, room = options.room, isCompact = isCompact, panelWidth = options.width,
                                  countsWins = options.setup.countsWins})
    self.list:addChild(self.cards[i])
  end
  if showsRankedNote then
    self:addRankedNote()
  end
end

function OpponentsPanel:refreshStats()
  for _, card in ipairs(self.cards) do
    card:showStats()
  end
end

function OpponentsPanel:addWarning()
  local warning = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(NOTE_HEIGHT)}, childGap = 6,
                                               childAlignment = Layout.CENTER_VERTICALLY}})
  warning:addChild(ui.ImageContainer({image = GAME.theme.images.IMG_connectionWarning,
                                      layoutRules = {sizing = Layout.fixedSize(WARNING_ICON_SIZE, WARNING_ICON_SIZE)}}))
  local label = createLabel("", NOTE_FONT_SIZE, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  label.textColor = ui.ConnectionWarning.WARNING_COLOR
  warning:addChild(label)
  self:addChild(warning)
  self.warning, self.warningLabel = warning, label
  self:refreshWarning()
end

---@return Player? # the player with the highest ping of those whose connection makes rollback likely
function OpponentsPanel:findSlowestPlayer()
  local slowest, highestAverage = nil, 0
  for _, player in ipairs(self.players) do
    local ping = GAME.netClient:pingOf(player.publicId)
    if ping and ui.ConnectionWarning.rollbackLikely(ping) and ping.average > highestAverage then
      slowest, highestAverage = player, ping.average
    end
  end
  return slowest
end

-- Shows the warning of an online room while a connection makes rollback likely, taking its room from the list
function OpponentsPanel:refreshWarning()
  local warning, label = self.warning, self.warningLabel
  if not warning or not label then
    return
  end
  local slowest = self:findSlowestPlayer()
  if slowest ~= self.slowestPlayer then
    self.slowestPlayer = slowest
    local mostListHeight = self.mostListHeight
    if slowest then
      label:setText(loc("ss_rollback_likely_with", PlayerTexts.getName(slowest)), nil, false)
      mostListHeight = mostListHeight - WARNING_HEIGHT
    end
    self.list:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fit(nil, mostListHeight)})
  end
  warning:setHiddenAndFloating(slowest == nil)
end

function OpponentsPanel:updateSelf()
  self:refreshWarning()
end

---@param note Label
---@param isRanked boolean
---@param comments string? the server's reasons, one a line
local function showRankedStatus(note, isRanked, comments)
  local text = loc("ss_casual")
  if isRanked then
    text = loc("ss_ranked")
  end
  if comments and comments ~= "" then
    text = text .. ": " .. comments
  end
  note:setText(text, nil, false)
end

function OpponentsPanel:addRankedNote()
  local room = self.options.room
  local note = ui.Label({text = "", translate = false, fontSize = NOTE_FONT_SIZE, wraps = true, layoutRules = {sizing = NOTE_SIZING}},
                        Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  self.rankedNote = note
  self.list:addChild(note)
  showRankedStatus(note, room.ranked, room.rankedComments)
  room:connectSignal("rankedStatusChanged", note, showRankedStatus)
end

return OpponentsPanel
