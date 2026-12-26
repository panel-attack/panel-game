local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local PickableMods = require("client.src.scenes.characterSelect.PickableMods")
local LoadingPicture = require("client.src.scenes.characterSelect.LoadingPicture")
local PlayerTexts = require("client.src.scenes.characterSelect.PlayerTexts")
local PingLabel = require("client.src.scenes.characterSelect.PingLabel")
local WinsBadge = require("client.src.scenes.characterSelect.WinsBadge")

local FULL_HEIGHT = 132
local COMPACT_HEIGHT = 56
local PADDING = {left = 14, right = 10, top = 6, bottom = 6}
local PART_GAP = 12
local NARROW_PART_GAP = 8
local LEAST_WIDTH_FOR_LEAGUE_PICTURE = 320
local LINE_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local STAGE_HEIGHT = 42
local PANELS_HEIGHT = 42
local NARROW_PANELS_HEIGHT = 24
local MOD_LINE_GAP = 8
local LEVEL_SIZE = 22
local STATS_FONT_SIZE = 13
local THREE_DIGIT_PING_WIDTH = 46
local LOADING_SHARE = 0.92
local DRAW_STATES = {"default", "ready"}

---@class OpponentCardOptions : UiElementOptions
---@field player Player
---@field room BattleRoom
---@field isCompact boolean whether it is one line, without the stage and the panels, to fit many
---@field countsWins boolean
---@field panelWidth number the width of the panel the card is in

-- What a player set up elsewhere, such as online, plays with: their name, league and stats, character, stage, panels and level,
-- and whether they are ready.
---@class OpponentCard : UiElement
---@field player Player
---@field options OpponentCardOptions
---@field leagueArea UiElement holds the picture of the player's league
---@field statsLabel Label
---@field winsBadge WinsBadge? nil in a mode that doesn't count wins
---@field levelArea UiElement holds the picture of the player's level, or their classic speed and difficulty
---@field pictureAreas table<PickableModKind, UiElement> holds the picture of each mod shown
---@field characterSize number
---@field isNarrow boolean whether there is no room for the picture of the league, so the rating is in the stats
---@overload fun(options: OpponentCardOptions): OpponentCard
local OpponentCard = class(
---@param self OpponentCard
---@param options OpponentCardOptions
function(self, options)
  self.options = options
  self.player = options.player
  self.pictureAreas = {}
  self.isNarrow = options.panelWidth < LEAST_WIDTH_FOR_LEAGUE_PICTURE
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(self.getHeight(options.isCompact))})
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", {x = "left", y = "center"})
  self:setLayoutRule("childGap", 4)
  self:setLayoutRule("padding", PADDING)
  self:addChild(self:createMainLine())
  if not options.isCompact then
    self:addChild(self:createModLine())
  end
  self:showPick(PickableMods.character)
  self:showStats()
  if self.player:isHuman() then
    self:showLevel()
    self:showRating()
  end
  self:connectToPlayer()
end, ui.UiElement)
OpponentCard.TYPE = "OpponentCard"
OpponentCard.uiStyle = "OpponentCard"

---@param isCompact boolean
---@return number
function OpponentCard.getHeight(isCompact)
  return isCompact and COMPACT_HEIGHT or FULL_HEIGHT
end

---@param card OpponentCard
local function showCharacter(card)
  card:showPick(PickableMods.character)
end

---@param card OpponentCard
local function showStage(card)
  card:showPick(PickableMods.stage)
end

---@param card OpponentCard
local function showPanels(card)
  card:showPick(PickableMods.panels)
end

