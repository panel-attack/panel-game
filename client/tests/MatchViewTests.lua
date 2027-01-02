local BattleRoom = require("client.src.BattleRoom")
local DateFormat = require("client.src.DateFormat")
local GameBaseScene = require("client.src.scenes.GameBaseScene")
local GameModes = require("common.data.GameModes")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local IdleMatchTestingUtils = require("client.tests.IdleMatchTestingUtils")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local Layout = require("client.src.ui.Layout")
local MatchDrawingTestingUtils = require("client.tests.MatchDrawingTestingUtils")
local StackGridLayout = require("client.src.graphics.StackGridLayout")
local tableUtils = require("common.lib.tableUtils")
local TeamMatchTestingUtils = require("common.tests.engine.TeamMatchTestingUtils")
local Telegraph = require("client.src.graphics.Telegraph")
local Theme = require("client.src.mods.Theme")
local ui = require("client.src.ui")

local createIdleMatch, runFrames = IdleMatchTestingUtils.createIdleMatch, IdleMatchTestingUtils.runFrames
local updateView = IdleMatchTestingUtils.updateView
local skipDrawingOfCharacters = MatchDrawingTestingUtils.skipDrawingOfCharacters

---@param match ClientMatch
---@return MatchView view that shows everything a match can have
local function showAllParts(match)
  local view = match.view
  view:showParts(GameBaseScene.matchParts, view.screen)
  updateView(view)
  return view
end

---@param match ClientMatch
---@return UiElement root of what is written over the stacks, up to date
local function getUpdatedRoot(match)
  return showAllParts(match).rootElement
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
  local view = showAllParts(match)
  local counts = MatchDrawingTestingUtils.countShownTexts(view.rootElement)
  local labels = MatchDrawingTestingUtils.getLabelsByText(view.rootElement)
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
  local labels = MatchDrawingTestingUtils.getLabelsByText(showAllParts(match).rootElement)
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
  local texts = MatchDrawingTestingUtils.countShownTexts(showAllParts(match).rootElement)
  match:deinit()

  assert(not texts["1"], "the health of a stack that has only 1 is shown")
  assert(texts["Player 1"] == 1 and texts["Player 2"] == 1)
end

testOneHealthIsNotShown()

local function testTheNumbersAroundAStackFollowIt()
  local match = createIdleMatch(2)
  local view = showAllParts(match)
  match.stacks[1].engine.score = 12345
  updateView(view)
  local stackHUD = MatchDrawingTestingUtils.findElements(view.rootElement, "StackHUD")[1]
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
  local statistics = MatchDrawingTestingUtils.findElements(showAllParts(match).rootElement, "StackStatistics")[1]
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
  MatchDrawingTestingUtils.checkWinCountsBesideTheTime(match, showAllParts(match).rootElement)
  match:deinit()
end

testTheWinCountsOverlapNeitherTheTimeNorTheTelegraphs()

local function testTheTimeIsInTheMiddleOfTheTopWhateverTheThemeSays()
  local theme = themes[config.theme]
  ---@diagnostic disable-next-line: inject-field
  theme.time_Pos = {100, 300}
  local match = createIdleMatch(2)
  local plate = MatchDrawingTestingUtils.findElements(showAllParts(match).rootElement, "TimePlate")[1]
  local area = MatchDrawingTestingUtils.getScreenArea(plate)
  local middle = match.view.screen.layoutRect.width / 2
  match:deinit()
  assert((area.left + area.right) / 2 == middle and area.top == 4, "the time is not in the middle of the top, but at " .. area.left)
  ---@diagnostic disable-next-line: inject-field
  theme.time_Pos = nil
end

testTheTimeIsInTheMiddleOfTheTopWhateverTheThemeSays()

local function testWhatIsOverTheStacksIsOnlyThereWhileTheyAreDrawn()
  for _, isDrawnDuringPause in ipairs({false, true}) do
    local match = createIdleMatch(2)
    match.supportsPause = true
    match.renderDuringPause = isDrawnDuringPause
    match:togglePause()
    local isShownDuringPause = match.view.rootElement.isVisible
    match:togglePause()
    local isShownAfterwards = match.view.rootElement.isVisible
    match:deinit()
    assert(isShownDuringPause == isDrawnDuringPause and isShownAfterwards)
  end
end

testWhatIsOverTheStacksIsOnlyThereWhileTheyAreDrawn()

local function testWinCountsAreInTheMiddleOfTheirPlates()
  local match = createIdleMatch(2)
  runFrames(match, 1)
  local view = showAllParts(match)
  for _, winCount in ipairs({1, 7, 11, 74}) do
    match.players[1]:setWinCount(winCount)
    updateView(view)
    local plate = MatchDrawingTestingUtils.findElements(view.rootElement, "WinCountPlate")[1]
    MatchDrawingTestingUtils.checkDigitsAreInTheMiddle(plate.label, MatchDrawingTestingUtils.getScreenArea(plate), true)
  end
  match:deinit()
