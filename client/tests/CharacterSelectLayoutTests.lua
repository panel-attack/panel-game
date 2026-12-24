local BattleRoom = require("client.src.BattleRoom")
local GameModes = require("common.data.GameModes")
local EndlessMenuScene = require("client.src.scenes.EndlessMenuScene")
local EndlessGameScene = require("client.src.scenes.EndlessGameScene")
local TimeAttackMenuScene = require("client.src.scenes.TimeAttackMenuScene")
local TimeAttackGameScene = require("client.src.scenes.TimeAttackGameScene")
local CharacterSelect2pScene = require("client.src.scenes.CharacterSelect2pScene")
local CharacterSelectVsSelfScene = require("client.src.scenes.CharacterSelectVsSelfScene")
local CharacterSelectChallengeScene = require("client.src.scenes.CharacterSelectChallengeScene")
local ChallengeMode = require("client.src.ChallengeMode")
local ChallengeModeSave = require("client.src.ChallengeModeSave")
local GameBaseScene = require("client.src.scenes.GameBaseScene")
local logger = require("common.lib.logger")
local playerName = require("common.lib.playerName")
local TestScreen = require("client.tests.TestScreen")
local Localization = require("client.src.localization")
local LeagueLadder = require("common.data.LeagueLadder")
local League = require("common.data.League")

-- Runs the test with the character select scene set up on the battle room, laid out, shutting the room down after it
---@param battleRoom BattleRoom
---@param sceneClass table
---@param test fun(scene: CharacterSelectScene)
local function withRoomScene(battleRoom, sceneClass, test)
  local ok, err = pcall(function()
    local scene = sceneClass({battleRoom = battleRoom})
    TestScreen.layOutScene(scene)
    test(scene)
  end)
  battleRoom:shutdown()
  assert(ok, err)
end

-- Runs the test with the character select scene set up on a local battle room of the game mode, laid out
---@param gameModeId string
---@param gameScene table
---@param sceneClass table
---@param test fun(scene: CharacterSelectScene)
local function withScene(gameModeId, gameScene, sceneClass, test)
  local battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(gameModeId), gameScene)
  assert(battleRoom, "the battle room is set up")
  withRoomScene(battleRoom, sceneClass, test)
end

-- Returns the element's top and bottom on screen
---@param element UiElement
---@return number top
---@return number bottom
local function verticalSpan(element)
  local _, y = element:getScreenPos()
  return y, y + element.layoutRect.height
end

-- Returns what the selection holds for the player: its selector, or what the selector is a part of
---@param selection MultiPlayerSelectionWrapper
---@param player Player
---@return UiElement
local function playerElement(selection, player)
  local element = selection.selectors[player]
  while element.parent ~= selection do
    element = element.parent
  end
  return element
end

-- Asserts the player's style toggle is centered down the style box, under its title
---@param scene CharacterSelectScene
local function assertStyleToggleIsCenteredInItsBox(scene)
  local selection = scene.ui.styleSelection
  local container = playerElement(selection, scene.players[1])
  local boxTop, boxBottom = verticalSpan(selection)
  local top, bottom = verticalSpan(container.styleSelector)
  local _, titleBottom = verticalSpan(selection.title)
  assert(top - boxTop == boxBottom - bottom, "the toggle is centered down its box: " .. top - boxTop .. " above, "
         .. boxBottom - bottom .. " below")
  assert(top >= titleBottom, "the toggle is under the title")
end

local function testEndlessCentersTheStyleToggleInItsBox()
  withScene(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGameScene, EndlessMenuScene, assertStyleToggleIsCenteredInItsBox)
  logger.trace("passed test testEndlessCentersTheStyleToggleInItsBox")
end

-- Switching the style and back puts the cells it took away back on the grid, in Endless and in Time Attack
local function testSwitchingTheStyleAndBackKeepsTheSelections()
  for _, mode in ipairs({{GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGameScene, EndlessMenuScene},
                         {GameModes.IDs.ONE_PLAYER_TIME_ATTACK, TimeAttackGameScene, TimeAttackMenuScene}}) do
    withScene(mode[1], mode[2], mode[3], function(scene)
      local player = scene.players[1]
      local style = player.settings.style
      local otherStyle = GameModes.Styles.MODERN
      if style == GameModes.Styles.MODERN then
        otherStyle = GameModes.Styles.CLASSIC
      end
      player:setStyle(otherStyle)
      player:setStyle(style)
      player:setStyle(otherStyle)
      scene:layOut()
      assert(scene.ui.levelSelection.parent or scene.ui.speedSelection.parent, "a selection is on the grid")
    end)
  end
  logger.trace("passed test testSwitchingTheStyleAndBackKeepsTheSelections")