function OpponentCard:connectToPlayer()
  local player = self.player
  player:connectSignal(PickableMods.character.changedSignal, self, showCharacter)
  if not self.options.isCompact then
    player:connectSignal(PickableMods.stage.changedSignal, self, showStage)
    player:connectSignal(PickableMods.panels.changedSignal, self, showPanels)
  end
  player:connectSignal("winrateChanged", self, OpponentCard.showStats)
  if not player:isHuman() then
    return
  end
  if not self.options.isCompact then
    player:connectSignal("levelDataChanged", self, showPanels)
  end
  for _, signalName in ipairs({"levelChanged", "styleChanged", "difficultyChanged", "startingSpeedChanged"}) do
    player:connectSignal(signalName, self, OpponentCard.showLevel)
  end
  player:connectSignal("ratingChanged", self, OpponentCard.showRating)
  player:connectSignal("leagueChanged", self, OpponentCard.showRating)
end

---@param text string
---@param fontSize integer
---@param colorName ThemeTextColorName
---@return Label
local function createText(text, fontSize, colorName)
  return ui.Label({text = text, translate = false, fontSize = fontSize, shrinksToFit = true}, Theme.FONT_NAMES.STRONG, colorName)
end

-- Returns the player's level over their ping
---@param widthSizing LayoutSizing
---@return UiElement
function OpponentCard:createSettings(widthSizing)
  local settings = ui.UiElement({layoutRules = {
    sizing = {horizontal = widthSizing, vertical = Layout.FIT}, layoutDirection = "topToBottom", childGap = 3,
    childAlignment = {x = "right"}
  }})
  self.levelArea = ui.UiElement({})
  settings:addChild(self.levelArea)
  if self.options.room.online then
    settings:addChild(PingLabel({player = self.player, fontSize = STATS_FONT_SIZE}))
  end
  return settings
end

---@return UiElement
function OpponentCard:createMainLine()
  local player, options = self.player, self.options
  local isCompact = options.isCompact
  local gap = PART_GAP
  if self.isNarrow then
    gap = NARROW_PART_GAP
  end
  local line = ui.UiElement({layoutRules = {sizing = LINE_SIZING, childGap = gap, childAlignment = Layout.CENTER_VERTICALLY}})
  self.leagueArea = ui.UiElement({})
  line:addChild(self.leagueArea)
  local texts = ui.UiElement({layoutRules = {sizing = LINE_SIZING, layoutDirection = "topToBottom"}})
  local nameSize = 21
  if isCompact then
    nameSize = 18
  end
  texts:addChild(createText(PlayerTexts.getName(player), nameSize, Theme.TEXT_COLOR_NAMES.NORMAL))
  self.statsLabel = createText("", STATS_FONT_SIZE, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  texts:addChild(self.statsLabel)
  line:addChild(texts)
  if options.countsWins then
    self.winsBadge = WinsBadge.create(player, options.room)
    line:addChild(self.winsBadge)
  end
  if isCompact then
    line:addChild(self:createSettings(Layout.fit(THREE_DIGIT_PING_WIDTH)))
  end
  self.characterSize = 66
  if isCompact then
    self.characterSize = 44
  end
  local characterArea = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(self.characterSize, self.characterSize)}})
  self.pictureAreas[PickableMods.character] = ui.UiElement({})
  characterArea:addChild(self.pictureAreas[PickableMods.character])
  local loadingArea = ui.UiElement({layoutRules = {floating = Layout.floatAt("centerCenter")}})
  loadingArea:addChild(LoadingPicture.create(player, self.characterSize * LOADING_SHARE))
  characterArea:addChild(loadingArea)
  line:addChild(characterArea)
  return line
end

---@return UiElement
function OpponentCard:createModLine()
  local line = ui.UiElement({layoutRules = {sizing = LINE_SIZING, childGap = MOD_LINE_GAP, childAlignment = Layout.CENTER_VERTICALLY}})
  for _, kind in ipairs({PickableMods.stage, PickableMods.panels}) do
    self.pictureAreas[kind] = ui.UiElement({})
    line:addChild(self.pictureAreas[kind])
    self:showPick(kind)
  end
  line:addChild(self:createSettings(Layout.grow(THREE_DIGIT_PING_WIDTH)))
  return line
end

---@param area UiElement
local function clear(area)
  while #area.children > 0 do
    area.children[1]:detach()
  end