end

testWinCountsAreInTheMiddleOfTheirPlates()

local function testChangingTheWinCountForDisplayAlsoResizesItsPlate()
  local match = createIdleMatch(2)
  local view = showAllParts(match)
  local plate = MatchDrawingTestingUtils.findElements(view.rootElement, "WinCountPlate")[1]
  local width = plate.layoutRect.width
  match.players[1]:setModifiedWins(12345678)
  view.screen:layOut()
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
    local view = showAllParts(match)
    updateView(view)
    for _, plate in ipairs(MatchDrawingTestingUtils.findElements(view.rootElement, "NameAndHealthPlate")) do
      MatchDrawingTestingUtils.checkTextsFit(plate, "in " .. code)
    end
    match:deinit()
  end
  GAME:setLanguage(language)
end

testEveryNameFitsItsPlateInEveryLanguage()

local function testTheCommunityMessageIsInTheMiddleOfTheBottomInEveryLanguage()
  local language = Localization:getCurrentLanguageCode()
  local match = createIdleMatch(2)
  for _, code in ipairs(Localization.codes) do
    GAME:setLanguage(code)
    local view = showAllParts(match)
    updateView(view)
    local label = assert(view.communityLabel)
    local area = MatchDrawingTestingUtils.getScreenArea(label)
    local distance = math.abs((area.left + area.right) / 2 - view.screen.layoutRect.width / 2)
    assert(distance <= 1, "the community message is " .. distance .. " points from the middle in " .. code)
    local roomBelow = view.screen.layoutRect.height - area.bottom
    assert(roomBelow >= 0 and roomBelow <= 4, "the community message is " .. roomBelow .. " points above the bottom in " .. code)
    MatchDrawingTestingUtils.checkTextsFit(label, "in " .. code)
  end
  GAME:setLanguage(language)
  match:deinit()
end

testTheCommunityMessageIsInTheMiddleOfTheBottomInEveryLanguage()

local function testSpectatorsAreListedAsTheyComeAndGo()
  local match = createIdleMatch(2)
  local view = showAllParts(match)
  local previousRoom = GAME.battleRoom
  local battleRoom = BattleRoom(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS))
  GAME.battleRoom = battleRoom
  battleRoom:setSpectatorList({"Ada"})
  updateView(view)
  local listedWithAda = assert(view.spectatorsLabel).text
  battleRoom:setSpectatorList({})
  updateView(view)
  local listedWithNobody = assert(view.spectatorsLabel).text
  GAME.battleRoom = previousRoom
  match:deinit()
  assert(listedWithAda == loc("pl_spectators") .. "\nAda", "the match lists its spectators as " .. listedWithAda)
  assert(listedWithNobody == "", "the match lists nobody as " .. listedWithNobody)
end

testSpectatorsAreListedAsTheyComeAndGo()

local function testTheResultTakesThePlaceOfTheMatchType()
  local match = createIdleMatch(2)
  match.ranked = false
  local view = showAllParts(match)
  local matchTypeLabel = assert(view.matchTypeLabel, "the match doesn't say that it is casual")
  local wasShown = matchTypeLabel.isVisible
  local scene = setmetatable({match = match, text = "Draw"}, {__index = GameBaseScene})
  scene:showResult()
  match:deinit()
  assert(wasShown and not matchTypeLabel.isVisible, "the match type is hidden before the result shows, or stays behind it")
end

testTheResultTakesThePlaceOfTheMatchType()