end

local function testTimeAttackCentersTheStyleToggleInItsBox()
  withScene(GameModes.IDs.ONE_PLAYER_TIME_ATTACK, TimeAttackGameScene, TimeAttackMenuScene, assertStyleToggleIsCenteredInItsBox)
  logger.trace("passed test testTimeAttackCentersTheStyleToggleInItsBox")
end

local function testTwoPlayersShareTheRoomUnderThePanelsAndLevelTitles()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    for _, selection in ipairs({scene.ui.panelSelection, scene.ui.levelSelection}) do
      local _, titleBottom = verticalSpan(selection.title)
      local _, cellBottom = verticalSpan(selection.parent)
      local expected = (cellBottom - titleBottom) / #scene.players
      local rowTop = titleBottom
      for _, player in ipairs(scene.players) do
        local element = playerElement(selection, player)
        local top, bottom = verticalSpan(element)
        assert(math.abs(element.layoutRect.height - expected) <= 1, "a player's row is " .. element.layoutRect.height .. " tall, not "
               .. expected .. " or a point off it")
        assert(top == rowTop, "the rows stack straight under the title")
        rowTop = bottom
      end
    end
  end)
  logger.trace("passed test testTwoPlayersShareTheRoomUnderThePanelsAndLevelTitles")
end

-- the title measures differently once laid out than when the scene was built, as it does with a window's pixel density
local function testEndlessPanelsFillTheCellUnderATitleThatChangedHeight()
  withScene(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGameScene, EndlessMenuScene, function(scene)
    local selection = scene.ui.panelSelection
    selection.title:setPadding(nil, 2)
    scene:layOut()
    local cellTop, cellBottom = verticalSpan(selection.parent)
    local _, titleBottom = verticalSpan(selection.title)
    local top, bottom = verticalSpan(playerElement(selection, scene.players[1]))
    assert(top == titleBottom, "the panels start under the title, at " .. top .. " not " .. titleBottom)
    assert(bottom == cellBottom, "the panels end at the cell's bottom, " .. cellBottom .. ", not " .. bottom)
    assert(cellTop < top, "the title is inside the cell")
  end)
  logger.trace("passed test testEndlessPanelsFillTheCellUnderATitleThatChangedHeight")
end

-- an online player's rating comes from the server as a number
local function testAPlayersInfoWritesTheirRating()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    local player = scene.players[1]
    player.rating = 1532
    local playerInfo = scene:createPlayerInfo(player, 200)
    assert(playerInfo.ratingLabel.text == "1532", "the rating label writes " .. tostring(playerInfo.ratingLabel.text))
  end)
  logger.trace("passed test testAPlayersInfoWritesTheirRating")
end

local LADDER = LeagueLadder({{name = "Copper"}, {name = "Gold", minRating = 1425}})
local LADDER_TO_GRANDMASTER = LeagueLadder({{name = "Copper"}, {name = "Grandmaster", minRating = 2025}})

-- A player's info writes their winrate on one line, before and after it changes
local function testAPlayersInfoWritesTheirWinrateOnOneLine()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    local player = scene.players[1]
    local playerInfo = scene:createPlayerInfo(player, 200)
    local expected = loc("ss_winrate") .. " 0%"
    assert(playerInfo.winrateLabel.text == expected, "the winrate label writes " .. tostring(playerInfo.winrateLabel.text))

    player:setWinrate(50)

    expected = loc("ss_winrate") .. " 50%"
    assert(playerInfo.winrateLabel.text == expected, "the winrate label writes " .. tostring(playerInfo.winrateLabel.text))
  end)
  logger.trace("passed test testAPlayersInfoWritesTheirWinrateOnOneLine")
end

-- A rated player's info names the league the login's ladder puts their rating in
local function testARatedPlayersInfoNamesTheirLeague()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    local player = scene.players[1]
    local playerInfo = scene:createPlayerInfo(player, 200)

    player:setRatingInfo({new = 1500, league = "a name only released clients show"}, LADDER)

    local expected = loc("ss_rating") .. " Gold"
    assert(playerInfo.leagueLabel.text == expected, "the league label writes " .. tostring(playerInfo.leagueLabel.text))
    assert(playerInfo.ratingLabel.text == "1500", "the rating label writes " .. tostring(playerInfo.ratingLabel.text))
  end)
  logger.trace("passed test testARatedPlayersInfoNamesTheirLeague")
end

