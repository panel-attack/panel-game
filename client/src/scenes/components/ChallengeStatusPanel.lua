local class = require("common.lib.class")
local BackingPanel = require("client.src.ui.BackingPanel")
local ChallengeModeTimeSplitsUIElement = require("client.src.graphics.ChallengeModeTimeSplitsUIElement")
local Layout = require("client.src.ui.Layout")
local MenuCardTile = require("client.src.ui.MenuCardTile")
local UIElement = require("client.src.ui.UIElement")

local PANEL_WIDTH = 184
local PADDING = {left = 6, right = 6, top = 6, bottom = 6}
local CHILD_GAP = 6

-- Splits a difficulty's localized name that ends in its level, such as Stormy (Very Hard), into the two
---@param difficultyName string
---@return string name
---@return string? level nil for a difficulty named without one
local function splitLevelFromName(difficultyName)
  local name, level = difficultyName:match("^(.-)%s*%((.+)%)$")
  if not name then
    name, level = difficultyName:match("^(.-)（(.+)）$")
  end
  return name or difficultyName, level
end

---@class ChallengeStatusPanelOptions : UiElementOptions
---@field challengeMode ChallengeMode
---@field stageIndex integer the stage being played

-- The difficulty, stage, continues and stage times of a challenge, on tiles of the menu's cards between the two stacks
---@class ChallengeStatusPanel : BackingPanel
---@field run ChallengeRun
---@field difficultyTile MenuCardTile
---@field stageTile MenuCardTile
---@field continuesTile MenuCardTile
---@field timeSplitElement UiElement
---@overload fun(options: ChallengeStatusPanelOptions): ChallengeStatusPanel
local ChallengeStatusPanel = class(
---@param self ChallengeStatusPanel
---@param options ChallengeStatusPanelOptions
function(self, options)
  self.run = options.challengeMode.run
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(PANEL_WIDTH), vertical = Layout.FIT})
  self:setLayoutRule("childAlignment", Layout.CENTER_HORIZONTALLY)
  self:setLayoutRule("padding", PADDING)
  self:setLayoutRule("childGap", CHILD_GAP)

  local name, level = splitLevelFromName(options.challengeMode.difficultyName)
  self.difficultyTile = MenuCardTile({caption = "difficulty", value = name, detail = level, centersText = true})
  self:addChild(self.difficultyTile)

  self.stageTile = MenuCardTile({caption = "challenge_stage", value = tostring(options.stageIndex), centersText = true})
  self.stageTile:setLayoutRule("sizing", {horizontal = Layout.FIT, vertical = Layout.FIT})
  self.continuesTile = MenuCardTile({caption = "challenge_continues", value = tostring(self.run:getContinues()), centersText = true})
  local row = UIElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.FIT}, childGap = CHILD_GAP}})
  for _, tile in ipairs({self.stageTile, self.continuesTile}) do
    tile:setLayoutRule("padding", MenuCardTile.NARROW_PADDING)
    row:addChild(tile)
  end
  self:addChild(row)

  local splitsHeight = (options.stageIndex + 1) * ChallengeModeTimeSplitsUIElement.ROW_HEIGHT
  self.timeSplitElement = ChallengeModeTimeSplitsUIElement({layoutRules = {sizing = Layout.fixedSize(0, splitsHeight)}},
                                                           options.challengeMode, options.stageIndex)
  self:addChild(self.timeSplitElement)
end, BackingPanel)

ChallengeStatusPanel.TYPE = "ChallengeStatusPanel"

-- Shows the run's continues, which go up when the stage is lost
function ChallengeStatusPanel:updateSelf(dt)
  self.continuesTile:setValue(tostring(self.run:getContinues()))
end

return ChallengeStatusPanel
