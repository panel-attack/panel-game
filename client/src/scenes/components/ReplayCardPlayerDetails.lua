local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")

local SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local PADDING = {left = 14, right = 14, top = 6, bottom = 6}
local CHILD_GAP = 12
local ICON_SIZE = 28
local FALLBACK_ICON_NAME = "singlePlayer"
local DETAIL_SIZING = {horizontal = Layout.grow(0), vertical = Layout.FIT}
local NAME_FONT_SIZE = 18
local DETAIL_FONT_SIZE = 14
local CHIP_PADDING = {left = 10, right = 10, top = 4, bottom = 4}
local CHIP_FONT_SIZE = 13

-- The chip at the right of the player who won, its word on a fill drawn from its theme's UI style file.
---@class ReplayWonChip : UiElement
---@overload fun(options: UiElementOptions): ReplayWonChip
local ReplayWonChip = class(
---@param self ReplayWonChip
---@param options UiElementOptions
function(self, options)
  self:setLayoutRule("padding", CHIP_PADDING)
  self:addChild(ui.Label({text = "rp_won", fontName = Theme.FONT_NAMES.STRONG, fontSize = CHIP_FONT_SIZE,
                          textColorName = Theme.TEXT_COLOR_NAMES.PICKED}))
end, ui.UiElement)
ReplayWonChip.TYPE = "ReplayWonChip"
ReplayWonChip.uiStyle = "ReplayWonChip"

---@class ReplayCardPlayer
---@field name string already translated
---@field detail string already translated: the player's character and settings
---@field isWinner boolean whether the Won chip is at its right
---@field leavesChipRoom boolean? whether a player who didn't win leaves the chip's room empty, giving their details the room the
--- winner's have
---@field characterIcon love.Texture? the icon of the player's character, nil for one that isn't installed

-- One player of a replay on the replay browser's card, a line of their character's icon, their name and their details, with a chip
-- when they won, on a fill drawn from its theme's UI style file. The card shows each replay selected on the same lines.
---@class ReplayCardPlayerDetails : UiElement
---@field icon ImageContainer the character's icon in its own colors, or the theme's player icon in the text's color
---@field nameLabel Label
---@field detailLabel Label
---@field wonChip ReplayWonChip hidden in its room for a player who didn't win when the line leaves the chip's room, else hidden
--- and taking no room unless they won
---@overload fun(options: UiElementOptions): ReplayCardPlayerDetails
local ReplayCardPlayerDetails = class(
---@param self ReplayCardPlayerDetails
---@param options UiElementOptions
function(self, options)
  self:setLayoutRule("sizing", SIZING)
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childGap", CHILD_GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self.icon = ui.ImageContainer({image = GAME.theme:loadMenuImage("icons/" .. FALLBACK_ICON_NAME),
                                 layoutRules = {sizing = Layout.fixedSize(ICON_SIZE, ICON_SIZE)}})
  self:addChild(self.icon)
  self.nameLabel = ui.Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = NAME_FONT_SIZE,
                             textColorName = Theme.TEXT_COLOR_NAMES.NORMAL, shrinksToFit = true})
  self:addChild(self.nameLabel)
  self.detailLabel = ui.Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = DETAIL_FONT_SIZE,
                               textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE, shrinksToFit = true,
                               layoutRules = {sizing = DETAIL_SIZING}})
  self:addChild(self.detailLabel)
  self.wonChip = ReplayWonChip({})
  self:addChild(self.wonChip)
end, ui.UiElement)

ReplayCardPlayerDetails.TYPE = "ReplayCardPlayerDetails"
ReplayCardPlayerDetails.uiStyle = "ReplayCardPlayerDetails"

---@param player ReplayCardPlayer
function ReplayCardPlayerDetails:updateForPlayer(player)
  if player.characterIcon then
    self.icon:setImage(player.characterIcon, ICON_SIZE, ICON_SIZE)
    self.icon.color = nil
  else
    self.icon:setImage(GAME.theme:loadMenuImage("icons/" .. FALLBACK_ICON_NAME), ICON_SIZE, ICON_SIZE)
    self.icon.color = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL)
  end
  self.nameLabel:setText(player.name)
  self.detailLabel:setText(player.detail)
  self.wonChip:setHiddenAndFloating(not (player.isWinner or player.leavesChipRoom))
  self.wonChip:setVisibility(player.isWinner)
end

return ReplayCardPlayerDetails
