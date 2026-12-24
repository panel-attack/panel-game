local ChallengeMode = require("client.src.ChallengeMode")
local ChallengeRun = require("client.src.ChallengeRun")
local ChallengeStatusPanel = require("client.src.scenes.components.ChallengeStatusPanel")
local LevelPresets = require("common.data.LevelPresets")
local Localization = require("client.src.localization")
local PlayerStack = require("client.src.PlayerStack")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

local LONGEST_CHALLENGE_STAGE_COUNT = 12
local SMALLEST_READABLE_FONT_SIZE = 12

-- Returns the laid out panel of a challenge of the difficulty on its last stage
---@param difficulty integer
---@return ChallengeStatusPanel
local function createChallengePanel(difficulty)
  local run = ChallengeRun(difficulty, LONGEST_CHALLENGE_STAGE_COUNT)
  run.stageIndex = LONGEST_CHALLENGE_STAGE_COUNT
  local challengeMode = {difficultyName = loc("challenge_difficulty_" .. difficulty), run = run}
  local panel = ChallengeStatusPanel({challengeMode = challengeMode, stageIndex = run.stageIndex})
  panel:layOut()
  return panel
end

-- Adds a line to the failures for each of the element's texts that is cut or too small to read
---@param element UiElement
---@param what string
---@param failures string[]
local function addUnreadableTexts(element, what, failures)
  for _, child in ipairs(element.children) do
    if child.TYPE == "Label" and (child.isCut or child.shownFontSize < SMALLEST_READABLE_FONT_SIZE) then
      failures[#failures + 1] = what .. " \"" .. child.shownText .. "\" at " .. child.shownFontSize .. ", cut: " .. tostring(child.isCut)
    end
    addUnreadableTexts(child, what, failures)
  end
end

local function testEveryDifficultyIsReadableInEveryLanguage()
  local languageCode = Localization:getCurrentLanguageCode()
  local failures = {}
  for _, code in ipairs(Localization:get_list_codes()) do
    GAME:setLanguage(code)
    for difficulty = 1, #LevelPresets.CLASSIC_DIFFICULTY_NAME_KEYS do
      local panel = PlayerStack.createDifficultyPanel({difficulty = difficulty})
      panel:layOut()
      addUnreadableTexts(panel, code .. " classic", failures)
    end
    for difficulty = 1, ChallengeMode.numDifficulties do
      addUnreadableTexts(createChallengePanel(difficulty), code .. " challenge", failures)
    end
  end
  GAME:setLanguage(languageCode)
  assert(#failures == 0, table.concat(failures, "\n"))
end

local function testALevelInTheDifficultysNameIsOnItsOwnLine()
  local languageCode = Localization:getCurrentLanguageCode()
  local lines = {}
  for _, code in ipairs({"EN", "JP"}) do
    GAME:setLanguage(code)
    local tile = createChallengePanel(4).difficultyTile
    lines[code] = tile.valueLabel.shownText .. "|" .. tile.detailLabel.shownText
  end
  GAME:setLanguage(languageCode)
  assertEqual(lines.EN, "Stormy|Very Hard")
  assertEqual(lines.JP, "暴風|とても難しい")
  assert(createChallengePanel(5).difficultyTile.detailLabel == nil, "a difficulty named without its level has no line for it")
end

local function testTheLongestChallengeFitsOnTheScreen()
  local bottom = 110 + createChallengePanel(4).layoutRect.height
  assert(bottom <= 720, "the panel ends at " .. bottom)
end

local function testALostStageRaisesTheContinuesShown()
  local panel = createChallengePanel(1)
  assertEqual(panel.continuesTile.valueLabel.shownText, "0")
  panel.run:startStage(1)
  panel.run:finishStage(ChallengeRun.results.LOSS, 600)
  panel:update(0)
  assertEqual(panel.continuesTile.valueLabel.shownText, "1")
end

testEveryDifficultyIsReadableInEveryLanguage()
testALevelInTheDifficultysNameIsOnItsOwnLine()
testTheLongestChallengeFitsOnTheScreen()
testALostStageRaisesTheContinuesShown()
logger.info("passed DifficultyPanelTests")
