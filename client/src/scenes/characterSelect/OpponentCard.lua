local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local CharacterArt = require("client.src.scenes.characterSelect.CharacterArt")
local CharacterIcon = require("client.src.scenes.characterSelect.CharacterIcon")
local LevelPicture = require("client.src.scenes.characterSelect.LevelPicture")
local LoadingPicture = require("client.src.scenes.characterSelect.LoadingPicture")
local PlayerLeagueRating = require("client.src.scenes.characterSelect.PlayerLeagueRating")
local PlayerNameplate = require("client.src.scenes.characterSelect.PlayerNameplate")
local PlayerTexts = require("client.src.scenes.characterSelect.PlayerTexts")
local ReadyMark = require("client.src.scenes.characterSelect.ReadyMark")
local WinsBadge = require("client.src.scenes.characterSelect.WinsBadge")

local HEIGHT = 136
local ART_WIDTH_SHARE = 0.3
local PADDING = {right = 14, top = 14, bottom = 14}
local LINE_HEIGHT = 48
local PART_GAP = 8
local LOADING_HEIGHT = 60
local ROW_HEIGHT = 56
local ROW_PADDING = {left = 8, right = 14, top = 0, bottom = 0}
local ROW_PART_GAP = 10
local LEAST_WIDTH_FOR_FULL_ROW_GAP = 350
local NARROW_ROW_PADDING = {left = 6, right = 8, top = 0, bottom = 0}
local NARROW_ROW_PART_GAP = 4
local ICON_SIZE = 44
local ICON_LOADING_HEIGHT = 40
local DRAW_STATES = {"card", "readyCard", "row", "readyRow"}

---@class OpponentCardOptions : UiElementOptions
---@field player Player
---@field room BattleRoom
---@field isRow boolean whether it is one line, to fit many
---@field setup MatchSetup
---@field width number

-- A player who sets up their match elsewhere, such as online: who they are, their level, league and wins, the character and stage
-- they picked and whether they are ready. A row leaves out the stage.
---@class OpponentCard : UiElement
---@field player Player
---@field options OpponentCardOptions
---@field isRow boolean
---@field characterPicture CharacterIcon
---@field nameplate PlayerNameplate
---@field leagueRating PlayerLeagueRating? nil in a room whose matches can't be ranked
---@field levelPicture LevelPicture? nil where they don't pick theirs
---@field winsBadge WinsBadge? nil in a mode that doesn't count wins
---@field readyMark ReadyMark
---@overload fun(options: OpponentCardOptions): OpponentCard
local OpponentCard = class(
---@param self OpponentCard
---@param options OpponentCardOptions
function(self, options)
  self.options = options
  self.player = options.player
  self.isRow = options.isRow
  self.nameplate = PlayerNameplate({player = self.player, room = options.room})
  self.readyMark = ReadyMark({player = self.player})
  if self.isRow then
    self:addRowParts()
  else
    self:addCardParts()
  end
  self:refreshDetail()
  if self.player:isHuman() then
    for _, signalName in ipairs({"styleChanged", "difficultyChanged", "startingSpeedChanged"}) do
      self.player:connectSignal(signalName, self, self.refreshDetail)
    end
  end
end, ui.UiElement)
OpponentCard.TYPE = "OpponentCard"
OpponentCard.uiStyle = "OpponentCard"
OpponentCard.HEIGHT = HEIGHT
OpponentCard.ROW_HEIGHT = ROW_HEIGHT

---@param picture CharacterIcon
---@param loadingHeight number
function OpponentCard:addCharacterPicture(picture, loadingHeight)
  self.characterPicture = picture
  picture:setLayoutRule("childAlignment", Layout.CENTER)
  picture:addChild(LoadingPicture.create(self.player, loadingHeight))
  self:addChild(picture)
end

-- Adds the level, the league with the rating and the wins to the line
---@param line UiElement
function OpponentCard:addStanding(line)
  local player, room, setup = self.player, self.options.room, self.options.setup
  if room:isLevelPickedBy(player) then
    self.levelPicture = LevelPicture.create(player)
    line:addChild(self.levelPicture)
  end
  if player:isHuman() and setup:canRoomBeRanked(room) then
    self.leagueRating = PlayerLeagueRating.create(player)
    line:addChild(self.leagueRating)
  end
  if setup.countsWins then
    self.winsBadge = WinsBadge.create(player, room)
    line:addChild(self.winsBadge)
  end
end

-- Lays the card out as the art at the left and beside it the name over a line with everything else
function OpponentCard:addCardParts()
  local width = self.options.width
  local artWidth = math.round(width * ART_WIDTH_SHARE)
  local lineSizing = Layout.fixedSize(width - artWidth - PADDING.right, LINE_HEIGHT)
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(HEIGHT)})
  self:addCharacterPicture(CharacterArt({player = self.player, layoutRules = {
    sizing = Layout.fixedSize(artWidth, HEIGHT), floating = Layout.floatAt("leftTop")
  }}), LOADING_HEIGHT)
  local nameLine = ui.UiElement({layoutRules = {
    sizing = lineSizing, floating = Layout.floatAt("rightTop", -PADDING.right, PADDING.top), childAlignment = Layout.CENTER_VERTICALLY
  }})
  nameLine:addChild(self.nameplate)
  self:addChild(nameLine)
  local standingLine = ui.UiElement({layoutRules = {
    sizing = lineSizing, floating = Layout.floatAt("rightBottom", -PADDING.right, -PADDING.bottom),
    childAlignment = Layout.CENTER_VERTICALLY
  }})
  local standing = ui.UiElement({layoutRules = {
    sizing = {horizontal = Layout.GROW, vertical = Layout.FIT}, childGap = PART_GAP, childAlignment = Layout.CENTER_VERTICALLY
  }})
  self:addStanding(standing)
  standingLine:addChild(standing)
  if self.readyMark then
    standingLine:addChild(self.readyMark)
  end
  self:addChild(standingLine)
end

function OpponentCard:addRowParts()
  local isNarrow = self.options.width < LEAST_WIDTH_FOR_FULL_ROW_GAP
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(ROW_HEIGHT)})
  self:setLayoutRule("padding", isNarrow and NARROW_ROW_PADDING or ROW_PADDING)
  self:setLayoutRule("childGap", isNarrow and NARROW_ROW_PART_GAP or ROW_PART_GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:addCharacterPicture(CharacterIcon({player = self.player, layoutRules = {sizing = Layout.fixedSize(ICON_SIZE, ICON_SIZE)}}),
                           ICON_LOADING_HEIGHT)
  self:addChild(self.nameplate)
  self:addStanding(self)
  if self.readyMark then
    self:addChild(self.readyMark)
  end
end

-- Shows under the name what the room says of its opponent, or the speed and difficulty of a player on classic
function OpponentCard:refreshDetail()
  local detail = self.options.room:getOpponentText()
  if not detail and self.player:isHuman() then
    detail = PlayerTexts.getClassicText(self.player)
  end
  self.nameplate:showDetail(detail)
end

---@return string[]
function OpponentCard:getAllDrawStates()
  return DRAW_STATES
end

---@return string
function OpponentCard:getCurrentDrawState()
  local isReady = self.player.settings.wantsReady
  if self.isRow then
    return isReady and "readyRow" or "row"
  end
  return isReady and "readyCard" or "card"
end

return OpponentCard