end

---@param area UiElement
---@param element UiElement
local function showOnly(area, element)
  clear(area)
  area:addChild(element)
end

-- Shows the player's pick, or nothing for the panels of a player who just joined online and hasn't told of them yet
---@param kind PickableModKind
function OpponentCard:showPick(kind)
  local id = self.player.settings[kind.settingName]
  if not kind.getMods()[id] then
    return
  end
  local height = self.characterSize
  if kind == PickableMods.stage then
    height = STAGE_HEIGHT
  elseif kind == PickableMods.panels then
    height = PANELS_HEIGHT
    if self.isNarrow then
      height = NARROW_PANELS_HEIGHT
    end
  end
  showOnly(self.pictureAreas[kind], kind.createPicture(id, height, self.options.room:getPanelColorCount(self.player)))
end

---@return love.Texture? # the picture of the player's league, nil without a league, on a narrow card or where the theme has none
function OpponentCard:getLeaguePicture()
  local league = self.player.league
  if self.isNarrow or not league then
    return nil
  end
  return GAME.theme:loadLeaguePicture(league.name)
end

-- Returns what the stats say of the player's rating, nil offline. The picture of the league already has the rating on it, so
-- beside one they say only how the rating changed.
---@return string?
function OpponentCard:getRatingText()
  if not self.options.room.online then
    return nil
  elseif self:getLeaguePicture() then
    return PlayerTexts.getRatingChange(self.player)
  end
  return PlayerTexts.getRatingText(self.player)
end

-- Returns the player's stats a line each, or only the first of them on a compact card. A narrow card has room for the placement
-- progress only on a line of its own, in place of the win rate.
---@return string
function OpponentCard:getStatsText()
  local stats = PlayerTexts.listStats(self.player, self:getRatingText())
  local progress
  if self.isNarrow and self.options.room.online then
    progress = PlayerTexts.getPlacementProgress(self.player)
  end
  if progress and self.options.isCompact then
    stats = {progress}
  elseif progress then
    stats = {loc("ss_provisional"), progress}
  end
  if self.options.isCompact then
    return stats[1]
  end
  return table.concat(stats, "\n")
end

-- Shows what the room says of its opponent, or else the player's stats
function OpponentCard:showStats()
  self.statsLabel:setText(self.options.room:getOpponentText() or self:getStatsText(), nil, false)
end

function OpponentCard:showLevel()
  local player = self.player
  local classicText = PlayerTexts.getClassicText(player)
  if classicText then
    showOnly(self.levelArea, createText(classicText, STATS_FONT_SIZE, Theme.TEXT_COLOR_NAMES.NORMAL))
  else
    showOnly(self.levelArea, ui.ImageContainer({image = themes[config.theme].images.IMG_levels[player.settings.level],
                                                layoutRules = {sizing = Layout.fixedSize(LEVEL_SIZE, LEVEL_SIZE)}}))
  end
end

-- Shows the rating over the picture of its league, or in the stats where there is no picture
function OpponentCard:showRating()
  self:showStats()
  local league = self.player.league
  local picture = self:getLeaguePicture()
  self.leagueArea:setHiddenAndFloating(not picture)
  if not league or not picture then
    clear(self.leagueArea)
    return
  end
  local size, fontSize = 52, 13
  if self.options.isCompact then
    size, fontSize = 40, 10
  end
  local leaguePicture = ui.ImageContainer({image = picture, layoutRules = {sizing = Layout.fixedSize(size, size)}})
  leaguePicture:addChild(ui.LeagueRatingCaption({rating = self.player.rating, leagueName = league.name, fontSize = fontSize}))
  showOnly(self.leagueArea, leaguePicture)
end

---@return string[]
function OpponentCard:getAllDrawStates()
  return DRAW_STATES
end

---@return string
function OpponentCard:getCurrentDrawState()
  return self.player.hasLoaded and self.player.settings.wantsReady and "ready" or "default"
end

return OpponentCard
