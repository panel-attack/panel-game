local PuzzleMenuScene = require("client.src.scenes.PuzzleMenuScene")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local BattleRoom = require("client.src.BattleRoom")
local GameModes = require("common.data.GameModes")
local PuzzleGameScene = require("client.src.scenes.PuzzleGameScene")
local PuzzleSetIterator = require("client.src.PuzzleSetIterator")
local PuzzleSet = require("client.src.PuzzleSet")
local PuzzleLibrary = require("client.src.PuzzleLibrary")
local Scores = require("client.src.scores")
local Puzzle = require("common.engine.Puzzle")
local UIKeyPress = require("client.src.input.UIKeyPress")
local input = require("client.src.inputManager")
local logger = require("common.lib.logger")
local TestInput = require("client.tests.TestInput")
local SceneRecorder = require("client.tests.SceneRecorder")
local TrackRecorder = require("client.tests.TrackRecorder")
local Scene = require("client.src.scenes.Scene")
local Character = require("client.src.mods.Character")

local assertEqual = require("common.tests.TestUtils").assertEqual

local settle = SceneRecorder.settle

-- Runs the test with a puzzle menu on a puzzle battle room whose player has a device, opened from Home on a navigation stack of
-- its own, recording the games it starts instead of starting them, and puts the puzzle settings back after it
---@param test fun(menu: PuzzleMenuScene, started: table[], stack: NavigationStack)
local function withMenu(test)
  local battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_PUZZLE), PuzzleGameScene, false)
  assert(battleRoom)
  battleRoom.players[1]:restrictInputs(input.inputConfigurations[1])
  local level, randomColors = config.puzzle_level, config.puzzle_randomColors
  local ok, err = pcall(SceneRecorder.runOnStack, MainMenuScene(), function(_, stack)
    local menu = PuzzleMenuScene({battleRoom = battleRoom})
    local started = {}
    menu.startGame = function(_, puzzleSet, puzzleSetIterator)
      started[#started + 1] = {puzzleSet = puzzleSet, iterator = puzzleSetIterator}
    end
    stack:push(menu)
    settle()
    test(menu, started, stack)
  end)
  config.puzzle_level, config.puzzle_randomColors = level, randomColors
  battleRoom:shutdown()
  assert(ok, err)
end

-- Dispatches a frame in which a player makes the press to the scene the stack shows, then settles it
---@param press UIKeyPress
local function press(press)
  TestInput.dispatchToScene(GAME.navigationStack:getActiveScene(), press)
  settle()
end

---@return MenuPage # the page of the scene the stack shows
local function shownPage()
  return GAME.navigationStack:getActiveScene().page
end

---@return MenuRows # the rows of the scene the stack shows
local function shownMenuRows()
  return SceneRecorder.getShownMenuRows(GAME.navigationStack)
end

---@return UiElement # the card of the menu the stack shows
local function shownCard()
  return assert(shownMenuRows().card, "the menu shows a card")
end

-- Returns the indices of the first set from the set on that has puzzles of its own, depth first, nil when none has
---@param puzzleSet PuzzleSet
---@param indices integer[] the set's own indices from the root
---@return integer[]?
local function findSetWithPuzzles(puzzleSet, indices)
  if #indices > 0 and #puzzleSet.puzzles > 0 then
    return indices
  end
  for i, child in ipairs(puzzleSet.puzzleSets) do
    local childIndices = {unpack(indices)}
    childIndices[#childIndices + 1] = i
    local found = findSetWithPuzzles(child, childIndices)
    if found then
      return found
    end
  end
end

-- Returns the indices of the first set below the root that has puzzles of its own, depth first
---@param rootPuzzleSet PuzzleSet
---@return integer[]
local function firstSetWithPuzzles(rootPuzzleSet)
  return assert(findSetWithPuzzles(rootPuzzleSet, {}), "a set has puzzles of its own")
end

---@return string the titles of the shown menu's rows, joined by commas
local function rowTitles()
  local titles = {}
  for i, row in ipairs(shownMenuRows().shownRows) do
    titles[i] = row.title
  end
  return table.concat(titles, ", ")
end

---@param title string
---@return integer index
---@return MenuRow
local function rowTitled(title)
  for i, row in ipairs(shownMenuRows().shownRows) do
    if row.title == title then
      return i, row
    end
  end
  error("no row titled " .. title .. ", the rows are " .. rowTitles())
end

-- Selects the row of the title
---@param title string
local function selectRow(title)
  shownMenuRows().menu:setSelectedIndex((rowTitled(title)))
  settle()
end

-- Opens the row of the title on the shown menu
---@param title string
local function openRowTitled(title)
  shownMenuRows():openRow(select(2, rowTitled(title)))
  settle()
end

-- Opens the sets down to the indices through their rows, returning the set opened last
---@param menu PuzzleMenuScene
---@param indices integer[]
---@return PuzzleSet
local function openSets(menu, indices)
  local puzzleSet = menu.rootPuzzleSet
  for _, index in ipairs(indices) do
    puzzleSet = puzzleSet.puzzleSets[index]
    openRowTitled(puzzleSet.localizedSetName)
  end
  return puzzleSet
end

-- Opens the set's Options row, the menu of its level and random colors settings
local function openOptions()
  openRowTitled(loc("mm_options"))
end

---@param index integer
---@return string
local function puzzleTitle(index)
  return loc("rp_browser_info_puzzle") .. " " .. index
end

---@param title string
---@return love.Texture[] the pictures of the marks of the shown menu's row of the title
local function marksOf(title)
  local index = rowTitled(title)
  local images = {}
  for i, mark in ipairs(shownMenuRows().menu.menuItems[index].marks) do
    images[i] = mark.image
  end
  return images
end

---@param title string
---@return love.Texture? # the picture left of the title of the shown menu's row of the title, its complete or partial check
local function iconOf(title)
  local icon = shownMenuRows().menu.menuItems[rowTitled(title)].icon
  return icon and icon.image
end

local function testTheTopListsTheTopSetsUnderTheRootSetsName()
  withMenu(function(menu)
    local expected = {}
    for i, puzzleSet in ipairs(menu.rootPuzzleSet.puzzleSets) do
      expected[i] = puzzleSet.localizedSetName
    end
    assertEqual(rowTitles(), table.concat(expected, ", "), "The top rows")
    assertEqual(menu.page.topBar.heading.text, menu.rootPuzzleSet.localizedSetName, "The heading, the root set's name")
    assert(menu.page.topBar.backButton.isVisible, "the top has the back arrow, as the menu opens from another")
  end)
  logger.trace("passed test testTheTopListsTheTopSetsUnderTheRootSetsName")
end

local function testASetListsStartItsSetsItsPuzzlesTrainingAndOptions()
  withMenu(function(menu)
    local indices = firstSetWithPuzzles(menu.rootPuzzleSet)
    local puzzleSet = openSets(menu, indices)

    local expected = {loc("start")}
    for _, child in ipairs(puzzleSet.puzzleSets) do
      expected[#expected + 1] = child.localizedSetName
    end
    for i = 1, #puzzleSet.puzzles do
      expected[#expected + 1] = puzzleTitle(i)
    end
    local trainingCount = PuzzleSetIterator.makeTrainingOrderIterator(menu.rootPuzzleSet, indices, menu.puzzleLibrary):totalPuzzleCount()
    if trainingCount > 0 then
      expected[#expected + 1] = loc("puzzle_training")
    end
    expected[#expected + 1] = loc("mm_options")
    assertEqual(rowTitles(), table.concat(expected, ", "), "The set's rows")
    assertEqual(shownPage().topBar.heading.text, puzzleSet.localizedSetName, "The heading, the set's name")
    if trainingCount > 0 then
      local training = shownMenuRows().menu.menuItems[rowTitled(loc("puzzle_training"))]
      assertEqual(training.badges[1].label.text, tostring(trainingCount), "The training row's badge, how many it can pick from")
    end
  end)
  logger.trace("passed test testASetListsStartItsSetsItsPuzzlesTrainingAndOptions")
end

local function testOptionsOpensTheLevelAndRandomColorsSettings()
  withMenu(function(menu)
    local puzzleSet = openSets(menu, firstSetWithPuzzles(menu.rootPuzzleSet))

    openOptions()

    assertEqual(rowTitles(), "level, randomColors", "The options' rows, localization keys")
    assertEqual(shownPage().topBar.heading.text, loc("mm_options"), "The heading")
    local items = shownMenuRows().menu.menuItems
    assertEqual(items[1].title.text, "level", "The level row's title, a localization key")
    assertEqual(items[2].title.text, "randomColors", "The random colors row's title, a localization key")
    assert(items[1].slider.min == 1 and items[1].slider.max == #GAME.theme.images.IMG_levels, "the slider runs over the levels")
    assert(items[2].switch ~= nil, "random colors is a switch")
    press(UIKeyPress.BACK)
    assertEqual(shownPage().topBar.heading.text, puzzleSet.localizedSetName, "The heading back, the set's name")
  end)
  logger.trace("passed test testOptionsOpensTheLevelAndRandomColorsSettings")
end

local function testReturningFromAGameWithOptionsOpenKeepsThem()
  withMenu(function(menu)
    openSets(menu, firstSetWithPuzzles(menu.rootPuzzleSet))
    openOptions()

    menu:refresh()

    assertEqual(rowTitles(), "level, randomColors", "The options' rows")
  end)
  logger.trace("passed test testReturningFromAGameWithOptionsOpenKeepsThem")
end

-- A set's page plays select_screen again after a game, which plays a stage track of its own or none
local function testASetsPagePlaysSelectScreenAgainAfterAGame()
  TrackRecorder.run({"main", "select_screen"}, function()
    withMenu(function(menu, _, stack)
      openSets(menu, firstSetWithPuzzles(menu.rootPuzzleSet))
      assertEqual(TrackRecorder.playingTrack(), "select_screen", "The track playing on a set's page")
      ---@class GameStandInScene : Scene
      local game = Scene({})
      game.name = "GameStandInScene"
      stack:push(game)
      assertEqual(TrackRecorder.playingTrack(), nil, "The track playing on the game")
      stack:pop()
      settle()
      assertEqual(TrackRecorder.playingTrack(), "select_screen", "The track playing on the set's page after the game")
    end)
  end)
  logger.trace("passed test testASetsPagePlaysSelectScreenAgainAfterAGame")
end

local function testTheSettingsChangeThePuzzleConfig()
  withMenu(function(menu)
    openSets(menu, firstSetWithPuzzles(menu.rootPuzzleSet))
    openOptions()
    local items = shownMenuRows().menu.menuItems
    local randomColors = config.puzzle_randomColors == true

    items[1].slider:setValue(7, true)
    items[2].switch:setValue(not randomColors)

    assertEqual(config.puzzle_level, 7, "The puzzle level")
    assertEqual(config.puzzle_randomColors, not randomColors, "Random colors")
  end)
  logger.trace("passed test testTheSettingsChangeThePuzzleConfig")
end

local function testStartPlaysTheWholeSetAndAPuzzlePlaysFromItself()
  withMenu(function(menu, started)
    local indices = firstSetWithPuzzles(menu.rootPuzzleSet)
    local puzzleSet = openSets(menu, indices)

    openRowTitled(loc("start"))
    local lastPuzzle = #puzzleSet.puzzles
    openRowTitled(puzzleTitle(lastPuzzle))

    assert(#started == 2 and started[1].puzzleSet == menu.rootPuzzleSet, "start and the puzzle each started once")
    local wholeSet = PuzzleSetIterator.makePuzzleSetIterator(menu.rootPuzzleSet, indices)
    assertEqual(started[1].iterator:totalPuzzleCount(), wholeSet:totalPuzzleCount(), "The puzzles start plays")
    local first = started[2].iterator:nextPuzzle()
    assert(first[#first] == lastPuzzle and #first == #indices + 1, "the puzzle row plays from its puzzle")
  end)
  logger.trace("passed test testStartPlaysTheWholeSetAndAPuzzlePlaysFromItself")
end

local function testBackGoesUpASetOntoTheSetItCameFrom()
  withMenu(function(menu)
    local indices = firstSetWithPuzzles(menu.rootPuzzleSet)
    openSets(menu, indices)
    local opened = assert(menu.rootPuzzleSet:getPuzzleSetFromIndices(indices))

    press(UIKeyPress.BACK)

    local selected = shownMenuRows().shownRows[shownMenuRows().menu.selectedIndex]
    assertEqual(selected.title, opened.localizedSetName, "The row back selects")
  end)
  logger.trace("passed test testBackGoesUpASetOntoTheSetItCameFrom")
end

local function testBackAtTheTopLeavesTheMenu()
  withMenu(function(_, _, stack)
    local openedFrom = stack.scenes[1]

    press(UIKeyPress.BACK)

    assert(stack:getActiveScene() == openedFrom, "back at the top leaves the menu")
  end)
  logger.trace("passed test testBackAtTheTopLeavesTheMenu")
end

-- A player who loses their device on a set's menu is asked for one over that menu, and backing out of the question leaves
-- Puzzles, whichever of its menus was shown
local function testAPlayerWithoutADeviceIsAskedForOneOverASetsMenu()
  withMenu(function(menu, _, stack)
    local openedFrom = stack.scenes[1]
    openSets(menu, firstSetWithPuzzles(menu.rootPuzzleSet))
    menu.battleRoom.players[1]:unrestrictInputs()

    settle()

    local overlay = menu.inputDeviceOverlay
    assert(overlay:isActive() and overlay.parent == stack:getActiveScene().uiRoot, "the question shows over the set's menu")
    overlay:onBackPressed()
    assert(stack:getActiveScene() == openedFrom, "backing out of the question leaves Puzzles")
  end)
  logger.trace("passed test testAPlayerWithoutADeviceIsAskedForOneOverASetsMenu")
end

local function testTheCardShowsTheBoardAndDescriptionWithEditOnlyForAPuzzle()
  withMenu(function(menu)
    local indices = firstSetWithPuzzles(menu.rootPuzzleSet)
    local puzzleSet = openSets(menu, indices)
    local card = shownCard()
    assertEqual(card.TYPE, "PuzzleCard", "The kind of card the set's menu shows")

    selectRow(puzzleTitle(1))
    local puzzle = puzzleSet.puzzles[1]
    assert(card.board.stack ~= nil, "a puzzle shows its board")
    assertEqual(card.heading.text, puzzleTitle(1), "The heading, the puzzle's row")
    assertEqual(card.description.text, puzzle.helpDescription or "", "The description, the puzzle's")
    assert(card.editButton.isVisible, "a puzzle can be edited")

    selectRow(loc("start"))
    assert(card.board.stack ~= nil and not card.editButton.isVisible, "start shows the set's first board and no edit")
    assertEqual(card.heading.text, puzzleSet.localizedSetName, "The heading of start, the set's name")
    assertEqual(card.description.text, puzzleSet.localizedDescription or "", "The description of start, the set's")

    selectRow(loc("puzzle_training"))
    assertEqual(card.heading.text, loc("puzzle_training"), "The heading of training, without the count its badge shows")

    selectRow(loc("mm_options"))
    assertEqual(card.heading.text, puzzleSet.localizedSetName, "The heading of options, the set they are in")
    openOptions()
    card = shownCard()
    assertEqual(card.TYPE, "PuzzleCard", "The kind of card the options show")
    selectRow("level")
    assertEqual(card.heading.text, puzzleSet.localizedSetName, "The heading of a setting, the set it is in")
    assert(card.board.stack ~= nil and not card.editButton.isVisible, "a setting shows the set's first board and no edit")
  end)
  logger.trace("passed test testTheCardShowsTheBoardAndDescriptionWithEditOnlyForAPuzzle")
end

-- A set's menu and its Options each show a card of their own, and back from the Options shows the set's again
local function testEachMenuShowsACardOfItsOwn()
  withMenu(function(menu)
    openSets(menu, firstSetWithPuzzles(menu.rootPuzzleSet))
    local setCard = shownCard()
    selectRow(loc("mm_options"))
    openOptions()
    local optionsCard = shownCard()
    assert(optionsCard ~= setCard, "the options show a card of their own")
    assert(setCard:getRoot() ~= GAME.uiRoot, "the set's card isn't shown with the options")
    press(UIKeyPress.BACK)
    assert(shownCard() == setCard and setCard:getRoot() == GAME.uiRoot, "back shows the set's card again")
  end)
  logger.trace("passed test testEachMenuShowsACardOfItsOwn")
end

-- Returns whether the element or one under it draws the hint mark
---@param element UiElement
---@return boolean
local function showsAHint(element)
  if element.image == GAME.theme.images.hint then
    return true
  end
  for _, child in ipairs(element.children) do
    if showsAHint(child) then
      return true
    end
  end
  return false
end

local function testTheCardOfAPuzzleWithAHintDoesNotShowIt()
  withMenu(function(menu)
    local indices = firstSetWithPuzzles(menu.rootPuzzleSet)
    local puzzleSet = assert(menu.rootPuzzleSet:getPuzzleSetFromIndices(indices))
    puzzleSet.puzzles[1].solution = ""
    openSets(menu, indices)

    selectRow(puzzleTitle(1))

    assert(not showsAHint(shownCard()), "the card shows no hint mark")
  end)
  logger.trace("passed test testTheCardOfAPuzzleWithAHintDoesNotShowIt")
end

local function testTheDescriptionWrapsBesideTheBoardClearOfTheEditButton()
  withMenu(function(menu)
    openSets(menu, firstSetWithPuzzles(menu.rootPuzzleSet))
    selectRow(puzzleTitle(1))
    local card = shownCard()
    card.description:setText(string.rep("a description that wraps ", 20), nil, false)
    card.description:setHiddenAndFloating(false)

    settle()

    local cardX = card:getScreenPos()
    local boardX = card.board:getScreenPos()
    local descriptionX = card.description:getScreenPos()
    local editX = card.editButton:getScreenPos()
    assert(descriptionX >= boardX + card.board.layoutRect.width + 22, "the description is right of the board")
    assert(descriptionX + card.description.layoutRect.width <= editX, "the description ends left of the edit button")
    assert(editX + card.editButton.layoutRect.width <= cardX + card.layoutRect.width - 16, "the edit button is inside the card")
    local oneLine = card.description:measureContentWidth()
    assert(card.description.layoutRect.width < oneLine, "the description wraps")
  end)
  logger.trace("passed test testTheDescriptionWrapsBesideTheBoardClearOfTheEditButton")
end

local function testMarksShowBeatenAndHintedPuzzlesAndTheirSets()
  withMenu(function(menu)
    local images = GAME.theme.images
    local indices = firstSetWithPuzzles(menu.rootPuzzleSet)
    local puzzleSet = assert(menu.rootPuzzleSet:getPuzzleSetFromIndices(indices))
    for _, puzzle in ipairs(puzzleSet.puzzles) do
      puzzle.solution = nil
    end
    puzzleSet.puzzles[1].solution = ""
    local scores = Scores()
    scores.puzzleRecords[puzzleSet.puzzles[1].UUID] = {{inputs = "", timestamp = to_UTC(os.time()), success = true}}
    menu.puzzleLibrary = PuzzleLibrary(scores)
    menu:refresh()
    local parentIndices = {unpack(indices, 1, #indices - 1)}
    openSets(menu, parentIndices)

    assert(iconOf(puzzleSet.localizedSetName) == (puzzleSet:isCompleted() and images.complete or images.partial),
           "the set shows it was partly beaten by its check left of its title")
    assertEqual(#marksOf(puzzleSet.localizedSetName), 0, "The marks right of a set's title")
    openRowTitled(puzzleSet.localizedSetName)
    assert(iconOf(puzzleTitle(1)) == images.complete, "a beaten puzzle shows the complete check left of its title")
    local puzzleMarks = marksOf(puzzleTitle(1))
    assert(#puzzleMarks == 1 and puzzleMarks[1] == images.hint, "a puzzle with a hint shows the hint mark right of its title")
    assert(iconOf(puzzleTitle(2)) == nil, "a puzzle not beaten has no check")
    assertEqual(#marksOf(puzzleTitle(2)), 0, "The marks of a puzzle neither beaten nor hinted")
  end)
  logger.trace("passed test testMarksShowBeatenAndHintedPuzzlesAndTheirSets")
end

local function testReturningFromAGameRebuildsTheOpenSetsRows()
  withMenu(function(menu, _, stack)
    local images = GAME.theme.images
    local indices = firstSetWithPuzzles(menu.rootPuzzleSet)
    local puzzleSet = openSets(menu, indices)
    ---@class GameStandInScene : Scene
    local game = Scene({})
    game.name = "GameStandInScene"
    stack:push(game)
    menu.puzzleLibrary.addStatisticsToPuzzleSet = function()
      for i, puzzle in ipairs(puzzleSet.puzzles) do
        puzzle.puzzleEverBeaten = i == 1
      end
    end

    stack:pop()
    settle()

    assert(iconOf(puzzleTitle(1)) == images.complete, "the beaten puzzle is marked")
    press(UIKeyPress.BACK)
    assert(iconOf(puzzleSet.localizedSetName) ~= nil, "the set above is marked")
  end)
  logger.trace("passed test testReturningFromAGameRebuildsTheOpenSetsRows")
end

---@param puzzleCount integer
---@return PuzzleSet root a root set holding one set with puzzleCount puzzles
local function rootSetWithPuzzles(puzzleCount)
  local puzzles = {}
  for i = 1, puzzleCount do
    puzzles[i] = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = i, stack = string.rep(tostring(i), 16)})
  end
  return PuzzleSet("pz_puzzles", nil, {}, {PuzzleSet("PuzzleMenuTests", nil, puzzles)})
end

-- Runs the test with a puzzle menu opened on a set of puzzleCount puzzles, for a player with an input configuration, starting
-- games for real
---@param puzzleCount integer
---@param test fun(menu: PuzzleMenuScene, player: Player)
local function withMenuOnSet(puzzleCount, test)
  local battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_PUZZLE), PuzzleGameScene, false)
  assert(battleRoom)
  local player = battleRoom.players[1]
  player:restrictInputs(input.inputConfigurations[1])
  local ok, err = pcall(SceneRecorder.runOnStack, MainMenuScene(), function(_, stack)
    local getDefaultPuzzleSet = PuzzleLibrary.getDefaultPuzzleSet
    PuzzleLibrary.getDefaultPuzzleSet = function()
      return rootSetWithPuzzles(puzzleCount)
    end
    local menu = PuzzleMenuScene({battleRoom = battleRoom})
    PuzzleLibrary.getDefaultPuzzleSet = getDefaultPuzzleSet
    stack:push(menu)
    settle()
    openSets(menu, {1})
    test(menu, player)
  end)
  battleRoom:shutdown()
  assert(ok, err)
end

local function assertStartedPuzzle(menu, expectedIndex)
  local indices = menu.battleRoom.sceneParameters.puzzleSetIterator:currentPuzzle()
  assert(indices and #indices == 2 and indices[1] == 1 and indices[2] == expectedIndex,
    "expected puzzle " .. expectedIndex .. " to start, got " .. (indices and table.concat(indices, ",") or "none"))
end

-- what the end of a match does to the player, which lets the menu start another
local function endMatch(player)
  player:setWantsReady(false)
end

local function testPressingAOnePuzzleSetsStartTwiceBeforeTheMatchLoadsStartsItOnce()
  withMenuOnSet(1, function(menu)
    openRowTitled(loc("start"))
    openRowTitled(loc("start"))

    assertStartedPuzzle(menu, 1)
  end)
  logger.trace("passed test testPressingAOnePuzzleSetsStartTwiceBeforeTheMatchLoadsStartsItOnce")
end

-- Starting a puzzle saves the config, so the level and random colors chosen in Options outlast a crash during the game
local function testStartingAPuzzleSavesTheConfig()
  withMenuOnSet(1, function(menu)
    local writeConfFile, writes = write_conf_file, 0
    write_conf_file = function()
      writes = writes + 1
    end
    local ok, err = pcall(openRowTitled, loc("start"))
    write_conf_file = writeConfFile
    assert(ok, err)
    assertEqual(writes, 1, "The times the config was written")
  end)
  logger.trace("passed test testStartingAPuzzleSavesTheConfig")
end

local function testPressingAPuzzleTwiceBeforeTheMatchLoadsStartsThatPuzzle()
  withMenuOnSet(3, function(menu)
    openRowTitled(puzzleTitle(2))
    openRowTitled(puzzleTitle(2))

    assertStartedPuzzle(menu, 2)
  end)
  logger.trace("passed test testPressingAPuzzleTwiceBeforeTheMatchLoadsStartsThatPuzzle")
end

local function testPressingTheLastPuzzleAgainAfterItsMatchEndedStartsItAgain()
  withMenuOnSet(2, function(menu, player)
    openRowTitled(puzzleTitle(2))
    endMatch(player)

    openRowTitled(puzzleTitle(2))

    assertStartedPuzzle(menu, 2)
  end)
  logger.trace("passed test testPressingTheLastPuzzleAgainAfterItsMatchEndedStartsItAgain")
end

local function testPressingTrainingTwiceBeforeTheMatchLoadsStartsItOnce()
  withMenuOnSet(1, function(menu)
    openRowTitled(loc("puzzle_training"))
    openRowTitled(loc("puzzle_training"))

    assertStartedPuzzle(menu, 1)
  end)
  logger.trace("passed test testPressingTrainingTwiceBeforeTheMatchLoadsStartsItOnce")
end

local function testPressingTrainingAgainAfterItsMatchEndedStartsItAgain()
  withMenuOnSet(1, function(menu, player)
    openRowTitled(loc("puzzle_training"))
    endMatch(player)

    openRowTitled(loc("puzzle_training"))

    assertStartedPuzzle(menu, 1)
  end)
  logger.trace("passed test testPressingTrainingAgainAfterItsMatchEndedStartsItAgain")
end

-- a puzzle start rolls a Random or bundle pick again, and the menu keeps taking input while the rolled character loads
local function testSelectingAPuzzleWhileThePlayersCharacterLoadsShowsItsPortrait()
  withMenuOnSet(2, function(menu)
    local neverLoadedCharacter = Character("client/assets/characters/__default", "PuzzleMenuTestsCharacter")
    neverLoadedCharacter:preload()
    characters[neverLoadedCharacter.id] = neverLoadedCharacter
    local previousCharacterId = GAME.localPlayer.settings.characterId
    GAME.localPlayer.settings.characterId = neverLoadedCharacter.id

    local ok, err = pcall(selectRow, puzzleTitle(2))
    GAME.localPlayer.settings.characterId = previousCharacterId
    characters[neverLoadedCharacter.id] = nil
    assert(ok, err)

    local character = shownCard().board.stack.character
    assert(character == neverLoadedCharacter, "the card shows " .. character.id .. ", not the player's character")
    assert(character:portraitImage(1), "the card draws " .. character.id .. " before its portrait loaded")
  end)
  logger.trace("passed test testSelectingAPuzzleWhileThePlayersCharacterLoadsShowsItsPortrait")
end

-- a room that can't restore its players' input configurations is not created, and the editor stays closed
local function testOpeningTheEditorWithoutARoomLeavesTheMenuOpen()
  withMenuOnSet(1, function(menu)
    local createLocalFromGameMode = BattleRoom.createLocalFromGameMode
    BattleRoom.createLocalFromGameMode = function()
      return nil
    end
    local ok, err = pcall(menu.openPuzzleEditor, menu, menu.rootPuzzleSet.puzzleSets[1], 1, {1})
    BattleRoom.createLocalFromGameMode = createLocalFromGameMode

    assert(ok, err)
  end)
  logger.trace("passed test testOpeningTheEditorWithoutARoomLeavesTheMenuOpen")
end

testTheTopListsTheTopSetsUnderTheRootSetsName()
testASetListsStartItsSetsItsPuzzlesTrainingAndOptions()
testOptionsOpensTheLevelAndRandomColorsSettings()
testReturningFromAGameWithOptionsOpenKeepsThem()
testTheSettingsChangeThePuzzleConfig()
testASetsPagePlaysSelectScreenAgainAfterAGame()
testStartPlaysTheWholeSetAndAPuzzlePlaysFromItself()
testBackGoesUpASetOntoTheSetItCameFrom()
testBackAtTheTopLeavesTheMenu()
testAPlayerWithoutADeviceIsAskedForOneOverASetsMenu()
testTheCardShowsTheBoardAndDescriptionWithEditOnlyForAPuzzle()
testEachMenuShowsACardOfItsOwn()
testTheCardOfAPuzzleWithAHintDoesNotShowIt()
testTheDescriptionWrapsBesideTheBoardClearOfTheEditButton()
testMarksShowBeatenAndHintedPuzzlesAndTheirSets()
testReturningFromAGameRebuildsTheOpenSetsRows()
testPressingAOnePuzzleSetsStartTwiceBeforeTheMatchLoadsStartsItOnce()
testStartingAPuzzleSavesTheConfig()
testPressingAPuzzleTwiceBeforeTheMatchLoadsStartsThatPuzzle()
testPressingTheLastPuzzleAgainAfterItsMatchEndedStartsItAgain()
testPressingTrainingTwiceBeforeTheMatchLoadsStartsItOnce()
testPressingTrainingAgainAfterItsMatchEndedStartsItAgain()
testOpeningTheEditorWithoutARoomLeavesTheMenuOpen()
testSelectingAPuzzleWhileThePlayersCharacterLoadsShowsItsPortrait()
