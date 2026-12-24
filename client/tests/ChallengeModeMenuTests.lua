local ChallengeModeMenuScene = require("client.src.scenes.ChallengeModeMenuScene")
local ChallengeModeRecapScene = require("client.src.scenes.ChallengeModeRecapScene")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local ChallengeModeSave = require("client.src.ChallengeModeSave")
local ChallengeMode = require("client.src.ChallengeMode")
local ChallengeRun = require("client.src.ChallengeRun")
local UIKeyPress = require("client.src.input.UIKeyPress")
local logger = require("common.lib.logger")
local TestInput = require("client.tests.TestInput")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestScreen = require("client.tests.TestScreen")

local assertEqual = require("common.tests.TestUtils").assertEqual

local SAVE_NAME = "challengeModeMenuTests"

local function removeSaveFiles()
  love.filesystem.remove(ChallengeModeSave.path(SAVE_NAME))
end

-- Runs the test with a menu on a save nobody else uses, opened from Home on a navigation stack of its own, recording the
-- challenges it starts instead of starting them
---@param prepareSave fun(save: ChallengeModeSave)?
---@param test fun(menu: ChallengeModeMenuScene, save: ChallengeModeSave, started: table[], stack: NavigationStack)
local function withMenu(prepareSave, test)
  removeSaveFiles()
  local save = ChallengeModeSave.load(SAVE_NAME)
  if prepareSave then
    prepareSave(save)
  end
  local ok, err = pcall(SceneRecorder.runOnStack, MainMenuScene(), function(_, stack)
    local menu = ChallengeModeMenuScene({save = save})
    local started = {}
    menu.goToCharacterSelect = function(_, difficulty, run)
      started[#started + 1] = {difficulty = difficulty, run = run}
    end
    stack:push(menu)
    SceneRecorder.settle()
    test(menu, save, started, stack)
  end)
  removeSaveFiles()
  assert(ok, err)
end

-- Dispatches a frame in which a player makes the press to the scene the stack shows, then settles it
---@param press UIKeyPress
local function press(press)
  TestInput.dispatchToScene(GAME.navigationStack:getActiveScene(), press)
  SceneRecorder.settle()
end

---@return MenuRows # the rows of the scene the stack shows, the difficulties or a menu opened from them
local function shownMenuRows()
  return SceneRecorder.getShownMenuRows(GAME.navigationStack)
end

---@return MenuItem[] # the rows of the page the stack shows
local function items()
  return shownMenuRows().menu.menuItems
end

---@return UiElement # the card of the menu the stack shows
local function shownCard()
  return assert(shownMenuRows().card, "the menu shows a card")
end

---@return string the titles of the rows shown, joined by commas
local function rowTitles()
  local titles = {}
  for i, item in ipairs(items()) do
    titles[i] = assert(item.title).text
  end
  return table.concat(titles, ",")
end

-- Selects the row of the title on the page the stack shows and opens it
---@param title string
local function open(title)
  for i, item in ipairs(items()) do
    if assert(item.title).text == title then
      shownMenuRows().menu:setSelectedIndex(i)
      press(UIKeyPress.SELECT)
      return
    end
  end
  error("the page has no row " .. title .. ", it has " .. rowTitles())
end

local DIFFICULTY_ROW_TITLES = {"challenge_difficulty_short_1", "challenge_difficulty_short_2", "challenge_difficulty_short_3",
                               "challenge_difficulty_short_4", "challenge_difficulty_5", "challenge_difficulty_6",
                               "challenge_difficulty_7", "challenge_difficulty_8"}

---@param difficulty integer
local function openDifficulty(difficulty)
  open(DIFFICULTY_ROW_TITLES[difficulty])
end

---@param badge MenuItemBadge
---@return string the badge's value and caption
local function badgeText(badge)
  return badge.label.text .. " " .. assert(badge.captionLabel).text
end

-- Returns a run of the difficulty's 10 stages on its second, the first won
local function runOnStageTwo(difficulty)
  local run = ChallengeRun(difficulty, 10)
  run:startStage(5)
  run:finishStage(ChallengeRun.results.WIN, 600)
  return run
end

-- Saves a run that beat the difficulty's 2 stages with one continue in 250 frames
local function beatWithOneContinueIn250Frames(save, difficulty)
  local run = ChallengeRun(difficulty, 2)
  run:startStage(1)
  run:finishStage(ChallengeRun.results.LOSS, 100)
  run:startStage(2)
  run:finishStage(ChallengeRun.results.WIN, 50)
  run:startStage(3)
  run:finishStage(ChallengeRun.results.WIN, 100)
  save:saveRun(run)
end

local function testTheRowsAreEveryDifficultyUnderChallenge()
  withMenu(nil, function(menu)
    assertEqual(#DIFFICULTY_ROW_TITLES, ChallengeMode.numDifficulties, "The difficulties the test names")
    assertEqual(rowTitles(), table.concat(DIFFICULTY_ROW_TITLES, ","), "The rows")
    assertEqual(menu.page.topBar.heading.text, loc("menu_challenge"), "The heading")
    assert(menu.page.topBar.backButton.isVisible, "the menu has the back arrow, as it opens from another")
  end)
  logger.trace("passed test testTheRowsAreEveryDifficultyUnderChallenge")
end

local function testTheMenuOpensOnTheLastPlayedDifficulty()
  withMenu(function(save)
    save:saveRun(runOnStageTwo(3))
  end, function(menu)
    assertEqual(menu.menuRows.menu.selectedIndex, 3, "The row selected, the last played difficulty's")
  end)
  withMenu(nil, function(menu)
    assertEqual(menu.menuRows.menu.selectedIndex, 1, "The row selected without a played difficulty, the easiest")
  end)
  logger.trace("passed test testTheMenuOpensOnTheLastPlayedDifficulty")
end

-- A difficulty's row shows its unfinished run's stage and continues, or only its best continues when beaten with no run going
local function testADifficultysRowShowsItsStageAndContinues()
  withMenu(function(save)
    save:saveRun(runOnStageTwo(1))
    beatWithOneContinueIn250Frames(save, 2)
  end, function(menu)
    local inProgress, beaten, neverPlayed = items()[1], items()[2], items()[3]
    assertEqual(#inProgress.badges, 2, "The badges of a difficulty with a run")
    assertEqual(badgeText(inProgress.badges[1]), "2/10 " .. loc("challenge_stage"), "The run's stage")
    assertEqual(badgeText(inProgress.badges[2]), "0 " .. loc("challenge_continues"), "The run's continues")
    assertEqual(#beaten.badges, 1, "The badges of a beaten difficulty with no run, no stage among them")
    assertEqual(badgeText(beaten.badges[1]), "1 " .. loc("challenge_continues"), "A beaten difficulty's best continues")
    assertEqual(#neverPlayed.badges, 0, "The badges of a difficulty never played")
  end)
  logger.trace("passed test testADifficultysRowShowsItsStageAndContinues")
end

-- A difficulty's row is marked complete once it was ever beaten, partial while a run of it is unfinished, and unmarked before a
-- run of it starts, its title still lined up with the marked rows' titles
local function testADifficultysRowIsMarkedByHowFarItWasPlayed()
  withMenu(function(save)
    save:saveRun(runOnStageTwo(1))
    beatWithOneContinueIn250Frames(save, 2)
    beatWithOneContinueIn250Frames(save, 4)
    save:saveRun(runOnStageTwo(4))
  end, function(menu)
    local inProgress, beaten, notStarted, beatenWithRun = items()[1], items()[2], items()[3], items()[4]
    assert(assert(beaten.icon).image == GAME.theme.images.complete, "a beaten difficulty is marked complete")
    assert(assert(beatenWithRun.icon).image == GAME.theme.images.complete, "a beaten difficulty with a new run is still marked complete")
    assert(assert(inProgress.icon).image == GAME.theme.images.partial, "a difficulty with a run that was never beaten is marked partial")
    assert(not beaten.isIconTinted, "the mark is drawn in its own colors")
    assert(notStarted.icon == nil, "a difficulty not started is unmarked")
    assertEqual(assert(notStarted.title):getScreenPos(), assert(beaten.title):getScreenPos(), "The title of an unmarked row, lined up with a marked row's")
  end)
  logger.trace("passed test testADifficultysRowIsMarkedByHowFarItWasPlayed")
end

local function testWithoutAnUnfinishedRunNewGameStartsANewRunWithoutAsking()
  withMenu(nil, function(menu, _, started)
    openDifficulty(2)
    assertEqual(rowTitles(), "challenge_new_game", "The rows of a difficulty without a run")
    local topBar = SceneRecorder.getPage(GAME.navigationStack:getActiveScene()).topBar
    assertEqual(topBar.heading.text, loc("challenge_difficulty_short_2"), "The heading, the difficulty's level")
    assertEqual(topBar.crumb.text, loc("menu_challenge") .. "  ›", "The crumb, the menu it was opened from")

    open("challenge_new_game")

    assert(#started == 1 and started[1].difficulty == 2 and started[1].run == nil, "new game starts a new run of the difficulty")
  end)
  logger.trace("passed test testWithoutAnUnfinishedRunNewGameStartsANewRunWithoutAsking")
end

local function testAnUnfinishedRunCanBeContinued()
  withMenu(function(save)
    save:saveRun(runOnStageTwo(1))
  end, function(menu, save, started)
    openDifficulty(1)
    assertEqual(rowTitles(), "challenge_continue,challenge_new_game", "The rows of a difficulty with a run")

    open("challenge_continue")

    assert(#started == 1 and started[1].difficulty == 1 and started[1].run == save:getRun(1), "continue starts the run")
  end)
  logger.trace("passed test testAnUnfinishedRunCanBeContinued")
end

local function testANewGameAsksBeforeThrowingAwayTheUnfinishedRun()
  withMenu(function(save)
    save:saveRun(runOnStageTwo(1))
  end, function(menu, save, started)
    openDifficulty(1)

    open("challenge_new_game")

    assertEqual(#started, 0, "The games started before the player confirms")
    assert(save:getRun(1) ~= nil, "the run is kept until the player confirms")
    assertEqual(rowTitles(), "challenge_discard_run_confirm,back", "The warning's rows")
    assertEqual(shownMenuRows().menu.selectedIndex, 2, "The row selected, back")
    assertEqual(shownCard().children[1].text, "challenge_discard_run_warning", "The warning on the card")
  end)
  logger.trace("passed test testANewGameAsksBeforeThrowingAwayTheUnfinishedRun")
end

local function testConfirmingTheNewGameThrowsAwayTheUnfinishedRun()
  withMenu(function(save)
    save:saveRun(runOnStageTwo(1))
  end, function(menu, _, started)
    openDifficulty(1)
    open("challenge_new_game")

    open("challenge_discard_run_confirm")

    assert(ChallengeModeSave.load(SAVE_NAME):getRun(1) == nil, "the run is thrown away")
    assert(#started == 1 and started[1].difficulty == 1 and started[1].run == nil, "a new run starts")
  end)
  logger.trace("passed test testConfirmingTheNewGameThrowsAwayTheUnfinishedRun")
end

local function testBackingOutOfTheNewGameKeepsTheRunWithTheCancelSound()
  withMenu(function(save)
    save:saveRun(runOnStageTwo(1))
  end, function(menu, save, started)
    openDifficulty(1)
    open("challenge_new_game")
    local sounds = {}
    local playCancel, playValidation = GAME.theme.playCancelSfx, GAME.theme.playValidationSfx
    GAME.theme.playCancelSfx = function()
      sounds[#sounds + 1] = "cancel"
    end
    GAME.theme.playValidationSfx = function()
      sounds[#sounds + 1] = "validation"
    end

    local ok, err = pcall(press, UIKeyPress.SELECT)
    GAME.theme.playCancelSfx, GAME.theme.playValidationSfx = playCancel, playValidation
    assert(ok, err)

    assertEqual(table.concat(sounds, ","), "cancel", "The sounds backing out played")
    assert(save:getRun(1) ~= nil and #started == 0, "the run is kept and nothing starts")
    assertEqual(rowTitles(), "challenge_continue,challenge_new_game", "The rows back out returns to")
  end)
  logger.trace("passed test testBackingOutOfTheNewGameKeepsTheRunWithTheCancelSound")
end

local function testTheCardShowsTheRunsStagesContinuesAndTime()
  withMenu(function(save)
    local run = runOnStageTwo(1)
    run:startStage(6)
    run:finishStage(ChallengeRun.results.LOSS, 300)
    save:saveRun(run)
  end, function(menu)
    openDifficulty(1)
    local card = shownCard()
    assertEqual(card.heading.text, "challenge_difficulty_1", "The card's heading")
    assertEqual(card.status.text, "challenge_run_in_progress", "The difficulty's status")
    assertEqual(#card.pips, 10, "The pips, one a stage")
    assert(card.pips[1].drawState == "won" and card.pips[2].drawState == "current" and card.pips[3].drawState == "ahead",
           "the stages before the run's are won, its own is current and the rest ahead")
    assertEqual(card.stageTile.valueLabel.text, loc("challenge_stage_of", 2, 10), "The run's stage")
    assertEqual(card.continuesTile.valueLabel.text, "1", "The run's continues")
    assertEqual(card.timeTile.captionLabel.text, "challenge_total_time", "The run's time's caption")
    assertEqual(card.timeTile.valueLabel.text, frames_to_time_string(900, true), "The run's time")
    assert(card.bests == nil, "a run of a difficulty never beaten shows no bests")
  end)
  logger.trace("passed test testTheCardShowsTheRunsStagesContinuesAndTime")
end

local function testWithoutARunTheCardShowsTheStatusAndTheBestsAlone()
  withMenu(function(save)
    beatWithOneContinueIn250Frames(save, 2)
  end, function(menu)
    openDifficulty(2)
    local card = shownCard()
    assertEqual(card.status.text, "challenge_cleared", "A beaten difficulty's status")
    assert(#card.pips == 0 and card.stageTile == nil, "no run, no pips or tiles")
    assertEqual(#card.children, 2, "The card's parts without a run, the title and the bests")
    local continues, time = card.bests.children[1], card.bests.children[2]
    assertEqual(continues.children[1].text .. " " .. continues.children[2].text, "challenge_best_continues 1", "The best continues")
    assertEqual(time.children[1].text .. " " .. time.children[2].text, "challenge_best_time " .. frames_to_time_string(250, true),
                "The best time")
    press(UIKeyPress.BACK)
    openDifficulty(3)
    assertEqual(shownCard().status.text, "challenge_not_beaten", "A difficulty never beaten's status")
    assertEqual(#shownCard().children, 1, "The card's parts without a run or a win, the title alone")
  end)
  logger.trace("passed test testWithoutARunTheCardShowsTheStatusAndTheBestsAlone")
end

local function testBackLeavesTheMenu()
  withMenu(nil, function(_, _, _, stack)
    local openedFrom = stack.scenes[1]

    press(UIKeyPress.BACK)

    assert(stack:getActiveScene() == openedFrom, "back leaves the menu")
  end)
  logger.trace("passed test testBackLeavesTheMenu")
end

-- Runs the test on a navigation stack of its own showing the main menu's Single Player, with Challenge on a save nobody else
-- uses, shutting down any challenge the test starts
---@param prepareSave fun(save: ChallengeModeSave)
---@param test fun(stack: NavigationStack, singlePlayer: Scene, save: ChallengeModeSave)
local function withSinglePlayer(prepareSave, test)
  removeSaveFiles()
  local save = ChallengeModeSave.load(SAVE_NAME)
  prepareSave(save)
  local challengeModeSave, battleRoom = GAME.challengeModeSave, GAME.battleRoom
  GAME.challengeModeSave = save
  local ok, err = pcall(SceneRecorder.runOnStack, MainMenuScene(), function(_, stack)
    SceneRecorder.openRowTitled(stack, "menu_single_player")
    test(stack, stack:getActiveScene(), save)
  end)
  if GAME.battleRoom and GAME.battleRoom ~= battleRoom then
    assert(GAME.battleRoom):shutdown()
  end
  GAME.challengeModeSave, GAME.battleRoom = challengeModeSave, battleRoom
  removeSaveFiles()
  assert(ok, err)
end

-- Runs the action of the button under the element that shows the text
---@param element UiElement
---@param text string
local function activateButton(element, text)
  local button = TestScreen.findLabel(element, text)
  while button and not button.activate do
    button = button.parent
  end
  TestInput.activate(assert(button, "no button shows " .. text))
end

-- Continue goes on to the run's character select in place of Challenge's menus, so leaving it lands on Single Player, where
-- Challenge was opened, and Challenge opened again still offers to continue the run
local function testBackFromTheCharacterSelectLandsWhereChallengeWasOpened()
  withSinglePlayer(function(save)
    save:saveRun(runOnStageTwo(1))
  end, function(stack, singlePlayer)
    open("menu_challenge")
    openDifficulty(1)
    open("challenge_continue")
    local characterSelect = stack:getActiveScene()
    assertEqual(characterSelect.name, "CharacterSelectChallengeScene", "The scene Continue goes on to")
    assertEqual(#stack.scenes, 3, "The scenes up to the character select: Home, Single Player and it")

    activateButton(characterSelect.uiRoot, loc("leave"))
    SceneRecorder.settle()

    assert(stack:getActiveScene() == singlePlayer, "back from the character select lands on Single Player")
    open("menu_challenge")
    openDifficulty(1)
    assertEqual(rowTitles(), "challenge_continue,challenge_new_game", "The rows of the difficulty opened again")
  end)
  logger.trace("passed test testBackFromTheCharacterSelectLandsWhereChallengeWasOpened")
end

-- The recap at the end of a run started from Single Player leaves for Single Player, where Challenge was opened
local function testTheEndOfARunStartedFromSinglePlayerLandsOnSinglePlayer()
  withSinglePlayer(function() end, function(stack, singlePlayer)
    open("menu_challenge")
    openDifficulty(1)
    open("challenge_new_game")
    local challengeMode = GAME.battleRoom
    local recap = ChallengeModeRecapScene({challengeMode = challengeMode})
    stack:push(recap)
    recap.recapStartTime = love.timer.getTime() - recap.minDisplayTime

    recap:leaveIfShownLongEnough()

    assert(stack:getActiveScene() == singlePlayer, "the recap lands on Single Player")
  end)
  logger.trace("passed test testTheEndOfARunStartedFromSinglePlayerLandsOnSinglePlayer")
end

testTheRowsAreEveryDifficultyUnderChallenge()
testTheMenuOpensOnTheLastPlayedDifficulty()
testADifficultysRowShowsItsStageAndContinues()
testADifficultysRowIsMarkedByHowFarItWasPlayed()
testWithoutAnUnfinishedRunNewGameStartsANewRunWithoutAsking()
testAnUnfinishedRunCanBeContinued()
testANewGameAsksBeforeThrowingAwayTheUnfinishedRun()
testConfirmingTheNewGameThrowsAwayTheUnfinishedRun()
testBackingOutOfTheNewGameKeepsTheRunWithTheCancelSound()
testTheCardShowsTheRunsStagesContinuesAndTime()
testWithoutARunTheCardShowsTheStatusAndTheBestsAlone()
testBackLeavesTheMenu()
testBackFromTheCharacterSelectLandsWhereChallengeWasOpened()
testTheEndOfARunStartedFromSinglePlayerLandsOnSinglePlayer()
