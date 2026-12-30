local GameModes = require("common.data.GameModes")
local BattleRoom = require("client.src.BattleRoom")
local GameBaseScene = require("client.src.scenes.GameBaseScene")
local IdleMatchTestingUtils = require("client.tests.IdleMatchTestingUtils")
local MatchDrawingTestingUtils = require("client.tests.MatchDrawingTestingUtils")
local MatchHUD = require("client.src.scenes.components.MatchHUD")
local ui = require("client.src.ui")

local createIdleMatch, runFrames = IdleMatchTestingUtils.createIdleMatch, IdleMatchTestingUtils.runFrames

---@param match ClientMatch
---@return MatchHUD hud that a scene draws over the match
local function createDrawnHUD(match)
  MatchDrawingTestingUtils.skipDrawingOfCharacters(match)
  local scene = setmetatable({match = match}, {__index = GameBaseScene})
  scene:createMatchHUD()
  scene:drawHUD()
  return scene.matchHUD
end

local function testTwoPlayersHaveNameAndHealthBelowAndWinCountsBesideTheTime()
  local match = createIdleMatch(2)
  runFrames(match, 1)
  for i, player in ipairs(match.players) do
    player:setWinCount(500 + i)
    local engine = match.stacks[i].engine
    engine.levelData:setMaxHealth(100)
    engine.health = 40 + i
  end
  local hud = createDrawnHUD(match)
  local counts = MatchDrawingTestingUtils.countShownTexts(hud)
  local labels = MatchDrawingTestingUtils.getLabelsByText(hud)
  match:deinit()

  for i = 1, 2 do
    assert(counts["Player " .. i] == 1 and counts[tostring(40 + i)] == 1, "player " .. i .. "'s name or health isn't there once")
    assert(labels[tostring(500 + i)].textColor == GAME.theme:getTeamColor(i), "player " .. i .. "'s win count isn't in its color")
  end
end

testTwoPlayersHaveNameAndHealthBelowAndWinCountsBesideTheTime()

local function testNameStaysInPlaceWhileHealthKeepsItsNumberOfDigits()
  local match = createIdleMatch(2)
  runFrames(match, 1)
  local stack = match.stacks[1]
  stack.engine.levelData:setMaxHealth(100)

  local plate = ui.NameAndHealthPlate({stack = stack})
  local places = {}
  for i, health in ipairs({80, 71, 9}) do
    stack.engine.health = health
    local nameLabel = MatchDrawingTestingUtils.getLabelsByText(plate)["Player 1"]
    places[i] = nameLabel:getScreenPos() .. " " .. nameLabel.layoutRect.width
  end
  match:deinit()

  assert(places[1] == places[2], "the name moves as health goes from 80 to 71")
  assert(places[2] ~= places[3], "the name doesn't use the room of a digit that health no longer has")
end

testNameStaysInPlaceWhileHealthKeepsItsNumberOfDigits()

local function testHealthIsAtTheOuterEndOfBothPlayersPlates()
  local match = createIdleMatch(2)
  runFrames(match, 1)
  for i, stack in ipairs(match.stacks) do
    stack.engine.levelData:setMaxHealth(100)
    stack.engine.health = 40 + i
  end
  local labels = MatchDrawingTestingUtils.getLabelsByText(createDrawnHUD(match))
  match:deinit()
  assert(labels["41"]:getScreenPos() < labels["Player 1"]:getScreenPos(), "the left player's health is right of their name")
  assert(labels["42"]:getScreenPos() > labels["Player 2"]:getScreenPos(), "the right player's health is left of their name")
end

testHealthIsAtTheOuterEndOfBothPlayersPlates()

local function testOneHealthIsNotShown()
  local match = createIdleMatch(2)
  for i, player in ipairs(match.players) do
    player:setWinCount(500 + i)
    local engine = match.stacks[i].engine
    engine.levelData:setMaxHealth(1)
    engine.health = 1
  end
  local texts = MatchDrawingTestingUtils.countShownTexts(createDrawnHUD(match))
  match:deinit()

  assert(not texts["1"], "the health of a stack that has only 1 is shown")
  assert(texts["Player 1"] == 1 and texts["Player 2"] == 1)
end

testOneHealthIsNotShown()

local function testTheNumbersAroundAStackFollowIt()
  local match = createIdleMatch(2)
  local hud = createDrawnHUD(match)
  match.stacks[1].engine.score = 12345
  hud:update(0)
  local stackHUD = MatchDrawingTestingUtils.findElements(hud, "StackHUD")[1]
  local texts = {}
  for _, stackNumber in ipairs(stackHUD.numbers) do
    texts[stackNumber.number.text] = true
  end
  match:deinit()
  assert(texts["12345"], "the score isn't shown")
end

testTheNumbersAroundAStackFollowIt()

