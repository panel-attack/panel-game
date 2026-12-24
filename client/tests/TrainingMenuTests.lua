local TrainingMenuScene = require("client.src.scenes.TrainingMenuScene")
local TrainingPatternCard = require("client.src.scenes.components.TrainingPatternCard")
local UIKeyPress = require("client.src.input.UIKeyPress")
local save = require("client.src.save")
local logger = require("common.lib.logger")
local TestInput = require("client.tests.TestInput")
local SceneRecorder = require("client.tests.SceneRecorder")

local assertEqual = require("common.tests.TestUtils").assertEqual

local source = TestInput.playerSource()

-- Lays the menu out, then updates it and lays it out again, as a frame and the next one do
---@param menu TrainingMenuScene
local function settle(menu)
  menu:layOut()
  menu.uiRoot:update(0)
  menu:layOut()
end

-- Runs the test with a training menu shown and focused by the test's player, recording the attack settings Go starts instead of
-- starting them
---@param test fun(menu: TrainingMenuScene, started: table[])
local function withMenu(test)
  local menu = SceneRecorder.show(TrainingMenuScene())
  menu.uiRoot:focusChild(menu.page, source)
  settle(menu)
  local started = {}
  menu.createCharacterSelect = function(_, attackSettings)
    started[#started + 1] = attackSettings
  end
  local navigationStack = GAME.navigationStack
  test(menu, started)
  GAME.navigationStack = navigationStack
end

-- Runs the test with a menu whose attack files are the ones given instead of the save's
---@param attackFiles table[]
---@param test fun(menu: TrainingMenuScene, started: table[])
local function withAttackFiles(attackFiles, test)
  local readAttackFiles = save.readAttackFiles
  save.readAttackFiles = function()
    return attackFiles, {}
  end
  withMenu(test)
  save.readAttackFiles = readAttackFiles
end

-- Dispatches a frame in which the test's player makes the press to the menu, then settles it
---@param menu TrainingMenuScene
---@param press UIKeyPress
local function press(menu, press)
  TestInput.dispatch(menu.uiRoot, source, press)
  settle(menu)
end

---@param menu TrainingMenuScene
---@return string
local function rowTitles(menu)
  local titles = {}
  for i, item in ipairs(menu.menuRows.menu.menuItems) do
    titles[i] = item.title.text
  end
  return table.concat(titles, ",")
end

---@param menu TrainingMenuScene
---@param title string
---@return MenuItem
local function itemTitled(menu, title)
  for _, item in ipairs(menu.menuRows.menu.menuItems) do
    if item.title.text == title then
      return item
    end
  end
  error("no row titled " .. title .. ", the rows are " .. rowTitles(menu))
end

-- Selects the row of the title
---@param menu TrainingMenuScene
---@param title string
local function selectRow(menu, title)
  local items = menu.menuRows.menu.menuItems
  for i, item in ipairs(items) do
    if item.title.text == title then
      menu.menuRows.menu:setSelectedIndex(i)
      settle(menu)
      return
    end
  end
  error("no row titled " .. title)
end

-- Steps the garbage pattern right the times, as a player does with the pattern row selected
---@param menu TrainingMenuScene
---@param times integer
local function stepPatternRight(menu, times)
  selectRow(menu, "training_garbage_pattern")
  for _ = 1, times do
    press(menu, UIKeyPress.RIGHT)
  end
end

-- Picks Custom, the pattern left of Combo Storm, which the menu opens on
---@param menu TrainingMenuScene
local function pickCustom(menu)
  selectRow(menu, "training_garbage_pattern")
  press(menu, UIKeyPress.LEFT)
end

-- Returns the width and height the size sliders show
---@param menu TrainingMenuScene
---@return string
local function sliderSize(menu)
  return itemTitled(menu, "width").slider.value .. " × " .. itemTitled(menu, "height").slider.value
end

-- Returns the garbage pieces the card's picture shows dropped, each as its width × height at its column and row, row 1 at
-- the bottom
---@param picture TrainingPatternPicture
---@return string
local function droppedPieces(picture)
  local pieces = {}
  for i, piece in ipairs(picture.pieces) do
    pieces[i] = piece.width .. "×" .. piece.height .. "@" .. piece.column .. "," .. piece.row
  end
  return table.concat(pieces, " ")
end

local function testTheRowsAreThePatternItsSizeAndGoUnderTraining()
  withMenu(function(menu)
    assertEqual(rowTitles(menu), "training_garbage_pattern,width,height,go_", "The rows")
    assertEqual(menu.page.topBar.heading.text, loc("menu_training"), "The heading")
    assert(menu.page.topBar.backButton.isVisible, "the menu has the back arrow, as it opens from another")
    assert(menu.menuRows.card == menu.card, "the card showing the pattern is pinned over the rows")
  end)
  logger.trace("passed test testTheRowsAreThePatternItsSizeAndGoUnderTraining")
end

local function testThePatternsAreCustomTheBuiltInOnesAndTheAttackFiles()
  withMenu(function(menu)
    local picker = itemTitled(menu, "training_garbage_pattern").picker
    local builtIn = {"training_custom", "combo_storm", "factory", "large_garbage"}
    assertEqual(#picker.choiceTexts, #builtIn + #save.readAttackFiles("training"), "The number of patterns")
    for i, name in ipairs(picker.choiceTexts) do
      local isBuiltIn = i <= #builtIn
      assert((name.translate ~= false) == isBuiltIn and (not isBuiltIn or name.text == builtIn[i]),
             "pattern " .. i .. " is " .. tostring(name.text))
    end
    assertEqual(picker.selectedIndex, 2, "The pattern the menu opens on, Combo Storm")
  end)
  logger.trace("passed test testThePatternsAreCustomTheBuiltInOnesAndTheAttackFiles")
end

-- The attack files are listed by name whatever their case, with the numbers in them in order, so the challenges of a
-- difficulty run 1, 2 ... 10 rather than 1, 10, 2
local function testTheAttackFilesAreInNameAndNumberOrder()
  local unsorted = {"challenge-1-10", "challenge-2-1", "Bronze", "challenge-1-9", "armageddon", "challenge-1-1"}
  local attackFiles = {}
  for i, name in ipairs(unsorted) do
    attackFiles[i] = {name = name, attackPatterns = {{width = 4, height = 1, startTime = 1}}}
  end
  withAttackFiles(attackFiles, function(menu)
    local names = {}
    for i, name in ipairs(itemTitled(menu, "training_garbage_pattern").picker.choiceTexts) do
      if i > 4 then
        names[#names + 1] = name.text
      end
    end
    assertEqual(table.concat(names, ","), "armageddon,Bronze,challenge-1-1,challenge-1-9,challenge-1-10,challenge-2-1",
                "The attack files' order")
  end)
  logger.trace("passed test testTheAttackFilesAreInNameAndNumberOrder")
end

local function testThePatternStopsAtItsEnds()
  withMenu(function(menu)
    selectRow(menu, "training_garbage_pattern")
    press(menu, UIKeyPress.LEFT)
    press(menu, UIKeyPress.LEFT)
    assertEqual(itemTitled(menu, "training_garbage_pattern").picker.selectedIndex, 1, "The pattern after left on the first")
  end)
  logger.trace("passed test testThePatternStopsAtItsEnds")
end

local function testTheSizeSlidersKeepTheirRangesAndStartAtComboStormsSize()
  withMenu(function(menu)
    local width = itemTitled(menu, "width").slider
    local height = itemTitled(menu, "height").slider
    assert(width.min == 1 and width.max == 6 and width.tickAmount == 1 and width.value == 4, "the width is 4 of 1 to 6")
    assert(height.min == 1 and height.max == 99 and height.tickAmount == 1 and height.value == 1, "the height is 1 of 1 to 99")
  end)
  logger.trace("passed test testTheSizeSlidersKeepTheirRangesAndStartAtComboStormsSize")
end

-- Picking a pattern whose blocks are all one size moves the sliders to it and leaves the pattern picked; one of blocks of
-- several sizes leaves them where they were
local function testPickingAOneSizePatternMovesTheSliders()
  local ladder = {name = "Ladder", attackPatterns = {{width = 3, height = 1, startTime = 10}, {width = 5, height = 2, startTime = 20}}}
  withAttackFiles({ladder}, function(menu)
    stepPatternRight(menu, 1)
    assertEqual(sliderSize(menu), "6 × 2", "The sliders with Factory picked")
    assertEqual(menu.card.heading.text, "factory", "The pattern picked after the sliders moved")

    stepPatternRight(menu, 2)
    assertEqual(menu.card.heading.text, "Ladder", "The pattern picked")
    assertEqual(sliderSize(menu), "6 × 12", "The sliders with Ladder picked, Large Garbage's before it")
  end)
  logger.trace("passed test testPickingAOneSizePatternMovesTheSliders")
end

local function testGoStartsACustomPatternOfTheSlidersSize()
  withMenu(function(menu, started)
    itemTitled(menu, "width").slider:setValue(5, true)
    itemTitled(menu, "height").slider:setValue(7, true)
    selectRow(menu, "go_")

    press(menu, UIKeyPress.SELECT)

    assertEqual(#started, 1, "The games Go started")
    local settings = started[1]
    assert(settings.delayBeforeStart == 150 and settings.delayBeforeRepeat == 900 and #settings.attackPatterns == 50,
           "Custom sends 50 blocks from 150 frames in, and again 900 frames after")
    assert(settings.attackPatterns[1].width == 5 and settings.attackPatterns[1].height == 7, "Custom's blocks are the sliders' size")
  end)
  logger.trace("passed test testGoStartsACustomPatternOfTheSlidersSize")
end

local function testGoStartsThePickedPattern()
  withMenu(function(menu, started)
    stepPatternRight(menu, 1)
    selectRow(menu, "go_")

    press(menu, UIKeyPress.SELECT)

    local settings = started[1]
    assert(settings.delayBeforeStart == 150 and settings.delayBeforeRepeat == 900 and #settings.attackPatterns == 50,
           "factory sends 50 blocks from 150 frames in, and again 900 frames after")
    assert(settings.attackPatterns[1].width == 6 and settings.attackPatterns[1].height == 2, "factory's blocks are 6 by 2")
  end)
  logger.trace("passed test testGoStartsThePickedPattern")
end

local function testTheSizeRowsAreSetBackWhileAPatternIsPicked()
  withMenu(function(menu)
    assert(itemTitled(menu, "width").isSetBack and itemTitled(menu, "height").isSetBack, "a pattern's size rows are set back")
    pickCustom(menu)
    assert(not itemTitled(menu, "width").isSetBack and not itemTitled(menu, "height").isSetBack, "Custom's size rows are not set back")
  end)
  logger.trace("passed test testTheSizeRowsAreSetBackWhileAPatternIsPicked")
end

local function testMovingASliderPicksCustomAgain()
  withMenu(function(menu)
    stepPatternRight(menu, 2)
    selectRow(menu, "height")

    press(menu, UIKeyPress.RIGHT)

    assertEqual(itemTitled(menu, "training_garbage_pattern").picker.selectedIndex, 1, "The pattern after moving the height, Custom")
    assertEqual(itemTitled(menu, "training_garbage_pattern").picker.label.text, "training_custom", "The pattern row's choice")
    assert(not itemTitled(menu, "width").isSetBack and not itemTitled(menu, "height").isSetBack, "Custom's size rows are not set back")
    assertEqual(menu.card.heading.text, "training_custom", "The pattern the card shows")
    assertEqual(menu.card.sizeTile.valueLabel.text, "6 × 13", "The size the card shows, Large Garbage's with the height moved")
  end)
  logger.trace("passed test testMovingASliderPicksCustomAgain")
end

-- While the pattern list is open, the card shows the highlighted pattern, so each can be seen before it is picked; closing the
-- list unpicked shows the picked one again
local function testTheCardShowsThePatternHighlightedInTheOpenList()
  withMenu(function(menu)
    selectRow(menu, "training_garbage_pattern")
    press(menu, UIKeyPress.SELECT)
    local picker = itemTitled(menu, "training_garbage_pattern").picker
    assert(picker.isOpen, "a select on the pattern row should open its list")
    press(menu, UIKeyPress.DOWN)
    assertEqual(menu.card.heading.text, "factory", "The pattern the card shows with Factory highlighted")
    assertEqual(menu.card.sizeTile.valueLabel.text, "6 × 2", "The size the card shows with Factory highlighted")
    assertEqual(picker.selectedIndex, 2, "The pattern picked while Factory is only highlighted, Combo Storm")
    press(menu, UIKeyPress.BACK)
    assertEqual(menu.card.heading.text, "combo_storm", "The pattern the card shows once the list closed unpicked")
  end)
  logger.trace("passed test testTheCardShowsThePatternHighlightedInTheOpenList")
end

local function testTheCardShowsThePickedPattern()
  withMenu(function(menu)
    local card = menu.card
    assertEqual(card.smallLabel.text, "training_garbage_pattern", "The line over the card's heading")
    assertEqual(card.heading.text, "combo_storm", "The pattern the card opens on")
    assertEqual(card.sizeTile.valueLabel.text, "4 × 1", "Combo Storm's size")
    assertEqual(#card.children, 2, "The card's children, its header and its row of tiles")
    assertEqual(#card.children[2].children, 1, "The tiles, only the size")
    assert(card.description == nil and card.blocksTile == nil and card.repeatTile == nil,
           "the card has no description, blocks or repeat tile")

    stepPatternRight(menu, 1)

    assertEqual(card.heading.text, "factory", "The pattern the card shows after stepping right")
    assertEqual(card.sizeTile.valueLabel.text, "6 × 2", "Factory's size")
    assertEqual(droppedPieces(card.picture), "6×2@1,1 6×2@1,3 6×2@1,5", "Factory's garbage dropped, up to the picture's 6 rows")
  end)
  logger.trace("passed test testTheCardShowsThePickedPattern")
end

-- Custom's first piece is shown even when it is taller than the picture's 6 rows, and none after it, as it would land above them
local function testTheSizeSlidersChangeThePicturesGarbage()
  withMenu(function(menu)
    itemTitled(menu, "width").slider:setValue(4, true)
    itemTitled(menu, "height").slider:setValue(7, true)
    settle(menu)

    assertEqual(droppedPieces(menu.card.picture), "4×7@1,1", "The sliders' garbage dropped")
  end)
  logger.trace("passed test testTheSizeSlidersChangeThePicturesGarbage")
end

-- Combo Storm's 4 wide pieces drop left to right, each a column further right until the right edge, as the stack drops them
local function testComboStormDropsLeftToRight()
  withMenu(function(menu)
    assertEqual(droppedPieces(menu.card.picture), "4×1@1,1 4×1@2,2 4×1@3,3 4×1@1,4 4×1@2,5 4×1@3,6",
                "Combo Storm's garbage dropped")
  end)
  logger.trace("passed test testComboStormDropsLeftToRight")
end

-- A challenge's attack file shows its first pass of garbage dropped
local function testAChallengeShowsItsFirstDrops()
  local card = TrainingPatternCard({})
  local challenge = {delayBeforeStart = 0, delayBeforeRepeat = 300, mergeComboMetalQueue = false, disableQueueLimit = true,
                     attackPatterns = {{chain = false, startTime = 1860, metal = false, width = 4, height = 1},
                                       {chain = false, startTime = 3300, metal = false, width = 4, height = 1}}}

  card:showPattern("challenge-1-1", false, challenge)

  assertEqual(droppedPieces(card.picture), "4×1@1,1 4×1@2,2", "The challenge's garbage dropped")
  logger.trace("passed test testAChallengeShowsItsFirstDrops")
end

-- The picture draws each dropped piece with the player's character's garbage art, through the code the stack draws garbage
-- with, six panels filling its width and the bottom piece on its bottom edge
local function testThePictureDrawsTheGarbageWithThePlayersCharacter()
  withMenu(function(menu)
    stepPatternRight(menu, 1)
    settle(menu)
    local picture = menu.card.picture
    local character = characters[GAME.localPlayer.settings.characterId]
    local drawn = {}
    character.drawGarbage = function(_, x, y, width, height, scale)
      drawn[#drawn + 1] = {x = x, y = y, width = width, height = height, scale = scale}
    end

    picture:drawSelf()

    character.drawGarbage = nil
    assertEqual(#drawn, 3, "The pieces drawn, Factory's three")
    local bottom = drawn[1]
    assert(bottom.width == 6 and bottom.height == 2, "the bottom piece drawn is 6 by 2")
    assertEqual(bottom.width * 16 * bottom.scale, picture.layoutRect.width, "The 6 wide garbage's width, the picture's")
    assertEqual(bottom.x * bottom.scale, 0, "The garbage's left, the picture's")
    assertEqual((bottom.y + bottom.height * 16) * bottom.scale, picture.layoutRect.height, "The bottom piece's bottom, the picture's")
    assertEqual(drawn[3].y * drawn[3].scale, 0, "The top piece's top, the picture's, as three 2 high pieces fill its 6 rows")
  end)
  logger.trace("passed test testThePictureDrawsTheGarbageWithThePlayersCharacter")
end

-- An attack file of blocks of more than one size, chains among them, shows them mixed and pictures them in the order they drop:
-- the 4 high chain, growing when the 3 wide combo is sent and so holding it back, then the combo on it, and not the 3 high
-- chain, which would land above the picture's 6 rows
local function testTheCardSumsUpAnAttackFile()
  local card = TrainingPatternCard({})
  local attackFile = {name = "Ladder", delayBeforeStart = 150, delayBeforeRepeat = 91, attackPatterns = {
    {width = 3, height = 1, startTime = 10},
    {chain = {300, 360, 420}, chainEndTime = 509},
    {height = 4, chain = 60, chainEndDelta = 50, startTime = 0},
  }}

  card:showPattern(attackFile.name, false, attackFile)

  assertEqual(card.heading.text, "Ladder", "The attack file's name")
  assertEqual(card.sizeTile.valueLabel.text, loc("training_size_mixed"), "The size of blocks of several sizes")
  assertEqual(droppedPieces(card.picture), "6×4@1,1 3×1@1,5", "The attack file's garbage dropped")
  logger.trace("passed test testTheCardSumsUpAnAttackFile")
end

local function testBackLeavesTheMenu()
  withMenu(function(menu)
    local popped = false
    GAME.navigationStack = {pop = function()
      popped = true
    end}

    press(menu, UIKeyPress.BACK)

    assert(popped, "back leaves the menu")
  end)
  logger.trace("passed test testBackLeavesTheMenu")
end

testTheRowsAreThePatternItsSizeAndGoUnderTraining()
testThePatternsAreCustomTheBuiltInOnesAndTheAttackFiles()
testTheAttackFilesAreInNameAndNumberOrder()
testThePatternStopsAtItsEnds()
testTheSizeSlidersKeepTheirRangesAndStartAtComboStormsSize()
testPickingAOneSizePatternMovesTheSliders()
testGoStartsACustomPatternOfTheSlidersSize()
testGoStartsThePickedPattern()
testTheSizeRowsAreSetBackWhileAPatternIsPicked()
testMovingASliderPicksCustomAgain()
testTheCardShowsThePickedPattern()
testTheCardShowsThePatternHighlightedInTheOpenList()
testTheSizeSlidersChangeThePicturesGarbage()
testComboStormDropsLeftToRight()
testAChallengeShowsItsFirstDrops()
testThePictureDrawsTheGarbageWithThePlayersCharacter()
testTheCardSumsUpAnAttackFile()
testBackLeavesTheMenu()