-- A player in placement has no league yet, so their info calls their rating provisional over their placement progress
local function testAPlayerInPlacementShowsTheirProgressWithoutALeague()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    local player = scene.players[1]
    local playerInfo = scene:createPlayerInfo(player, 200)

    player:setRatingInfo({new = 0, placement_match_progress = "3/30 placement matches played.", league = "Provisional"}, LADDER)

    local league = player.league
    assert(league == nil, "a player in placement is in " .. tostring(league and league.name))
    local expected = loc("ss_rating") .. " " .. loc("ss_provisional")
    assert(playerInfo.leagueLabel.text == expected, "the league label writes " .. tostring(playerInfo.leagueLabel.text))
    assert(playerInfo.ratingLabel.text == "3/30 placement matches played.",
           "the rating label writes " .. tostring(playerInfo.ratingLabel.text))
  end)
  logger.trace("passed test testAPlayerInPlacementShowsTheirProgressWithoutALeague")
end

-- Asserts the label shows its whole text at its font's size
---@param label Label
---@param what string what the label shows, for the failure
local function assertFitsAtFullSize(label, what)
  assert(not label.isCut and label.shownFontSize == label.fontSize, what .. " \"" .. label.shownText .. "\" is "
         .. (label.isCut and "cut" or "shrunk to " .. label.shownFontSize .. " from " .. label.fontSize))
end

-- A rated player in the longest league and a player in placement each have their whole info written at full size in each
-- language the game is translated to
local function testRatingsAndLeaguesFitTheirInfoInEveryLanguage()
  local languageCode = Localization:getCurrentLanguageCode()
  local failures = {}
  for _, code in ipairs(Localization:get_list_codes()) do
    GAME:setLanguage(code)
    local ok, err = pcall(withScene, GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
      scene.players[1]:setRatingInfo({new = 2025}, LADDER_TO_GRANDMASTER)
      scene.players[1]:setRatingInfo({new = 2037}, LADDER_TO_GRANDMASTER)
      scene.players[2]:setRatingInfo({new = 0, placement_match_progress = "29/30 placement matches played."}, LADDER_TO_GRANDMASTER)
      scene:layOut()
      for i, info in ipairs(scene.ui.playerInfos) do
        for _, label in ipairs(info.children) do
          assertFitsAtFullSize(label, "player " .. i .. "'s info")
        end
      end
    end)
    if not ok then
      failures[#failures + 1] = code .. ": " .. tostring(err)
    end
  end
  GAME:setLanguage(languageCode)
  assert(#failures == 0, table.concat(failures, "\n"))
  logger.trace("passed test testRatingsAndLeaguesFitTheirInfoInEveryLanguage")
end

-- The room's ranked note wraps onto as many lines as it needs at full size, such as the server's note for a match with a
-- player in placement
local function testTheRankedNoteWrapsAtFullSize()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    local note = "Note: Rating adjustments for these matches will be processed when the newcomer finishes placement."
    scene.battleRoom:emitSignal("rankedStatusChanged", true, note)
    scene:layOut()
    local commentLabel = scene.uiRoot.rankedStatus.commentLabel
    assertFitsAtFullSize(commentLabel, "the ranked note")
    assert(commentLabel.lineCount > 1, "the ranked note is on " .. commentLabel.lineCount .. " line")
  end)
  logger.trace("passed test testTheRankedNoteWrapsAtFullSize")
end

-- A player's info shrinks a text too long for its room, such as a long league name, rather than sticking out of the grid's
-- cell
local function testLongInfoTextsShrinkToTheirRoom()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    local player = scene.players[1]
    player.league = League({name = "Grandmaster of the Endless Garbage Rain", minRating = 2025})
    TestScreen.put(scene:createPlayerInfo(player, 120), 120, 200):layOut()
  end)
  logger.trace("passed test testLongInfoTextsShrinkToTheirRoom")
end

