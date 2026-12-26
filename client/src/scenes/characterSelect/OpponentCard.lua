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
local ReadyStatus = require("client.src.scenes.characterSelect.ReadyStatus")
local WinsBadge = require("client.src.scenes.characterSelect.WinsBadge")

local HEIGHT = 136
local LEAST_WIDTH = 350
local ART_WIDTH_SHARE = 0.3
local PADDING = {right = 14, top = 14, bottom = 16}
local LINE_HEIGHT = 48
local PART_GAP = 8
local PLATE_HEIGHT = 44
local PLATE_REACH = 6
local PLATE_PADDING = {left = 14, right = 14, top = 0, bottom = 0}
local LOADING_HEIGHT = 60
local ROW_HEIGHT = 56
local ROW_PADDING = {left = 8, right = 14, top = 0, bottom = 0}
local ROW_PART_GAP = 10
local NARROW_ROW_PADDING = {left = 8, right = 10, top = 0, bottom = 0}
local NARROW_ROW_PART_GAP = 6
local ICON_SIZE = 44
local ICON_LOADING_HEIGHT = 40
local STATUS_WIDTH_SHARE = 0.25
local DRAW_STATES = {"card", "row", "readyRow"}
local PLATE_DRAW_STATES = {"default", "ready"}

---@class OpponentCardOptions : UiElementOptions
---@field player Player
---@field room BattleRoom
---@field isRow boolean whether it is one line, to fit many
---@field countsWins boolean
---@field width number

-- The outlined plate of a whole card saying whether its player is ready.
---@class ReadyPlate : UiElement
---@field player Player
---@overload fun(options: {player: Player, layoutRules: LayoutRules}): ReadyPlate
local ReadyPlate = class(
---@param self ReadyPlate
function(self, options)
  self.player = options.player
end, ui.UiElement)
ReadyPlate.TYPE = "ReadyPlate"
ReadyPlate.uiStyle = "ReadyPlate"

---@return string[]
function ReadyPlate:getAllDrawStates()
  return PLATE_DRAW_STATES
end

---@return string
function ReadyPlate:getCurrentDrawState()
  return self.player.settings.wantsReady and "ready" or "default"
end

-- A player who sets up their match elsewhere, such as online: who they are, their league, level and wins, the character and stage
-- they picked and whether they are ready. As a row it leaves out the wins and the stage.
---@class OpponentCard : UiElement
---@field player Player
---@field options OpponentCardOptions
---@field isRow boolean
---@field characterPicture CharacterIcon
---@field nameplate PlayerNameplate
---@field leagueRating PlayerLeagueRating? nil in an offline room
---@field levelPicture LevelPicture? nil for a computer opponent, who has no level
---@field winsBadge WinsBadge? nil on a row and in a mode that doesn't count wins
---@field readyStatus ReadyStatus
---@overload fun(options: OpponentCardOptions): OpponentCard
local OpponentCard = class(
---@param self OpponentCard
---@param options OpponentCardOptions
function(self, options)
  self.options = options
  self.player = options.player
  self.isRow = options.isRow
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
OpponentCard.LEAST_WIDTH = LEAST_WIDTH
OpponentCard.ROW_HEIGHT = ROW_HEIGHT

---@param picture CharacterIcon
---@param loadingHeight number
function OpponentCard:addCharacterPicture(picture, loadingHeight)
  self.characterPicture = picture
  picture:setLayoutRule("childAlignment", Layout.CENTER)
  picture:addChild(LoadingPicture.create(self.player, loadingHeight))
  self:addChild(picture)
end

-- Adds the name, the league with the rating and the level to the line
---@param line UiElement
function OpponentCard:addPlayerParts(line)
  local player, room = self.player, self.options.room
  self.nameplate = PlayerNameplate({player = player, room = room})
  line:addChild(self.nameplate)
  if not player:isHuman() then
    return
  end
  if room.online then
    self.leagueRating = PlayerLeagueRating.create(player)
    line:addChild(self.leagueRating)
  end
  self.levelPicture = LevelPicture.create(player)
  line:addChild(self.levelPicture)
end

-- Lays the card out as the art at the left and beside it a line on the player over the plate saying whether they are ready
function OpponentCard:addCardParts()
  local options = self.options
  local artWidth = math.round(options.width * ART_WIDTH_SHARE)
  local textWidth = options.width - artWidth - PADDING.right
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(HEIGHT)})
  self:addCharacterPicture(CharacterArt({player = self.player, layoutRules = {
    sizing = Layout.fixedSize(artWidth, HEIGHT), floating = Layout.floatAt("leftTop")
  }}), LOADING_HEIGHT)
  local line = ui.UiElement({layoutRules = {
    sizing = Layout.fixedSize(textWidth, LINE_HEIGHT), floating = Layout.floatAt("rightTop", -PADDING.right, PADDING.top),
    childGap = PART_GAP, childAlignment = Layout.CENTER_VERTICALLY
  }})
  self:addPlayerParts(line)
  if options.countsWins then
    self.winsBadge = WinsBadge.create(self.player, options.room)
    line:addChild(self.winsBadge)
  end
  self:addChild(line)
  local plateWidth = textWidth + PLATE_REACH
  local plate = ReadyPlate({player = self.player, layoutRules = {
    sizing = Layout.fixedSize(plateWidth, PLATE_HEIGHT), floating = Layout.floatAt("rightBottom", -PADDING.right, -PADDING.bottom),
    padding = PLATE_PADDING, childAlignment = Layout.CENTER_VERTICALLY
  }})
  self.readyStatus = ReadyStatus({player = self.player, mostWidth = plateWidth - PLATE_PADDING.left - PLATE_PADDING.right})
  plate:addChild(self.readyStatus)
  self:addChild(plate)
end

function OpponentCard:addRowParts()
  local width = self.options.width
  local isNarrow = width < LEAST_WIDTH
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(ROW_HEIGHT)})
  self:setLayoutRule("padding", isNarrow and NARROW_ROW_PADDING or ROW_PADDING)
  self:setLayoutRule("childGap", isNarrow and NARROW_ROW_PART_GAP or ROW_PART_GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:addCharacterPicture(CharacterIcon({player = self.player, layoutRules = {sizing = Layout.fixedSize(ICON_SIZE, ICON_SIZE)}}),
                           ICON_LOADING_HEIGHT)
  self:addPlayerParts(self)
  self.readyStatus = ReadyStatus({player = self.player, mostWidth = width * STATUS_WIDTH_SHARE})
  self:addChild(self.readyStatus)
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
  if not self.isRow then
    return "card"
  end
  return self.player.settings.wantsReady and "readyRow" or "row"
end

return OpponentCard