local function testTheLocalPlayersStackIsFollowedInALargeMatch()
  local match = createIdleMatch(6, {3})
  local view = match.view
  assert(view.followedStack == match.stacks[3])
  assert(#view.gridStacks == 5 and not tableUtils.indexOf(view.gridStacks, match.stacks[3]))
  for i, stack in ipairs(match.stacks) do
    if i ~= 3 then
      assert(stack.gfxScale < match.stacks[3].gfxScale)
    end
  end
  for _, elementType in ipairs({"MultibarElement", "StackStatistics"}) do
    local elements = MatchDrawingTestingUtils.findElements(getUpdatedRoot(match), elementType)
    assert(#elements == 1 and elements[1].stack == match.stacks[3], "not only the followed stack has a " .. elementType)
  end
  match:deinit()
end

testTheLocalPlayersStackIsFollowedInALargeMatch()

local function testUpToFourStacksAreEquallyLargeInOneRowWhoeverPlaysThem()
  for _, playerCount in ipairs({3, 4}) do
    for _, localPlayers in ipairs({{}, {2}, {1, 2, 3}}) do
      local match = createIdleMatch(playerCount, localPlayers)
      local root = getUpdatedRoot(match)
      local multibars = MatchDrawingTestingUtils.findElements(root, "MultibarElement")
      local statistics = MatchDrawingTestingUtils.findElements(root, "StackStatistics")
      local y = match.stacks[1].frameOriginY
      for _, stack in ipairs(match.stacks) do
        assert(stack.gfxScale == match.stacks[1].gfxScale and stack.frameOriginY == y, "stacks differ in size or height")
      end
      match:deinit()
      assert(match.stacks[1].gfxScale > 2, "the stacks are only drawn at " .. match.stacks[1].gfxScale)
      assert(#multibars == playerCount and #statistics == 0)
    end
  end
end

testUpToFourStacksAreEquallyLargeInOneRowWhoeverPlaysThem()

local function testEveryLocalStackIsLargeInALargeMatch()
  for _, playerCount in ipairs({5, 6, 7, 9, 20}) do
    for _, localPlayers in ipairs({{2, 4}, {2, 4, 5}, {1, 2, 3, 4}}) do
      local match = createIdleMatch(playerCount, localPlayers)
      local view = match.view
      local smallestLocalScale, largestOtherScale = math.huge, 0
      for _, stack in ipairs(match.stacks) do
        if stack.is_local then
          smallestLocalScale = math.min(smallestLocalScale, stack.gfxScale)
        else
          largestOtherScale = math.max(largestOtherScale, stack.gfxScale)
        end
      end
      match:deinit()
      local case = #localPlayers .. " local stacks of " .. playerCount .. ": "
      assert(#view.largeStacks == #localPlayers and #view.gridStacks == playerCount - #localPlayers, case .. "not in their grids")
      assert(smallestLocalScale >= largestOtherScale, case .. smallestLocalScale .. " is smaller than " .. largestOtherScale)
    end
  end
end

testEveryLocalStackIsLargeInALargeMatch()

local function testTheFirstStackIsFollowedWhenWatching()
  local match = createIdleMatch(3)
  local view = match.view
  assert(view.followedStack == match.stacks[1])
  match:deinit()
end

testTheFirstStackIsFollowedWhenWatching()

local function testAStackThatIsOutStaysWhileTheOthersWouldntGrowWithoutIt()
  local match = createIdleMatch(20)
  local view = match.view
  runFrames(match, 100, 2)
  updateView(view)
  assert(#view.gridStacks == 19 and tableUtils.indexOf(view.gridStacks, match.stacks[2]))
  match:deinit()
end

testAStackThatIsOutStaysWhileTheOthersWouldntGrowWithoutIt()

local function testStacksThatAreOutLeaveSomeTimeLaterOnceTheOthersGrowWithoutThem()
  local match = createIdleMatch(20)
  local view = match.view
  for i = 2, 15 do
    runFrames(match, 1, i)
  end
  updateView(view)
  assert(#view.gridStacks == 19, "stacks are gone right after they went out")
  local crowdedScale = view.gridScale
  runFrames(match, 100)
  updateView(view)
  assert(#view.gridStacks == 5 and not tableUtils.indexOf(view.gridStacks, match.stacks[2]))
  assert(view.gridScale > crowdedScale)
  match:deinit()
end

testStacksThatAreOutLeaveSomeTimeLaterOnceTheOthersGrowWithoutThem()

local function testTheEffectsOfAStackThatIsOutEndWhileOthersPlayOn()
  local match = createIdleMatch(3)
  local stack = match.stacks[1]
  ---@diagnostic disable-next-line: missing-fields
  stack.character = {popfx_style = "burst", images = {}}
  runFrames(match, 1, 1)
  assert(stack:game_ended() and stack.pop_q:len() > 0, "going out has no effects")
  for i = 2, 3 do
    match.stacks[i].engine:receiveConfirmedInput(string.rep(KeyDataEncoding.idle, 100))
  end
  for _ = 1, 100 do
    match:run()
  end
  assert(not match.ended and stack.pop_q:len() == 0, stack.pop_q:len() .. " effects are left")
  match:deinit()
end

testTheEffectsOfAStackThatIsOutEndWhileOthersPlayOn()

local function testAttacksAreDrawnAtTheirTarget()
  local match = createIdleMatch(4)
  TeamMatchTestingUtils.sendCombo(match.stacks[3].engine, 4)
  runFrames(match, 5)
  TeamMatchTestingUtils.sendCombo(match.stacks[3].engine, 5)
  runFrames(match, 5)

  local view = match.view
  local attacks = Telegraph.getAttacksByReceiver(match)
  assert(#attacks[match.stacks[4]] == 1 and attacks[match.stacks[4]][1].garbage.width == 4)
  assert(#attacks[match.stacks[1]] == 1 and attacks[match.stacks[1]][1].garbage.width == 5)
  assert(attacks[match.stacks[1]][1].sender == match.stacks[3])
  assert(not attacks[match.stacks[2]])
  match:deinit()
end

testAttacksAreDrawnAtTheirTarget()

---@param stack PlayerStack
---@return table<integer, ClientStack> sources whose art each garbage block on the board is drawn with, by width
local function getArtSourcesByWidth(stack)
  local sources = {}
  for row = 1, #stack.engine.panels do
    for col = 1, stack.engine.width do
      local panel = stack.engine.panels[row][col]
      if panel.isGarbage then
        sources[panel.width] = stack:getGarbageArtSource(panel)
      end
    end
  end
  return sources
end

local function testGarbageIsDrawnWithItsSendersArt()
  local match, players = createIdleMatch(3)
  TeamMatchTestingUtils.sendCombo(match.stacks[3].engine, 4)
  TeamMatchTestingUtils.sendCombo(match.stacks[2].engine, 3)
  runFrames(match, 5)
  TeamMatchTestingUtils.sendCombo(match.stacks[2].engine, 5)
  runFrames(match, 400)

  local receiver = match:getStackOfPlayer(players[1])
  local sources = getArtSourcesByWidth(receiver)
  assert(sources[4] == match.stacks[3])
  assert(sources[5] == match.stacks[2])

  assert(match.engine:rollbackToFrame(receiver.engine, receiver.engine.clock - 200))
  runFrames(match, 1)
  sources = getArtSourcesByWidth(receiver)
  assert(sources[4] == match.stacks[3])
  assert(sources[5] == match.stacks[2])
  match:deinit()
end

testGarbageIsDrawnWithItsSendersArt()

-- Returns where the attack is drawn on the frame of its flight.
---@param sender ClientStack
---@param receiver ClientStack
---@param attackFrame integer
---@return number x
---@return number y
---@return number scale
local function getDrawnAttack(sender, receiver, attackFrame)
  ---@diagnostic disable-next-line: missing-fields
  sender.character = {telegraph_garbage_images = {attack = {getDimensions = function() return 48, 48 end}}}
  local originalDraw = GraphicsUtil.draw
  local drawn
  ---@diagnostic disable-next-line: duplicate-set-field
  GraphicsUtil.draw = function(_, x, y, _, scale)
    drawn = {x, y, scale}
  end
  Telegraph:renderAttack(sender, receiver, sender.engine.stopWatch - attackFrame, 0, 3, 2)
  GraphicsUtil.draw = originalDraw
  return drawn[1], drawn[2], drawn[3]
end

local function testAnAttackFliesFromTheSizeOfItsSenderToThatOfItsTarget()
  local match = createIdleMatch(8, {1})
  runFrames(match, 100)
  local large, small = match.stacks[1], match.stacks[5]
  local x, y, startScale = getDrawnAttack(small, large, Telegraph:attackAnimationStartFrame())
  assert(math.floatsEqualWithPrecision(x, (small.panelOriginX + 16) * small.gfxScale, 6))
  assert(math.floatsEqualWithPrecision(y, (small.panelOriginY + 8 * 16) * small.gfxScale, 6))

  local endX, endY, endScale = getDrawnAttack(small, large, Telegraph:attackAnimationEndFrame() - 1)
  assert(endScale > startScale, startScale .. " " .. endScale)
  local largeRight = (large.frameOriginX + large.baseWidth) * large.gfxScale
  assert(endX < largeRight + 0.1 * (x - largeRight), "a frame before it arrives it is almost there")
  assert(endY < large.frameOriginY * large.gfxScale)
  match:deinit()
end

testAnAttackFliesFromTheSizeOfItsSenderToThatOfItsTarget()

local function testAttacksWithoutRoomInTheTelegraphAreCounted()
  local match = createIdleMatch(3)
  runFrames(match, 1)
  local view = match.view
  local senderPlate = {getWidth = function() return 72 end, getHeight = function() return 48 end}
  local sender = {character = {telegraph_garbage_images = {{[6] = senderPlate}}}}
  local attack = {sender = sender, garbage = {width = 3, height = 1}}
  local attackCounts = {[match.stacks[2]] = 4, [match.stacks[3]] = 6}
  local getAttacksByReceiver = Telegraph.getAttacksByReceiver
  ---@diagnostic disable-next-line: duplicate-set-field
  Telegraph.getAttacksByReceiver = function()
    local attacks = {}
    for stack, count in pairs(attackCounts) do
      attacks[stack] = {}
      for i = 1, count do
        attacks[stack][i] = attack
      end
    end
    return attacks
  end
  getUpdatedRoot(match):getRoot():layOut()
  local badge = view.hiddenAttacksBadges[match.stacks[3]]
  assert(badge.isVisible and badge.label.shownText == "+3",
    "the attacks that the telegraph has no room for aren't counted, with the one whose place the count takes")
  local badgeArea = MatchDrawingTestingUtils.getScreenArea(badge)
  local cellArea = MatchDrawingTestingUtils.getScreenArea(assert(view:getCellOfStack(match.stacks[3])))
  assert(badgeArea.left > cellArea.left and badgeArea.right < cellArea.right, "the count is not above its stack, but at " .. badgeArea.left)
  assert(badgeArea.top >= cellArea.top, "the count is above the room for the telegraph")
  MatchDrawingTestingUtils.checkDigitsAreInTheMiddle(badge.label, MatchDrawingTestingUtils.getScreenArea(badge.label), true)
  local smallNumber = ui.NumberLabel({text = "+3", translate = false, fontSize = badge.label.shownFontSize / 2},
    badge.label.fontName, Theme.TEXT_COLOR_NAMES.NORMAL)
  assert(smallNumber:getOutlineWidth() == badge.label:getOutlineWidth() / 2, "a smaller count has an outline as thick")
  local placeX, placeY, placeWidth, placeHeight = Telegraph:getIconArea(match.stacks[3], 3)
  local layoutStep = 2
  assert(math.abs(badgeArea.left - placeX) < layoutStep and math.abs(badgeArea.top - placeY) < layoutStep,
    "the count is not where the last icon would be")
  assert(math.abs(badgeArea.right - placeX - placeWidth) < layoutStep and math.abs(badgeArea.bottom - placeY - placeHeight) < layoutStep,
    "the count is not as large as an icon")
  local drawnImages = {}
  local draw = GraphicsUtil.draw
  ---@diagnostic disable-next-line: duplicate-set-field
  GraphicsUtil.draw = function(image)
    drawnImages[#drawnImages + 1] = image
  end
  badge:drawSelf()
  GraphicsUtil.draw = draw
  assert(#drawnImages == 2 and drawnImages[1] == senderPlate and drawnImages[2] == senderPlate,
    "the count is not on a pile of the sender's plates")

  local iconCounts = {}
  local renderStageGarbageIcon = Telegraph.renderStageGarbageIcon
  ---@diagnostic disable-next-line: duplicate-set-field
  Telegraph.renderStageGarbageIcon = function(_, _, receiver)
    iconCounts[receiver] = (iconCounts[receiver] or 0) + 1
  end
  local renderAttacks = Telegraph.renderAttacks
  ---@diagnostic disable-next-line: duplicate-set-field
  Telegraph.renderAttacks = function() end
  view:renderAttacks()
  Telegraph.renderAttacks = renderAttacks
  Telegraph.renderStageGarbageIcon = renderStageGarbageIcon

  attackCounts[match.stacks[3]] = 4
  updateView(view)
  local badges = MatchDrawingTestingUtils.findElements(view.rootElement, "HiddenAttacksBadge")
  local hasShownBadge = tableUtils.trueForAny(badges, function(badge) return badge.isVisible end)
  Telegraph.getAttacksByReceiver = getAttacksByReceiver
  assert(iconCounts[match.stacks[2]] == 4, "four attacks don't each have a place")
  assert(iconCounts[match.stacks[3]] == 3, "the count is not in the place of the last icon")
  assert(not hasShownBadge, "attacks are counted although each has a place")
  match:deinit()
end

testAttacksWithoutRoomInTheTelegraphAreCounted()

local function testPlacesCountTheTeamsThatLastedLonger()
  local match = createIdleMatch(4)
  runFrames(match, 10, 2)
  runFrames(match, 10, 4)
  assert(match.engine:getPlaceOfStack(2) == 4)
  assert(match.engine:getPlaceOfStack(4) == 3)
  assert(match.engine:getPlaceOfStack(1) == nil)
  runFrames(match, 10, 1)
  assert(match.engine:hasEnded())
  assert(match.engine:getPlaceOfStack(1) == 2)
  assert(match.engine:getPlaceOfStack(3) == 1)
  match:deinit()
end

testPlacesCountTheTeamsThatLastedLonger()

-- The drawing itself needs a window, which the runs without one stub
local function testEveryStackIsDrawnEachFrame()
  local match = createIdleMatch(9)
  runFrames(match, 1)
  local draws = skipDrawingOfCharacters(match)
  local view = match.view
  for _ = 1, 9 do
    view:render()
  end
  for i = 1, 9 do
    assert(draws[i] == 9, "stack " .. i .. " was drawn " .. draws[i] .. " times in 9 frames")
  end
  match:deinit()
end

testEveryStackIsDrawnEachFrame()

local function testStacksWithoutAPlaceInTheGridAreCountedUntilOneGetsFree()
  local match = createIdleMatch(99)
  runFrames(match, 1)
  local draws = skipDrawingOfCharacters(match)
  local view = match.view
  view:render()
  for i = 1, 99 do
    assert(draws[i] == (i <= 26 and 1 or 0), "stack " .. i .. " was drawn " .. draws[i] .. " times")
  end
  assert(MatchDrawingTestingUtils.countShownTexts(getUpdatedRoot(match))["+73"] == 1, "the other stacks aren't counted")

  runFrames(match, 100, 2)
  updateView(view)
  local gridStacks = view.gridStacks
  local isCountLower = MatchDrawingTestingUtils.countShownTexts(view.rootElement)["+72"] == 1
  match:deinit()
  assert(gridStacks[1] == match.stacks[27], "the next stack doesn't take the free place")
  assert(isCountLower, "the count of the other stacks is too high")
end

testStacksWithoutAPlaceInTheGridAreCountedUntilOneGetsFree()

local function testANameTooLongForASmallStackIsCutOff()
  local match = createIdleMatch(9)
  for _, player in ipairs(match.players) do
    player.name = string.rep("W", 40)
  end
  runFrames(match, 1)
  skipDrawingOfCharacters(match)
  local root = getUpdatedRoot(match)
  local cell = MatchDrawingTestingUtils.findElements(root, "StackCell")[1]
  local labels = MatchDrawingTestingUtils.findElements(cell, "Label")
  assert(tableUtils.trueForAny(labels, function(label) return label.isCut end), "the name isn't cut off")
  match.view:render()
  match:deinit()
end

testANameTooLongForASmallStackIsCutOff()

local function testHealthIsBelowEveryStackOnce()
  local match = createIdleMatch(3)
  runFrames(match, 1)
  for i, stack in ipairs(match.stacks) do
    stack.engine.levelData:setMaxHealth(100)
    stack.engine.health = 40 + i
  end
  local below = MatchDrawingTestingUtils.countShownTexts(getUpdatedRoot(match))
  match:deinit()

  assert(below["41"] == 1 and below["42"] == 1 and below["43"] == 1)
end

testHealthIsBelowEveryStackOnce()

local function testThePlaceOfAStackThatIsOutReplacesItsHealth()
  local match = createIdleMatch(4)
  runFrames(match, 10, 2)
  runFrames(match, 10, 1)
  for i, stack in ipairs(match.stacks) do
    stack.engine.levelData:setMaxHealth(100)
    stack.engine.health = 40 + i
  end
  local texts = MatchDrawingTestingUtils.countShownTexts(getUpdatedRoot(match))
  match:deinit()
  assert(texts["4th"] == 1 and texts["3rd"] == 1, "a place in the grid or the followed stack's isn't there once")
  assert(not texts["1st"] and not texts["2nd"], "a stack that is still in has a place")
  assert(texts["43"] == 1 and texts["44"] == 1, "a stack that is still in has no health")
  assert(not texts["41"] and not texts["42"], "a stack that is out still has its health")
end

testThePlaceOfAStackThatIsOutReplacesItsHealth()

local function testTheWinnerStillShowsTheirHealth()
  for winner = 1, 2 do
    local match = createIdleMatch(3)
    runFrames(match, 10, 3)
    runFrames(match, 10, 3 - winner)
    assert(match.engine:hasEnded())
    for i, stack in ipairs(match.stacks) do
      stack.engine.levelData:setMaxHealth(100)
      stack.engine.health = 40 + i
    end
    local texts = MatchDrawingTestingUtils.countShownTexts(getUpdatedRoot(match))
    match:deinit()
    assert(texts[tostring(40 + winner)] == 1, "the health of winner " .. winner .. " is gone")
    assert(texts["1st  Player " .. winner] == 1, "the place of winner " .. winner .. " isn't before their name")
    assert(texts["2nd"] == 1 and texts["3rd"] == 1)
  end
end

testTheWinnerStillShowsTheirHealth()

local function testEveryPlayersBoostIsShown()
  local match = createIdleMatch(3)
  for i, player in ipairs(match.players) do
    player.boost = {healthMultiplier = 1 + i / 2, attackMultiplier = 1 + i / 10}
  end
  local texts = MatchDrawingTestingUtils.countShownTexts(getUpdatedRoot(match))
  match:deinit()
  for _, percent in ipairs({"+50%", "+100%", "+150%", "+10%", "+20%", "+30%"}) do
    assert(texts[percent] == 1, percent .. " is written " .. (texts[percent] or 0) .. " times")
  end
end

testEveryPlayersBoostIsShown()

local function testPlacesAreShownWithoutHealthToo()
  for _, playerCount in ipairs({4, 80}) do
    local match = createIdleMatch(playerCount)
    for _, stack in ipairs(match.stacks) do
      stack.engine.levelData:setMaxHealth(1)
    end
    local view = match.view
    updateView(view)
    runFrames(match, 10, 2)
    runFrames(match, 10, 1)
    local texts = MatchDrawingTestingUtils.countShownTexts(getUpdatedRoot(match))
    match:deinit()
    local lastPlace = playerCount .. "th"
    assert(texts[lastPlace] or texts[lastPlace .. "  Player 2"], "the place isn't in the grid with " .. playerCount .. " players")
    local place = DateFormat.formatOrdinal(playerCount - 1)
    assert(texts[place] or texts[place .. "  Player 1"], "the first stack's place is missing")
  end
end

testPlacesAreShownWithoutHealthToo()

local function testTeamsWinCountsAreWrittenInTheirColors()
  local match = createIdleMatch(6)
  for i, player in ipairs(match.players) do
    player:setWinCount(500 + i)
  end
  local labels = MatchDrawingTestingUtils.getLabelsByText(getUpdatedRoot(match))
  match:deinit()

  for i = 1, 6 do
    assert(labels[tostring(500 + i)].textColor == GAME.theme:getTeamColor(i), "the win count of team " .. i .. " isn't in its color")
  end
end

testTeamsWinCountsAreWrittenInTheirColors()

local function testNoHealthIsLargerThanThatOfTheFollowedStack()
  for _, playerCount in ipairs({3, 4, 6, 10, 30}) do
    local match = createIdleMatch(playerCount)
    runFrames(match, 1)
    for i, stack in ipairs(match.stacks) do
      stack.engine.levelData:setMaxHealth(999)
      stack.engine.health = 500 + i
    end
    local labels = MatchDrawingTestingUtils.getLabelsByText(getUpdatedRoot(match))
    match:deinit()
    local ownHeight = labels["501"]:getFont():getHeight()
    for i = 2, math.min(playerCount, 26) do
      assert(labels[tostring(500 + i)]:getFont():getHeight() <= ownHeight, "health is larger than one's own with " .. playerCount .. " players")
    end
  end
end

testNoHealthIsLargerThanThatOfTheFollowedStack()

local function testTeammatesAreFirstInTheGridAndTeamsStayTogether()
  local match = createIdleMatch(6, {3}, {{1, 4}, {2, 6}, {3, 5}})
  local view = match.view
  local order = tableUtils.map(view.gridStacks, function(stack) return stack.engine.which end)
  assert(table.concat(order, " ") == "5 1 4 2 6", table.concat(order, " "))
  match:deinit()
end

testTeammatesAreFirstInTheGridAndTeamsStayTogether()

---@param match ClientMatch whose players won 500 times and their number, unlike any other number drawn
---@return table<string, integer> counts of the texts around its stacks
local function countTextsWithWins(match)
  for i, player in ipairs(match.players) do
    player:setWinCount(500 + i)
  end
  return MatchDrawingTestingUtils.countShownTexts(getUpdatedRoot(match))
end

local function testOneHealthIsNotShownInALargerMatch()
  local match = createIdleMatch(4)
  for _, stack in ipairs(match.stacks) do
    stack.engine.levelData:setMaxHealth(1)
    stack.engine.health = 1
  end
  local texts = countTextsWithWins(match)
  match:deinit()

  assert(not texts["1"], "the health of a stack that has only 1 is shown")
  assert(texts["Player 1"] == 1 and texts["Player 2"] == 1)
end

testOneHealthIsNotShownInALargerMatch()

local function testNumbersAreInTheMiddleOfSmallPlatesWithTheHeartsInOnePlace()
  local match = createIdleMatch(8)
  runFrames(match, 1)
  for i, health in ipairs({200, 148, 22, 7, 111, 80, 199, 41}) do
    match.stacks[i].engine.levelData:setMaxHealth(200)
    match.stacks[i].engine.health = health
    match.players[i]:setWinCount(i * i)
  end
  local root = getUpdatedRoot(match)
  match:deinit()

  local roomRightOfHeart
  for _, plate in ipairs(MatchDrawingTestingUtils.findElements(root, "NameBelowHealthPlate")) do
    local area = MatchDrawingTestingUtils.getScreenArea(plate)
    area.bottom = area.top + plate.healthHeight
    MatchDrawingTestingUtils.checkDigitsAreInTheMiddle(plate.healthNumber.label, area, true)
    local room = area.right - MatchDrawingTestingUtils.getScreenArea(plate.healthNumber.heart).right
    roomRightOfHeart = roomRightOfHeart or room
    assert(room == roomRightOfHeart, "the heart beside " .. plate.healthNumber.label.shownText .. " is in another place than the others")
  end
  local winCountPlates = MatchDrawingTestingUtils.findElements(root, "WinCountPlate")
  assertEqual(#winCountPlates, 8)
  for _, plate in ipairs(winCountPlates) do
    MatchDrawingTestingUtils.checkDigitsAreInTheMiddle(plate.label, MatchDrawingTestingUtils.getScreenArea(plate), true)
  end
end

testNumbersAreInTheMiddleOfSmallPlatesWithTheHeartsInOnePlace()

local function testEachTeamHasOneWinCount()
  local match = createIdleMatch(5, {1}, {{1, 2}, {3, 4}, {5}})
  local texts = countTextsWithWins(match)
  match:deinit()
  assert(texts["502"] == 1 and texts["504"] == 1 and texts["505"] == 1)
  assert(not texts["501"] and not texts["503"], "a teammate has a win count of their own")
end

testEachTeamHasOneWinCount()

local function testWinCountsAppearWhenTwentyOpponentsAreLeft()
  local match = createIdleMatch(22, {1})
  runFrames(match, 1)
  local texts = countTextsWithWins(match)
  assert(not texts["501"] and not texts["522"], "win counts of 21 opponents are shown")
  runFrames(match, 100, 5)
  updateView(match.view)
  texts = countTextsWithWins(match)
  assert(texts["501"] == 1 and texts["522"] == 1)
  match:deinit()
end

testWinCountsAppearWhenTwentyOpponentsAreLeft()

local function testNoStacksOrPlatesOverlapOrLeaveTheScreen()
  local screenSizes = {{1280, 720}, {1680, 720}, {960, 720}, {800, 720}}
  local matches = {
    {playerCount = 3}, {playerCount = 4, localPlayers = {1, 2, 3, 4}}, {playerCount = 3, teams = {{1}, {2, 3}}},
    {playerCount = 4, teams = {{1, 3}, {2, 4}}}, {playerCount = 5}, {playerCount = 6, localPlayers = {1, 4}},
    {playerCount = 8, teams = {{1, 2, 3, 4}, {5, 6, 7, 8}}}, {playerCount = 20, localPlayers = {2, 3, 4, 5}}, {playerCount = 20},
    {playerCount = 26}, {playerCount = 40}
  }
  for _, options in ipairs(matches) do
    local match = createIdleMatch(options.playerCount, options.localPlayers, options.teams)
    for i, stack in ipairs(match.stacks) do
      stack.player.boost = {healthMultiplier = 1.25, attackMultiplier = i}
    end
    for _, size in ipairs(screenSizes) do
      match.view.screen:setFixedSize(size[1], size[2])
      match.view.screen:layOut()
      for _, health in ipairs({1, 100}) do
        for _, stack in ipairs(match.stacks) do
          stack.engine.levelData:setMaxHealth(health)
        end
        local root = getUpdatedRoot(match)
        local areas = {}
        for _, elementType in ipairs({"StackCell", "BackingPanel", "WinCountPlate", "TimePlate"}) do
          local elements = MatchDrawingTestingUtils.findElements(root, elementType)
          elements = tableUtils.filter(elements, function(element) return element.isVisible end)
          tableUtils.appendToList(areas, tableUtils.map(elements, MatchDrawingTestingUtils.getScreenArea))
        end
        MatchDrawingTestingUtils.checkNoneOverlapOrLeaveTheCanvas(areas, size[1], size[2], options.playerCount .. " stacks on a width of " .. size[1])
      end
    end
    match:deinit()
  end
end

testNoStacksOrPlatesOverlapOrLeaveTheScreen()

local function testStacksGetNewPlacesWithTheSizeOfTheScreen()
  local match = createIdleMatch(9)
  local view = showAllParts(match)
  local scales = {}
  for i, size in ipairs({{1680, 720}, {960, 720}, {320, 240}}) do
    view.screen:setFixedSize(size[1], size[2])
    view.screen:layOut()
    updateView(view)
    scales[i] = view.gridScale
  end
  match:deinit()
  assert(scales[1] > scales[2] and scales[2] > scales[3] and scales[3] > 0, table.concat(scales, " "))
end

testStacksGetNewPlacesWithTheSizeOfTheScreen()

local function testTheWinCountsOfTeamsOverlapNeitherTheTimeNorTheTelegraphs()
  local match = createIdleMatch(5, {1}, {{1, 2, 3}, {4, 5}})
  MatchDrawingTestingUtils.checkWinCountsBesideTheTime(match, getUpdatedRoot(match))
  match:deinit()
end

testTheWinCountsOfTeamsOverlapNeitherTheTimeNorTheTelegraphs()

local function testTheNameAndBoostFitBelowSmallStacksOfEveryScale()
  local match = createIdleMatch(5)
  for _, stack in ipairs(match.stacks) do
    stack.player.boost = {healthMultiplier = 10, attackMultiplier = 2.85}
  end
  for width = 220, 1200, 4 do
    local grid = StackGridLayout.getGrid(width, 662, IdleMatchTestingUtils.createGroupsOfOne(4), {
      showsWinCounts = false, showsHealth = true, showsBoosts = true, showsMultibars = false, hasUsualPlates = false
    })
    ui.StackGridElement({
      match = match, grid = grid, stacks = {unpack(match.stacks, 2)}, hiddenStackCount = 0, createWinCountPlate = function() end,
      layoutRules = {sizing = Layout.fixedSize(width, 662)}
    }):layOut()
  end
  match:deinit()
end

testTheNameAndBoostFitBelowSmallStacksOfEveryScale()
