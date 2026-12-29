local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local GROWING_WIDTH_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local TITLE_GAP = 12
local PIP_SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(10)}
local PIP_GAP = 6
local BEST_FONT_SIZE = 16
local BEST_VALUE_GAP = 6
local BESTS_GAP = 28
local PIP_DRAW_STATES = {"won", "current", "ahead"}

-- One stage of a Challenge run on the card's row of stages: won, the one being played, or ahead, drawn from its theme's UI
-- style file.
---@class ChallengeStagePip : UiElement
---@field drawState "won"|"current"|"ahead"
---@overload fun(options: {drawState: "won"|"current"|"ahead"}): ChallengeStagePip
local ChallengeStagePip = class(
---@param self ChallengeStagePip
---@param options {drawState: "won"|"current"|"ahead"}
function(self, options)
  self.drawState = options.drawState
  self:setLayoutRule("sizing", PIP_SIZING)
end, ui.UiElement)
ChallengeStagePip.TYPE = "ChallengeStagePip"
ChallengeStagePip.uiStyle = "ChallengeStagePip"

---@return string[]
function ChallengeStagePip:getAllDrawStates()
  return PIP_DRAW_STATES
end

---@return string
function ChallengeStagePip:getCurrentDrawState()
  return self.drawState
end

-- Returns a best's caption and value side by side, the caption in the subtitle color
---@param caption string localization key of the caption
---@param value string the already translated value
---@return UiElement
local function createBest(caption, value)
  local best = ui.UiElement({layoutRules = {childGap = BEST_VALUE_GAP}})
  best:addChild(ui.Label({text = caption, fontSize = BEST_FONT_SIZE, shrinksToFit = true},
                         Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE))
  best:addChild(ui.Label({text = value, translate = false, fontSize = BEST_FONT_SIZE, shrinksToFit = true},
                         Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL))
  return best
end

---@class ChallengeDifficultyCardOptions : UiElementOptions
---@field difficulty integer
---@field run ChallengeRun? the difficulty's unfinished run, nil when it has none
---@field bestContinues integer? the fewest continues a run that beat it used, nil when none did
---@field bestTime integer? the fewest frames a run that beat it took, nil when none did

-- The card over an opened Challenge difficulty's rows: the difficulty's name and whether it has a run in progress or was beaten,
-- the unfinished run's stages as pips and its stage, continues and time, and the best continues and time of the runs that beat
-- it.
---@class ChallengeDifficultyCard : MenuCard
---@field heading Label the difficulty's name
---@field status Label
---@field pips ChallengeStagePip[] the unfinished run's stages, none without one
---@field stageTile MenuCardTile? nil without an unfinished run
---@field continuesTile MenuCardTile? nil without an unfinished run
---@field timeTile MenuCardTile? nil without an unfinished run
---@field bests UiElement? the best continues and time, nil for a difficulty never beaten
---@overload fun(options: ChallengeDifficultyCardOptions): ChallengeDifficultyCard
local ChallengeDifficultyCard = class(
---@param self ChallengeDifficultyCard
---@param options ChallengeDifficultyCardOptions
function(self, options)
  self:addTitle(options.difficulty, options.run, options.bestContinues ~= nil)
  self.pips = {}
  if options.run then
    self:addRun(options.run)
  end
  if options.bestContinues and options.bestTime then
    self:addBests(options.bestContinues, options.bestTime)
  end
end, ui.MenuCard)

ChallengeDifficultyCard.TYPE = "ChallengeDifficultyCard"

-- Adds the difficulty's name and, beside it, that it has a run in progress, else that it was beaten or not
---@param difficulty integer
---@param run ChallengeRun?
---@param isBeaten boolean
function ChallengeDifficultyCard:addTitle(difficulty, run, isBeaten)
  local title = ui.UiElement({layoutRules = {sizing = GROWING_WIDTH_SIZING, childGap = TITLE_GAP,
                                             childAlignment = Layout.CENTER_VERTICALLY}})
  self.heading = ui.MenuCard.createHeading({text = "challenge_difficulty_" .. difficulty})
  local status = "challenge_not_beaten"
  if run then
    status = "challenge_run_in_progress"
  elseif isBeaten then
    status = "challenge_cleared"
  end
  self.status = ui.MenuCard.createSmallLabel({text = status})
  title:addChild(self.heading)
  title:addChild(self.status)
  self:addChild(title)
end

-- Adds the run's stages as pips, then its stage, continues and time
---@param run ChallengeRun
function ChallengeDifficultyCard:addRun(run)
  local stageCount = #run.stages
  local pipRow = ui.UiElement({layoutRules = {sizing = GROWING_WIDTH_SIZING, childGap = PIP_GAP}})
  for stageIndex = 1, stageCount do
    local drawState = "ahead"
    if stageIndex < run.stageIndex then
      drawState = "won"
    elseif stageIndex == run.stageIndex then
      drawState = "current"
    end
    self.pips[stageIndex] = ChallengeStagePip({drawState = drawState})
    pipRow:addChild(self.pips[stageIndex])
  end
  self:addChild(pipRow)
  self.stageTile = ui.MenuCardTile({caption = "challenge_stage", value = loc("challenge_stage_of", run.stageIndex, stageCount)})
  self.continuesTile = ui.MenuCardTile({caption = "challenge_continues", value = tostring(run:getContinues())})
  self.timeTile = ui.MenuCardTile({caption = "challenge_total_time", value = frames_to_time_string(run:getTime(), true)})
  self:addChild(ui.MenuCard.createTileRow({self.stageTile, self.continuesTile, self.timeTile}))
end

-- Adds the fewest continues and frames of the runs that beat the difficulty
---@param bestContinues integer
---@param bestTime integer
function ChallengeDifficultyCard:addBests(bestContinues, bestTime)
  local bests = ui.UiElement({layoutRules = {sizing = GROWING_WIDTH_SIZING, childGap = BESTS_GAP}})
  bests:addChild(createBest("challenge_best_continues", tostring(bestContinues)))
  bests:addChild(createBest("challenge_best_time", frames_to_time_string(bestTime, true)))
  self.bests = bests
  self:addChild(bests)
end

return ChallengeDifficultyCard