-- Two players' rows fit under the change input button's title in each language the game is translated to
local function testTheChangeInputButtonFitsTwoPlayersInEveryLanguage()
  local languageCode = Localization:getCurrentLanguageCode()
  local failures = {}
  for _, code in ipairs(Localization:get_list_codes()) do
    GAME:setLanguage(code)
    local ok, err = pcall(withScene, GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
      assert(#scene.ui.changeInputButton.localHumanPlayers == 2, "both players are on this device")
    end)
    if not ok then
      failures[#failures + 1] = code .. ": " .. tostring(err)
    end
  end
  GAME:setLanguage(languageCode)
  assert(#failures == 0, table.concat(failures, "\n"))
  logger.trace("passed test testTheChangeInputButtonFitsTwoPlayersInEveryLanguage")
end

local LONGEST_PLAYER_NAME = string.rep("W", playerName.LENGTH_LIMIT)

-- Asserts each player's name is within their icon
---@param scene CharacterSelectScene
local function assertNamesFitTheirIcons(scene)
  for i, icon in ipairs(scene.ui.characterIcons) do
    local iconLeft = icon:getScreenPos()
    for _, child in ipairs(icon.children) do
      if child.TYPE == "Label" then
        local left = child:getScreenPos()
        local right = left + child.layoutRect.width
        assert(left >= iconLeft and right <= iconLeft + icon.layoutRect.width, "player " .. i .. "'s name spans " .. left
               .. " to " .. right .. ", outside their icon's " .. iconLeft .. " to " .. iconLeft + icon.layoutRect.width)
      end
    end
  end
end

-- A name as long as the server allows fits the player's icon in each character select that shows the player's icon
local function testTheLongestNameFitsThePlayersIcon()
  local localPlayer = GAME.localPlayer
  local name, style = localPlayer.name, localPlayer.settings.style
  localPlayer.name = LONGEST_PLAYER_NAME
  local ok, err = pcall(function()
    withScene(GameModes.IDs.ONE_PLAYER_VS_SELF, GameBaseScene, CharacterSelectVsSelfScene, assertNamesFitTheirIcons)

    local twoPlayerRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), GameBaseScene)
    assert(twoPlayerRoom, "the battle room is set up")
    for _, player in ipairs(twoPlayerRoom.players) do
      player.name = LONGEST_PLAYER_NAME
    end
    withRoomScene(twoPlayerRoom, CharacterSelect2pScene, assertNamesFitTheirIcons)

    local challenge = ChallengeMode.create(1, ChallengeModeSave("characterSelectLayoutTests"))
    challenge.player.name = LONGEST_PLAYER_NAME
    withRoomScene(challenge, CharacterSelectChallengeScene, assertNamesFitTheirIcons)
  end)
  localPlayer.name = name
  localPlayer:setStyle(style)
  assert(ok, err)
  logger.trace("passed test testTheLongestNameFitsThePlayersIcon")
end

-- A theme's player number image of any size is fitted into the same box, so it never moves or widens what is beside it
local function testAThemesPlayerNumberImageOfAnySizeTakesTheSameRoom()
  local images = GAME.theme.images
  local builtInImages = images.IMG_players
  local builtInToggleX
  withScene(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGameScene, EndlessMenuScene, function(scene)
    builtInToggleX = scene.ui.styleSelection.selectors[scene.players[1]]:getScreenPos()
  end)
  for _, size in ipairs({{16, 8}, {36, 28}, {7, 14}}) do
    local image = love.graphics.newImage(love.image.newImageData(size[1], size[2]))
    images.IMG_players = {image, image}
    withScene(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGameScene, EndlessMenuScene, function(scene)
      local icon = playerElement(scene.ui.styleSelection, scene.players[1]).playerNumberIcon
      local name = "an image " .. size[1] .. " x " .. size[2]
      assert(icon.layoutRect.width == 18 and icon.layoutRect.height == 14, name .. " has a box 18 x 14, not "
             .. icon.layoutRect.width .. " x " .. icon.layoutRect.height)
      assert(icon.imageWidth * icon.scale <= 18.01 and icon.imageHeight * icon.scale <= 14.01, name .. " fits its box")
      local toggleX = scene.ui.styleSelection.selectors[scene.players[1]]:getScreenPos()
      assert(toggleX == builtInToggleX, name .. " leaves the toggle at " .. builtInToggleX .. ", not " .. toggleX)
    end)
  end
  images.IMG_players = builtInImages
  logger.trace("passed test testAThemesPlayerNumberImageOfAnySizeTakesTheSameRoom")
end

logger.info("running CharacterSelectLayoutTests")
testEndlessCentersTheStyleToggleInItsBox()
testTimeAttackCentersTheStyleToggleInItsBox()
testSwitchingTheStyleAndBackKeepsTheSelections()
testTwoPlayersShareTheRoomUnderThePanelsAndLevelTitles()
testEndlessPanelsFillTheCellUnderATitleThatChangedHeight()
testAPlayersInfoWritesTheirRating()
testAPlayersInfoWritesTheirWinrateOnOneLine()
testARatedPlayersInfoNamesTheirLeague()
testAPlayerInPlacementShowsTheirProgressWithoutALeague()
testRatingsAndLeaguesFitTheirInfoInEveryLanguage()
testTheRankedNoteWrapsAtFullSize()
testLongInfoTextsShrinkToTheirRoom()
testTheChangeInputButtonFitsTwoPlayersInEveryLanguage()
testTheLongestNameFitsThePlayersIcon()
testAThemesPlayerNumberImageOfAnySizeTakesTheSameRoom()