local function testStatisticsListTheCombosBySizeWhateverOrderTheyWereMadeIn()
  local match = createIdleMatch(2)
  local statistics = MatchDrawingTestingUtils.findElements(createDrawnHUD(match), "StackStatistics")[1]
  local combos = match.stacks[1].analytic.data.used_combos
  for _, combo in ipairs({{size = 6, count = 21}, {size = 4, count = 22}, {size = 5, count = 23}}) do
    combos[combo.size] = combo.count
    statistics:update(0)
  end
  local counts = {}
  for i, row in ipairs(statistics.comboColumn.children) do
    counts[i] = row.label.shownText
  end
  match:deinit()
  assert(table.concat(counts, " ") == "22 23 21", "the combos are listed as " .. table.concat(counts, " "))
end

testStatisticsListTheCombosBySizeWhateverOrderTheyWereMadeIn()

local function testTheWinCountsOverlapNeitherTheTimeNorTheTelegraphs()
  local match = createIdleMatch(2)
  MatchDrawingTestingUtils.checkWinCountsBesideTheTime(match, MatchHUD({match = match, showsTime = true}))
  match:deinit()
end

testTheWinCountsOverlapNeitherTheTimeNorTheTelegraphs()

local function testWinCountsAreInTheMiddleOfTheirPlates()
  local match = createIdleMatch(2)
  runFrames(match, 1)
  local hud = createDrawnHUD(match)
  for _, winCount in ipairs({1, 7, 11, 74}) do
    match.players[1]:setWinCount(winCount)
    hud:update(0)
    hud:layOut()
    local plate = MatchDrawingTestingUtils.findElements(hud, "WinCountPlate")[1]
    MatchDrawingTestingUtils.checkDigitsAreInTheMiddle(plate.label, MatchDrawingTestingUtils.getScreenArea(plate), true)
  end
  match:deinit()
end

testWinCountsAreInTheMiddleOfTheirPlates()

local function testChangingTheWinCountForDisplayAlsoResizesItsPlate()
  local match = createIdleMatch(2)
  local hud = MatchHUD({match = match, showsTime = true})
  local plate = MatchDrawingTestingUtils.findElements(hud, "WinCountPlate")[1]
  local width = plate.layoutRect.width
  match.players[1]:setModifiedWins(12345678)
  local newWidth = plate.layoutRect.width
  match:deinit()
  assert(newWidth > width)
end

testChangingTheWinCountForDisplayAlsoResizesItsPlate()

local function testEveryNameFitsItsPlateInEveryLanguage()
  local language = Localization:getCurrentLanguageCode()
  local names = {"WWWWWWWWWWWWWWWW", "あいうえおかきくけこさしすせそた"}
  for _, code in ipairs(Localization.codes) do
    GAME:setLanguage(code)
    local match = createIdleMatch(2)
    for i, player in ipairs(match.players) do
      player.name = names[i]
      match.stacks[i].engine.levelData:setMaxHealth(999)
      match.stacks[i].engine.health = 888
    end
    local hud = MatchHUD({match = match, showsTime = true})
    hud:update(0)
    hud:layOut()
    for _, plate in ipairs(MatchDrawingTestingUtils.findElements(hud, "NameAndHealthPlate")) do
      MatchDrawingTestingUtils.checkTextsFit(plate, "in " .. code)
    end
    match:deinit()
  end
  GAME:setLanguage(language)
end

testEveryNameFitsItsPlateInEveryLanguage()

local function testTheCommunityMessageIsCenteredOnTheCanvasInEveryLanguage()
  local language = Localization:getCurrentLanguageCode()
  local match = createIdleMatch(2)
  for _, code in ipairs(Localization.codes) do
    GAME:setLanguage(code)
    local hud = MatchHUD({match = match, showsTime = true})
    hud:addCommunityMessage()
    hud:update(0)
    hud:layOut()
    local label = assert(hud.communityLabel)
    local area = MatchDrawingTestingUtils.getScreenArea(label)
    local distance = math.abs((area.left + area.right) / 2 - GAME:getCanvasSize() / 2)
    assert(distance <= 1, "the community message is " .. distance .. " points from the middle in " .. code)
    MatchDrawingTestingUtils.checkTextsFit(label, "in " .. code)
  end
  GAME:setLanguage(language)
  match:deinit()
end

testTheCommunityMessageIsCenteredOnTheCanvasInEveryLanguage()

local function testSpectatorsAreListedAsTheyComeAndGo()
  local match = createIdleMatch(2)
  local hud = MatchHUD({match = match, showsTime = true})
  hud:addSpectators()
  local previousRoom = GAME.battleRoom
  local battleRoom = BattleRoom(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS))
  GAME.battleRoom = battleRoom
  battleRoom:setSpectatorList({"Ada"})
  hud:update(0)
  local listedWithAda = assert(hud.spectatorsLabel).text
  battleRoom:setSpectatorList({})
  hud:update(0)
  local listedWithNobody = assert(hud.spectatorsLabel).text
  GAME.battleRoom = previousRoom
  match:deinit()
  assert(listedWithAda == loc("pl_spectators") .. "\nAda", "the match lists its spectators as " .. listedWithAda)
  assert(listedWithNobody == "", "the match lists nobody as " .. listedWithNobody)
end

testSpectatorsAreListedAsTheyComeAndGo()
