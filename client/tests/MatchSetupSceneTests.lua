local BattleRoom = require("client.src.BattleRoom")
local ChallengeMode = require("client.src.ChallengeMode")
local ChallengeModeSave = require("client.src.ChallengeModeSave")
local Player = require("client.src.Player")
local GameModes = require("common.data.GameModes")
local LeagueLadder = require("common.data.LeagueLadder")
local LevelPresets = require("common.data.LevelPresets")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local UIKeyPress = require("client.src.input.UIKeyPress")
local InputSource = require("client.src.input.InputSource")
local MatchSetupScene = require("client.src.scenes.MatchSetupScene")
local NavigationStack = require("client.src.NavigationStack")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local Scene = require("client.src.scenes.Scene")
local HoldToLeave = require("client.src.scenes.characterSelect.HoldToLeave")
local PickableMods = require("client.src.scenes.characterSelect.PickableMods")
local ModPickerPage = require("client.src.scenes.characterSelect.ModPickerPage")
local Theme = require("client.src.mods.Theme")
local Layout = require("client.src.ui.Layout")
local TestEndlessSettings = require("client.tests.TestEndlessSettings")
local TestInput = require("client.tests.TestInput")
local TestScreen = require("client.tests.TestScreen")

local FRAME = 1 / 60
local CANVAS_SIZES = {{consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT}, {844, 390}, {667, 375}, {568, 320}, {390, 844}, {375, 667}, {320, 568}}

-- Gives the game a canvas of the size at the scale of the last one, so no image is loaded again for another scale
---@param width integer
---@param height integer
local function setCanvasSize(width, height)
  local previousCanvas = GAME.globalCanvas
  GAME.globalCanvas = love.graphics.newCanvas(width, height, {dpiscale = previousCanvas:getDPIScale()})
  previousCanvas:release()
end

-- Returns a room of the mode with so many local players, each with a device of their own, and so many players elsewhere
---@param modeId string
---@param localCount integer
---@param otherCount integer?
---@return BattleRoom
local function createRoom(modeId, localCount, otherCount)
  otherCount = otherCount or 0
  local mode = GameModes.getPreset(modeId)
  if modeId == GameModes.IDs.FREE_FOR_ALL then
    mode = GameModes.createFreeForAll(localCount + otherCount)
  end
  local room = BattleRoom(mode, nil, otherCount > 0)
  for i = 1, localCount + otherCount do
    local player = Player("Player" .. i, i, i <= localCount)
    player:setCharacter(visibleCharacters[1])
    player:setStage(visibleStages[1])
    player:setPanels(visiblePanels[1])
    player.settings.inputMethod = "controller"
    if player.isLocal then
      player.inputConfiguration = TestInput.device()
    end
    room:addPlayer(player)
  end
  room.spectating = localCount == 0
  return room
end

-- Shuts the room down without giving its players' devices back to the input manager, as they are the test's own
---@param room BattleRoom
local function closeRoom(room)
  for _, player in ipairs(room.players) do
    player.inputConfiguration = nil
  end
  room:shutdown()
end

---@param room BattleRoom
---@return MatchSetupScene
local function openScene(room)
  return TestScreen.layOutScene(MatchSetupScene({battleRoom = room}))
end

-- Presses the button for a frame, or holds it for the seconds, as the player's device does
---@param scene MatchSetupScene
---@param player Player
---@param press UIKeyPress
---@param seconds number?
local function pressButton(scene, player, press, seconds)
  local device = assert(player.inputConfiguration, "the player has no device to press")
  device.isDown[press.keyName] = true
  scene:dispatchPresses(FRAME)
  scene:updateSelf(FRAME)
  device.isDown[press.keyName] = nil
  local held = 0
  while held < (seconds or 0) do
    held = held + FRAME
    device.isPressed[press.keyName] = held
    scene:dispatchPresses(FRAME)
    scene:updateSelf(FRAME)
  end
  device.isPressed[press.keyName] = nil
  scene:dispatchPresses(FRAME)
  scene:updateSelf(FRAME)
  scene:layOut()
end

---@param scene MatchSetupScene
---@return OpponentList
local function getOpponentList(scene)
  return assert(scene.opponentList, "the scene has no list of opponents")
end

---@param column PlayerColumn
---@return ModPickerPage
local function getPicker(column)
  return assert(column.picker, "the column shows no picker")
end

---@param column PlayerColumn
---@param name PlayerSettingName
---@return Label
local function getSubtitle(column, name)
  return assert(column.rows[name].subtitle, "the row has no subtitle")
end

---@param column PlayerColumn
---@param id string
---@return ModTile
local function openFolderOf(column, id)
  while true do
    local page = getPicker(column)
    for _, line in ipairs(page.tileLines) do
      for i, tile in ipairs(line.tiles) do
        if tile.modId == id then
          page.menu:setSelectedIndex(tableUtils.indexOf(page.menu.menuItems, line.row))
          line.row:selectButton(i)
          return tile
        end
      end
    end
    local folder = tableUtils.first(page.options.folder.folders, function(inner)
      return tableUtils.contains(inner.allIds, id)
    end)
    assert(folder, "a folder holds " .. id)
    page.options.onOpenFolder(folder)
  end
end

-- Moves the selection of the player's column onto the row of the setting
---@param column PlayerColumn
---@param name PlayerSettingName
local function selectRow(column, name)
  column.menu:setSelectedIndex(tableUtils.indexOf(column.settingNames, name))
end

---@param element UiElement
---@param name string
local function assertIsOnCanvas(element, name)
  local width, height = GAME:getCanvasSize()
  local x, y = element:getScreenPos()
  assert(x >= 0 and y >= 0 and x + element.layoutRect.width <= width and y + element.layoutRect.height <= height,
         name .. " is off the canvas at " .. x .. ", " .. y .. " sized " .. element.layoutRect.width .. " x " .. element.layoutRect.height)
end

---@param element UiElement
---@param name string
local function assertNothingScrollsSideways(element, name)
  local clip = element.layoutRules.clip
  assert(not (clip and clip.horizontal), name .. " has something that scrolls sideways")
  for _, child in ipairs(element.children) do
    assertNothingScrollsSideways(child, name)
  end
end

local function testEveryModeFitsTheCanvas()
  local ids = GameModes.IDs
  for _, size in ipairs(CANVAS_SIZES) do
    setCanvasSize(size[1], size[2])
    for _, case in ipairs({{ids.ONE_PLAYER_ENDLESS, 1}, {ids.ONE_PLAYER_TIME_ATTACK, 1}, {ids.ONE_PLAYER_VS_SELF, 1},
                           {ids.ONE_PLAYER_TRAINING, 1}, {ids.TWO_PLAYER_VS, 1, 1}, {ids.TWO_PLAYER_VS, 1, 3}, {ids.TWO_PLAYER_VS, 2},
                           {ids.TWO_PLAYER_VS, 1, 20}, {ids.TWO_PLAYER_VS, 0, 2}, {ids.TWO_PLAYER_TIME_ATTACK, 1, 1}}) do
      local room = createRoom(case[1], case[2], case[3])
      local scene = openScene(room)
      local name = case[1] .. " with " .. case[2] .. " local and " .. (case[3] or 0) .. " others at " .. size[1]
      assertIsOnCanvas(scene.lane, "everything of " .. name)
      assertNothingScrollsSideways(scene.lane, name)
      local list = scene.opponentList
      if list then
        assertIsOnCanvas(list, "the opponents of " .. name)
        assert(list.layoutRect.height >= list.cards[1].layoutRect.height, "a whole card can be seen of " .. name)
      end
      for _, column in ipairs(scene.columns) do
        assertIsOnCanvas(column, "a column of " .. name)
        for _, kind in ipairs({PickableMods.character, PickableMods.stage, PickableMods.panels}) do
          column:openPicker(kind)
          openFolderOf(column, kind.getVisibleIds()[1])
          scene:layOut()
        end
      end
      closeRoom(room)
    end
  end
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testEveryModeFitsTheCanvas")
end

-- Returns the server's free for all room with this client's player and so many others
---@param otherCount integer
---@return BattleRoom
local function createFreeForAllRoom(otherCount)
  local settings = {level = 5, levelData = LevelPresets.getModern(5), characterId = visibleCharacters[1]}
  local players = {{name = "Me", publicId = GAME.localPlayer.publicId, playerNumber = 1, winCount = 3, settings = settings}}
  for i = 1, otherCount do
    players[i + 1] = {name = "Player" .. i, publicId = 1000 + i, playerNumber = i + 1, winCount = i, settings = settings}
  end
  return BattleRoom.createFromServerMessage({
    roomNumber = 1, gameMode = GameModes.getJSONData(GameModes.createFreeForAll(20)), ranked = false, isOpen = true,
    hasTaunts = false, isLevelChosen = false, isSpectating = false, isMatchRunning = false, secondsUntilMatch = 12, players = players,
  })
end

---@param playerCount integer
---@return MatchResults
local function createResults(playerCount)
  local results = {players = {}, hasBoosts = true, averageFramesSurvived = 3600, averageLinesPerMinute = 50}
  for i = 1, playerCount do
    results.players[i] = {
      name = "Player" .. i, publicId = 1000 + i, place = i, framesSurvived = 7200 - 100 * i, garbageLinesPerMinute = 100 - i,
      boostLinesPerMinute = 3, isOwn = i == playerCount, boost = {healthMultiplier = 1, attackMultiplier = 1},
    }
  end
  return results
end

local function testTheFreeForAllRoomFitsTheCanvas()
  local name = GAME.localPlayer.name
  GAME.localPlayer.name = "Me"
  for _, size in ipairs(CANVAS_SIZES) do
    setCanvasSize(size[1], size[2])
    for _, otherCount in ipairs({0, 1, 19}) do
      local room = createFreeForAllRoom(otherCount)
      local scene = openScene(room)
      local roomName = "the free for all with " .. otherCount .. " others at " .. size[1]
      for _ = 1, 2 do
        assertIsOnCanvas(scene.lane, "everything of " .. roomName)
        assertIsOnCanvas(scene.nextMatchPanel, "the panel of " .. roomName)
        assertNothingScrollsSideways(scene.lane, roomName)
        room:setLastResults(createResults(otherCount + 1))
        scene:layOut()
      end
      assert(assert(scene.nextMatchPanel).resultsTable, "the results of " .. roomName .. " aren't shown")
      for _, kind in ipairs({PickableMods.character, PickableMods.stage, PickableMods.panels}) do
        scene.columns[1]:openPicker(kind)
        scene:layOut()
      end
      assertIsOnCanvas(scene.columns[1], "the picker of " .. roomName)
      room:shutdown()
    end
  end
  GAME.localPlayer.name = name
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testTheFreeForAllRoomFitsTheCanvas")
end

-- An element that doesn't fit its parent stops a debug build, so laying the overlay out is the check
local function testTheInputDevicesOfTwoPlayersFitAPhone()
  for _, size in ipairs(CANVAS_SIZES) do
    setCanvasSize(size[1], size[2])
    local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 2)
    local scene = openScene(room)
    local overlay = scene.inputDeviceOverlay
    overlay:open()
    scene:layOut()
    for i, slot in ipairs(overlay.playerSlots) do
      assertIsOnCanvas(slot, "the slot of player " .. i .. " on a canvas " .. size[1] .. " wide")
    end
    overlay:close()
    closeRoom(room)
  end
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testTheInputDevicesOfTwoPlayersFitAPhone")
end

-- Opens a room with an opponent in which everyone has a long rating that just changed, a ping and wins, and is ready
---@param test fun(scene: MatchSetupScene)
local function withLongStats(test)
  local pingOf = GAME.netClient.pingOf
  GAME.netClient.pingOf = function()
    return {average = 145, jitter = 5}
  end
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local ladder = LeagueLadder({{name = "Grandmaster"}})
  for _, player in ipairs(room.players) do
    player:setRatingInfo({new = 2040}, ladder)
    player:setRatingInfo({new = 2052}, ladder)
    player:setWinCount(12)
    player:setWinrate(100)
    player:setWantsReady(true)
    player:setLoaded(true)
  end
  test(openScene(room))
  GAME.netClient.pingOf = pingOf
  closeRoom(room)
end

---@param label Label
---@param name string
local function assertIsReadable(label, name)
  assert(not label.isCut, name .. " is cut: " .. label.shownText)
  assert(label.shownFontSize >= 11, name .. " is shrunk to " .. label.shownFontSize)
  assert(label.drawable:getWidth() <= label.layoutRect.width, name .. " is wider than its label")
end

local function testLongStatsCanBeRead()
  for _, size in ipairs(CANVAS_SIZES) do
    setCanvasSize(size[1], size[2])
    withLongStats(function(scene)
      local card = getOpponentList(scene).cards[1]
      assertIsReadable(scene.columns[1].nameplate.detailLabel, "the header at " .. size[1])
      assertIsReadable(assert(card.nameplate.pingLabel).label, "the opponent's ping at " .. size[1])
      assertIsReadable(card.nameplate.nameLabel, "the opponent's name at " .. size[1])
    end)
  end
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testLongStatsCanBeRead")
end

-- A player in placement has no league, so their progress stands where its picture would
local function testAPlayerInPlacementShowsTheirProgress()
  for _, size in ipairs({{consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT}, {320, 568}}) do
    setCanvasSize(size[1], size[2])
    withLongStats(function(scene)
      for _, player in ipairs(scene.battleRoom.players) do
        player:setRatingInfo({new = 0, placement_match_progress = "29/30 placement matches played."},
                             LeagueLadder({{name = "Grandmaster"}}))
      end
      scene:layOut()
      for name, owner in pairs({header = scene.columns[1], card = getOpponentList(scene).cards[1]}) do
        local leagueRating = assert(owner.leagueRating)
        local label = assert(leagueRating.caption).label
        assert(label.text == "29/30", "the " .. name .. " says the progress, not " .. label.text)
        assert(not leagueRating.picture, "the " .. name .. " has no picture of a league")
        assert(label.layoutRect.width <= leagueRating.layoutRect.width, "the progress fits its room in the " .. name)
      end
    end)
  end
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testAPlayerInPlacementShowsTheirProgress")
end

local function testTheRatingIsOnTheLeaguePictureAtEverySize()
  for _, size in ipairs(CANVAS_SIZES) do
    setCanvasSize(size[1], size[2])
    withLongStats(function(scene)
      for name, owner in pairs({header = scene.columns[1], card = getOpponentList(scene).cards[1]}) do
        local leagueRating = assert(owner.leagueRating)
        assert(leagueRating.picture, "the " .. name .. " shows the picture of the league at " .. size[1])
        assert(assert(leagueRating.caption).label.text == "2052", "the rating is on it")
        local detail = owner.nameplate.detailLabel.text
        assert(not detail:find("2052", 1, true), "the rating is under the name too: " .. detail)
      end
      assert(scene.columns[1].nameplate.detailLabel.text:find("(+12)", 1, true), "the player reads how their rating changed")
    end)
  end
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testTheRatingIsOnTheLeaguePictureAtEverySize")
end

-- An offline player's rating of an earlier online match has nothing to do with the room
local function testAnOfflineRoomShowsNoRating()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 2)
  room.players[1]:setRatingInfo({new = 1500}, LeagueLadder({{name = "Grandmaster"}}))
  local scene = openScene(room)
  assert(not scene.columns[1].leagueRating, "the header has no rating")
  closeRoom(room)
  logger.trace("passed test testAnOfflineRoomShowsNoRating")
end

-- Whole cards show while everyone's fit, and one line each otherwise, so all opponents look alike
local function testOpponentsAreWholeCardsWhileTheyFit()
  for count = 1, 7 do
    local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, count)
    local scene = openScene(room)
    local list = getOpponentList(scene)
    assert(#list.cards == count, "each opponent has a card")
    for _, card in ipairs(list.cards) do
      assert(card.isRow == (count > 4), "a card of " .. count .. " is in the wrong size")
      assertIsOnCanvas(card, "a card of " .. count)
    end
    local lastCard = list.cards[count]
    assert(lastCard.layoutRect.y + lastCard.layoutRect.height <= list.layoutRect.height, count .. " cards fit without scrolling")
    closeRoom(room)
  end
  logger.trace("passed test testOpponentsAreWholeCardsWhileTheyFit")
end

---@param card OpponentCard
---@return string # where each part of the card is and how large it is
local function describeParts(card)
  local parts = {}
  for _, element in ipairs({card.nameplate, card.leagueRating, card.levelPicture, card.winsBadge, card.readyMark}) do
    local x, y = element:getScreenPos()
    parts[#parts + 1] = table.concat({x, y, element.layoutRect.width, element.layoutRect.height}, " ")
  end
  return table.concat(parts, ", ")
end

-- The room for the ready text is the same whether the opponent is ready, in every language and size
local function testNothingMovesWhenAnOpponentGetsReady()
  local languageCode = Localization:getCurrentLanguageCode()
  for _, size in ipairs({{consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT}, {844, 390}, {568, 320}, {375, 667}, {320, 568}}) do
    setCanvasSize(size[1], size[2])
    for _, code in ipairs(Localization:get_list_codes()) do
      GAME:setLanguage(code)
      withLongStats(function(scene)
        local card = getOpponentList(scene).cards[1]
        local status = assert(card.readyMark)
        local name = " in " .. code .. " at " .. size[1]
        assert(status.label.text == loc("ready") and status.check.isReady, "the card says they are ready" .. name)
        assertIsReadable(status.label, "ready" .. name)
        local before = describeParts(card)
        card.player:setWantsReady(false)
        scene:layOut()
        assert(not status.check.isReady, "the check is gone" .. name)
        assert(not status.label.isVisible, "the card says nothing of a player who isn't ready" .. name)
        assert(describeParts(card) == before, "a part moved" .. name .. " from " .. before .. " to " .. describeParts(card))
      end)
    end
  end
  GAME:setLanguage(languageCode)
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testNothingMovesWhenAnOpponentGetsReady")
end

-- An element that doesn't fit its parent stops a debug build, so laying the headers out checks the rest of them
local function testTheHeadersOfTwoPlayersFitInEveryLanguage()
  local languageCode = Localization:getCurrentLanguageCode()
  for _, size in ipairs({{320, 568}, {375, 667}, {568, 320}}) do
    setCanvasSize(size[1], size[2])
    for _, code in ipairs(Localization:get_list_codes()) do
      GAME:setLanguage(code)
      local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 2)
      for _, player in ipairs(room.players) do
        player:setWinrate(100)
        player:setLoaded(false)
      end
      local detailLabel = openScene(room).columns[1].nameplate.detailLabel
      assert(not detailLabel.isVisible or not detailLabel.isCut, "the win rate is cut in " .. code .. " at " .. size[1])
      closeRoom(room)
    end
  end
  GAME:setLanguage(languageCode)
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testTheHeadersOfTwoPlayersFitInEveryLanguage")
end

---@param pictures UiElement
---@param player Player
---@param name string
local function assertShowsPanelsOfLevel(pictures, player, name)
  local count = player.settings.levelData.colors + 1
  assert(#pictures.children == count, name .. " shows " .. #pictures.children .. " panels rather than " .. count)
end

local function testThePanelsShowEveryColorOfTheLevel()
  for _, size in ipairs({{consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT}, {375, 667}}) do
    setCanvasSize(size[1], size[2])
    local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
    local scene = openScene(room)
    local column = scene.columns[1]
    for _, level in ipairs({10, 5}) do
      for _, player in ipairs(room.players) do
        player:setLevelData(LevelPresets.getModern(level))
      end
      scene:layOut()
      local name = " at level " .. level .. " and a width of " .. size[1]
      assertShowsPanelsOfLevel(column.rows.panels.picture, room.players[1], "the row" .. name)
      column:openPicker(PickableMods.panels)
      local tile = openFolderOf(column, visiblePanels[1])
      scene:layOut()
      assertShowsPanelsOfLevel(tile.picture, room.players[1], "the picker" .. name)
      column:showPicker(nil)
    end
    closeRoom(room)
  end
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testThePanelsShowEveryColorOfTheLevel")
end

local function testFourLocalPlayersFitALandscapeCanvas()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 4)
  local scene = openScene(room)
  assert(#scene.columns == 4, "each local player has a column")
  for _, column in ipairs(scene.columns) do
    assertIsOnCanvas(column, "a column of four")
    for _, kind in ipairs({PickableMods.character, PickableMods.stage, PickableMods.panels}) do
      column:openPicker(kind)
      scene:layOut()
    end
  end
  closeRoom(room)
  logger.trace("passed test testFourLocalPlayersFitALandscapeCanvas")
end

---@param element UiElement
---@param image love.Texture
---@return UiElement?
local function findShownPicture(element, image)
  if not element.isVisible then
    return nil
  elseif element.image == image then
    return element
  end
  for _, child in ipairs(element.children) do
    local picture = findShownPicture(child, image)
    if picture then
      return picture
    end
  end
end

local function testTheLoadingPictureIsAsLargeInANarrowColumn()
  local function getLoadingPictureHeight(width, height, localCount)
    setCanvasSize(width, height)
    local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, localCount)
    room.players[1]:setLoaded(false)
    local scene = openScene(room)
    local picture = findShownPicture(scene.columns[1], themes[config.theme].images.IMG_loading)
    assert(picture, "a loading player shows the loading picture")
    closeRoom(room)
    return picture.layoutRect.height
  end
  local fullHeight = getLoadingPictureHeight(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, 1)
  local phoneHeight = getLoadingPictureHeight(375, 667, 1)
  local fourPlayersHeight = getLoadingPictureHeight(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, 4)
  assert(phoneHeight == fullHeight, "a small phone's is " .. phoneHeight .. " high, not " .. fullHeight)
  assert(fourPlayersHeight == fullHeight, "a column of four's is " .. fourPlayersHeight .. " high, not " .. fullHeight)
  logger.trace("passed test testTheLoadingPictureIsAsLargeInANarrowColumn")
end

-- Gives the scene a canvas of another size, as turning a phone does
---@param scene MatchSetupScene
---@param width number
---@param height number
local function resizeCanvas(scene, width, height)
  setCanvasSize(width, height)
  scene.uiRoot.parent:setLayoutRule("sizing", Layout.fixedSize(width, height))
  scene.uiRoot:update(FRAME)
  scene:layOut()
end

local function testAnOpenPickerStaysOpenOnAResizedCanvas()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 2)
  local scene = openScene(room)
  local player = room.players[1]
  selectRow(scene.columns[1], "character")
  scene.columns[1]:openPicker(PickableMods.character)
  local characterId = visibleCharacters[#visibleCharacters]
  openFolderOf(scene.columns[1], characterId)
  resizeCanvas(scene, 390, 844)
  local tile = assert(getPicker(scene.columns[1]):getSelectedTile(), "a character is selected")
  assert(tile.modId == characterId, "the selection stays on its character")
  assert(not scene.columns[2].picker, "the other player keeps their rows")
  while scene.columns[1].picker do
    pressButton(scene, player, UIKeyPress.BACK)
  end
  assert(scene.columns[1]:getSelectedSetting() == "character", "back goes to the row the picker was opened from")
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  closeRoom(room)
  logger.trace("passed test testAnOpenPickerStaysOpenOnAResizedCanvas")
end

local function testACanvasResizedUnderAnotherSceneFitsOnReturning()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local scene = MatchSetupScene({battleRoom = room})
  local stack = NavigationStack({})
  stack:setLayoutRule("sizing", Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT))
  stack:push(scene)
  local sceneAbove = Scene({})
  sceneAbove.name = "SceneAbove"
  stack:push(sceneAbove)
  setCanvasSize(390, 844)
  stack:setLayoutRule("sizing", Layout.fixedSize(390, 844))
  stack:pop(MessageTransition(love.timer.getTime(), 1, "the match was aborted", false))
  stack:update(FRAME)
  stack:layOut()
  assertIsOnCanvas(scene.columns[1], "the column")
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  closeRoom(room)
  logger.trace("passed test testACanvasResizedUnderAnotherSceneFitsOnReturning")
end

local function testAnOpenListClosesOnAResizedCanvas()
  local room = createRoom(GameModes.IDs.ONE_PLAYER_ENDLESS, 1)
  local player = room.players[1]
  player:setEndlessStyle(GameModes.Styles.CLASSIC)
  local scene = openScene(room)
  local picker = scene.columns[1].rows.difficulty.picker
  selectRow(scene.columns[1], "difficulty")
  pressButton(scene, player, UIKeyPress.SELECT)
  assert(picker.isOpen, "the list of difficulties is open")
  resizeCanvas(scene, 390, 844)
  assert(not picker.isOpen, "the list closes with the row it belongs to")
  pressButton(scene, player, UIKeyPress.UP)
  assert(scene.columns[1]:getSelectedSetting() == "speed", "the new rows take the presses")
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  closeRoom(room)
  logger.trace("passed test testAnOpenListClosesOnAResizedCanvas")
end

local function testTheOpenInputDevicesFitAResizedCanvas()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 2)
  local scene = openScene(room)
  local overlay = scene.inputDeviceOverlay
  overlay:open()
  resizeCanvas(scene, 568, 320)
  assert(overlay:isActive() and #overlay.playerSlots == 2, "the overlay stays open with a slot for each player")
  for i, slot in ipairs(overlay.playerSlots) do
    assertIsOnCanvas(slot, "the slot of player " .. i)
    assert(slot.assignedDevice == room.players[i].inputConfiguration, "the slot shows the device of player " .. i)
  end
  overlay:close()
  selectRow(scene.columns[1], "level")
  pressButton(scene, room.players[1], UIKeyPress.UP)
  assert(scene.columns[1]:getSelectedSetting() == "panels", "the rows take the presses again")
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  closeRoom(room)
  logger.trace("passed test testTheOpenInputDevicesFitAResizedCanvas")
end

local function testAResizedCanvasMakesTheColumnsAgain()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local scene = openScene(room)
  local landscapeColumn = scene.columns[1]
  selectRow(landscapeColumn, "stage")
  resizeCanvas(scene, 390, 844)
  assert(#scene.columns == 1 and scene.columns[1] ~= landscapeColumn, "the column is made for the new size")
  assert(scene.columns[1].settingNames[scene.columns[1].menu.selectedIndex] == "stage", "the selection stays on its row")
  assertIsOnCanvas(scene.columns[1], "the new column")
  local _, columnY = scene.columns[1]:getScreenPos()
  local _, panelY = getOpponentList(scene):getScreenPos()
  assert(panelY > columnY, "a portrait canvas has the opponent under the column")
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  closeRoom(room)
  logger.trace("passed test testAResizedCanvasMakesTheColumnsAgain")
end

local function testPickingAStageShowsItOnTheRow()
  local room = createRoom(GameModes.IDs.ONE_PLAYER_VS_SELF, 1)
  local scene = openScene(room)
  local column, player = scene.columns[1], room.players[1]
  selectRow(column, "stage")
  pressButton(scene, player, UIKeyPress.SELECT)
  assert(column.picker, "a select on the row opens the picker")
  pressButton(scene, player, UIKeyPress.BACK)
  assert(not column.picker, "a back closes it")
  assert(not scene.holdToLeave.isShown, "without starting to leave")

  local stageId = visibleStages[#visibleStages]
  column:openPicker(PickableMods.stage)
  column:pick(PickableMods.stage, stageId, false)
  assert(player.settings.selectedStageId == stageId, "the stage is picked")
  assert(getSubtitle(column, "stage").text == stages[stageId].display_name, "the row names it")
  assert(not column.picker, "picking closes the picker")

  player:setStage(visibleStages[1])
  pressButton(scene, player, UIKeyPress.LEFT)
  assert(player.settings.selectedStageId == consts.RANDOM_STAGE_SPECIAL_VALUE, "random is before the first stage")
  assert(getSubtitle(column, "stage").translate, "random is named in the player's language")
  closeRoom(room)
  logger.trace("passed test testPickingAStageShowsItOnTheRow")
end

-- Runs the test with the character picker open on the first character, which brings the stage and the panels
---@param test fun(scene: MatchSetupScene, column: PlayerColumn, player: Player, character: Character)
local function withSuperSelectPicker(test)
  local room = createRoom(GameModes.IDs.ONE_PLAYER_VS_SELF, 1)
  local character = characters[visibleCharacters[1]]
  local stage, panelId = character.stage, character.panels
  character.stage, character.panels = visibleStages[#visibleStages], visiblePanels[#visiblePanels]
  local scene = openScene(room)
  local player = room.players[1]
  player:setStage(visibleStages[1])
  player:setPanels(visiblePanels[1])
  player:setCharacter(character.id)
  scene.columns[1]:openPicker(PickableMods.character)
  scene:layOut()
  test(scene, scene.columns[1], player, character)
  character.stage, character.panels = stage, panelId
  closeRoom(room)
end

local function testHoldingACharacterPicksItsStageAndPanels()
  withSuperSelectPicker(function(scene, column, player, character)
    openFolderOf(column, character.id)
    pressButton(scene, player, UIKeyPress.SELECT, consts.SUPER_SELECTION_START + consts.SUPER_SELECTION_DURATION + 0.1)
    assert(player.settings.selectedCharacterId == character.id, "the character is picked")
    assert(player.settings.selectedStageId == character.stage, "with its stage")
    assert(player.settings.panelId == character.panels, "and its panels")
    assert(not column.picker, "the picker closes")
  end)
  logger.trace("passed test testHoldingACharacterPicksItsStageAndPanels")
end

local function testAShortSelectPicksTheCharacterAlone()
  withSuperSelectPicker(function(scene, column, player, character)
    player:setCharacter(consts.RANDOM_CHARACTER_SPECIAL_VALUE)
    openFolderOf(column, character.id)
    pressButton(scene, player, UIKeyPress.SELECT, 0.2)
    assert(player.settings.selectedCharacterId == character.id, "the character is picked")
    assert(player.settings.selectedStageId == visibleStages[1], "the stage stays")
    assert(player.settings.panelId == visiblePanels[1], "the panels stay")
  end)
  logger.trace("passed test testAShortSelectPicksTheCharacterAlone")
end

local function testOnlyACharacterThatBringsSomethingOffersTheHold()
  withSuperSelectPicker(function(scene, column, _, character)
    local tile = openFolderOf(column, character.id)
    local page = getPicker(column)
    page:updateSelf()
    local prompt = assert(page.prompt, "the picker has a prompt")
    assert(tile.superSelectImage and prompt.isVisible, "a character with a stage says it can be held")
    assert(prompt.label.text == "ss_super_select_both", "and what for")
    character.stage, character.panels = nil, nil
    page.promptedTile = nil
  end)
  for _, id in ipairs(visibleCharacters) do
    if not characters[id]:canSuperSelect() then
      local room = createRoom(GameModes.IDs.ONE_PLAYER_VS_SELF, 1)
      local scene = openScene(room)
      scene.columns[1]:openPicker(PickableMods.character)
      local tile = openFolderOf(scene.columns[1], id)
      local page = getPicker(scene.columns[1])
      page:updateSelf()
      assert(not tile.superSelectImage, id .. " has nothing to hold for")
      local prompt = page.prompt
      assert(not prompt or not prompt.isVisible, "and the picker doesn't say it has")
      closeRoom(room)
      break
    end
  end
  logger.trace("passed test testOnlyACharacterThatBringsSomethingOffersTheHold")
end

local function testAPickerOpenedOnRandomOverFoldersOffersNoHold()
  withSuperSelectPicker(function(_, column, player)
    player:setCharacter(consts.RANDOM_CHARACTER_SPECIAL_VALUE)
    local top = PickableMods.getTopFolder(PickableMods.character)
    local page = ModPickerPage({
      kind = PickableMods.character, folder = {node = top.node, folders = {top}, modIds = {visibleCharacters[1]}, allIds = top.allIds},
      player = player, colorCount = 5, width = column.options.width, onPick = function() end,
      onOpenFolder = function() end, onBack = function() end
    })
    assert(page.menu.selectedIndex == 1 and not page:getSelectedTile(), "it opens on the row of random")
    local prompt = assert(page.prompt, "the picker has a prompt")
    assert(not prompt.isVisible, "random can't be held")
  end)
  logger.trace("passed test testAPickerOpenedOnRandomOverFoldersOffersNoHold")
end

local function testReadyKeepsTheOtherRowsAsTheyAre()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 2)
  local scene = openScene(room)
  local player, column = room.players[1], scene.columns[1]
  player:setLoaded(true)
  selectRow(column, "ready")
  pressButton(scene, player, UIKeyPress.SELECT)
  assert(player.settings.wantsReady, "a select on Ready readies the player")
  assert(not room.players[2].settings.wantsReady, "and nobody else")
  assert(column.rows.stage:getCurrentDrawState() == "default", "the other rows look as before")
  assert(column.rows.ready.note.text == loc("ss_waiting_for", "Player2"), "the row says who the match waits for")
  assert(column.rows.ready.readyCheck:getCurrentDrawState() == "ready", "and is checked")
  local stageId = player.settings.selectedStageId
  pressButton(scene, player, UIKeyPress.UP)
  pressButton(scene, player, UIKeyPress.RIGHT)
  column.menu:onScroll(0, 1)
  assert(player.settings.selectedStageId == stageId and column.menu.selectedIndex == #column.settingNames, "nothing else moves")

  pressButton(scene, player, UIKeyPress.BACK)
  assert(not player.settings.wantsReady, "a back takes ready back")
  assert(column.rows.ready.readyCheck:getCurrentDrawState() == "default", "and the check with it")
  assert(not scene.holdToLeave.isShown, "and doesn't start to leave")
  pressButton(scene, player, UIKeyPress.UP)
  assert(column.menu.selectedIndex == #column.settingNames - 1, "the rows can be picked from again")
  closeRoom(room)
  logger.trace("passed test testReadyKeepsTheOtherRowsAsTheyAre")
end

local function testAHeldBackLeavesAndATapDoesNot()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 2)
  local scene = openScene(room)
  local leaveCount = 0
  scene.leave = function()
    leaveCount = leaveCount + 1
  end
  for _ = 1, 5 do
    pressButton(scene, room.players[2], UIKeyPress.BACK, 0.2)
  end
  assert(leaveCount == 0, "taps don't leave")
  assert(scene.holdToLeave.isShown, "they show how to")
  pressButton(scene, room.players[2], UIKeyPress.BACK, HoldToLeave.HOLD_SECONDS + 0.3)
  assert(leaveCount == 1, "a hold leaves once, not " .. leaveCount .. " times")
  closeRoom(room)
  logger.trace("passed test testAHeldBackLeavesAndATapDoesNot")
end

local function testAnotherPlayersTapDoesNotEndAHold()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 2)
  local scene = openScene(room)
  local leaveCount = 0
  scene.leave = function()
    leaveCount = leaveCount + 1
  end
  local first = assert(room.players[1].inputConfiguration)
  first.isDown[UIKeyPress.BACK.keyName] = true
  scene:dispatchPresses(FRAME)
  first.isDown[UIKeyPress.BACK.keyName] = nil
  first.isPressed[UIKeyPress.BACK.keyName] = FRAME
  scene:updateSelf(FRAME)
  pressButton(scene, room.players[2], UIKeyPress.BACK)
  for _ = 1, math.ceil((HoldToLeave.HOLD_SECONDS + 0.3) / FRAME) do
    scene:updateSelf(FRAME)
  end
  assert(leaveCount == 1, "the first player's hold leaves")
  closeRoom(room)
  logger.trace("passed test testAnotherPlayersTapDoesNotEndAHold")
end

local function testAMatchEndsAHold()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 0, 2)
  local scene = openScene(room)
  TestInput.dispatchToScene(scene, UIKeyPress.BACK)
  assert(scene.holdToLeave.isShown, "a back starts leaving")
  scene:refresh()
  assert(not scene.holdToLeave.isShown, "the hold is gone once the players are back from a match")
  closeRoom(room)
  logger.trace("passed test testAMatchEndsAHold")
end

local function testTheHintsFollowAPlayerGettingReady()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local scene = openScene(room)
  local player = scene.columns[1].player
  assert(table.concat(scene:getHintActions(), " ") == "leave open", "a player picking settings can leave")
  player:setWantsReady(true)
  assert(table.concat(scene:getHintActions(), " ") == "unready", "a ready player can only take it back")
  closeRoom(room)
  logger.trace("passed test testTheHintsFollowAPlayerGettingReady")
end

local function testASpectatorHoldsBackToLeave()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 0, 2)
  local scene = openScene(room)
  scene:showPath({"Online"})
  assert(#scene.columns == 0 and #getOpponentList(scene).cards == 2, "a spectator sees both players and has nothing to pick")
  assert(scene:getHintActions()[1] == "leave", "the hint bar says how to leave")
  TestInput.dispatchToScene(scene, UIKeyPress.BACK)
  assert(scene.holdToLeave.isShown and scene.holdToLeave.inputSource == InputSource.anyPlayer, "a back starts leaving")
  closeRoom(room)
  logger.trace("passed test testASpectatorHoldsBackToLeave")
end

local function testAnOpponentsCardFollowsThem()
  for _, count in ipairs({1, 7}) do
    local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, count)
    local scene = openScene(room)
    local opponent, card = room.players[2], getOpponentList(scene).cards[1]
    local levelPicture = assert(card.levelPicture)
    opponent:setLevelData(LevelPresets.getModern(9))
    assert(levelPicture.image == themes[config.theme].images.IMG_levels[9], "the level the server sent is shown")
    opponent:setLevelData(LevelPresets.getClassic(3))
    assert(not levelPicture.isVisible, "classic has no level")
    assert(card.nameplate.detailLabel.text:find(loc("hard"), 1, true), "classic is shown by its difficulty")
    opponent:setCharacter(visibleCharacters[2])
    local character = characters[visibleCharacters[2]]
    local picture = character.images.icon
    if character.fullyLoaded and not card.isRow then
      picture = character:portraitImage(1)
    end
    assert(card.characterPicture:getImage() == picture, "the character is shown")
    opponent:setRating(1500)
    assert(assert(assert(card.leagueRating).caption).label.text == "1500", "the rating is shown")
    local readyMark = assert(card.readyMark)
    assert(not readyMark.check.isVisible, "they aren't ready")
    opponent:setWantsReady(true)
    assert(readyMark.check.isVisible and readyMark.label.text == loc("ready"), "they are ready")
    scene:layOut()
    closeRoom(room)
  end
  logger.trace("passed test testAnOpponentsCardFollowsThem")
end

-- A random pick stays a secret, so the mods it turned out to be are never shown before the match
local function testARandomPickStaysASecret()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local scene = openScene(room)
  local opponent, picture = room.players[2], getOpponentList(scene).cards[1].characterPicture
  opponent:setCharacter(consts.RANDOM_CHARACTER_SPECIAL_VALUE)
  opponent:setStage(consts.RANDOM_STAGE_SPECIAL_VALUE)
  local character = characters[opponent.settings.characterId]
  local wasLoaded, portrait = character.fullyLoaded, character.images.portrait
  character.fullyLoaded, character.images.portrait = true, character.images.icon
  local shown, stagePicture = picture:getImage(), picture:getStagePicture()
  local showsPortrait = picture:canShowPortrait()
  character.fullyLoaded, character.images.portrait = wasLoaded, portrait
  assert(shown == characters[consts.RANDOM_CHARACTER_SPECIAL_VALUE].images.icon and not showsPortrait, "the character shows as random")
  assert(not stagePicture, "no stage shows")
  closeRoom(room)
  logger.trace("passed test testARandomPickStaysASecret")
end

-- An element that doesn't fit its parent stops a debug build, so laying the card out is the check
local function testASlowOpponentsCardFitsANarrowPhone()
  local pingOf = GAME.netClient.pingOf
  GAME.netClient.pingOf = function()
    return {average = 1450, jitter = 5}
  end
  setCanvasSize(375, 667)
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  room.players[2]:setWinCount(128)
  local scene = openScene(room)
  assertIsOnCanvas(getOpponentList(scene).cards[1].levelPicture, "the level of a slow opponent")
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  GAME.netClient.pingOf = pingOf
  closeRoom(room)
  logger.trace("passed test testASlowOpponentsCardFitsANarrowPhone")
end

-- The name keeps a readable size beside the wins on a row, in every language
local function testARowHasRoomForTheNameBesideTheWins()
  local languageCode = Localization:getCurrentLanguageCode()
  for _, size in ipairs({{320, 568}, {375, 667}, {390, 844}}) do
    setCanvasSize(size[1], size[2])
    for _, code in ipairs(Localization:get_list_codes()) do
      GAME:setLanguage(code)
      local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 7)
      room.players[2]:setWinCount(12)
      local card = getOpponentList(openScene(room)).cards[1]
      assert(card.isRow and assert(card.winsBadge).label.text == "12", "the row shows the wins")
      assertIsReadable(card.nameplate.nameLabel, "the name in " .. code .. " at " .. size[1])
      closeRoom(room)
    end
  end
  GAME:setLanguage(languageCode)
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testARowHasRoomForTheNameBesideTheWins")
end

-- A phone's only opponent has a whole card, whose name has a line of its own, in every language
local function testAPhoneShowsALongNameOnAWholeCard()
  local languageCode = Localization:getCurrentLanguageCode()
  for _, width in ipairs({320, 360, 390}) do
    setCanvasSize(width, 844)
    for _, code in ipairs(Localization:get_list_codes()) do
      GAME:setLanguage(code)
      local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
      room.players[2].name = "ChainMaster2000"
      room.players[2]:setWinCount(128)
      room.players[2]:setWantsReady(true)
      local card = getOpponentList(openScene(room)).cards[1]
      local name = " in " .. code .. " at " .. width
      assert(not card.isRow, "the opponent has a whole card" .. name)
      local nameLabel, readyMark = card.nameplate.nameLabel, assert(card.readyMark)
      assert(nameLabel.shownFontSize >= nameLabel.fontSize - 2, "the name is shrunk to " .. nameLabel.shownFontSize .. name)
      local badge = assert(card.winsBadge)
      local badgeX, readyX = badge:getScreenPos(), readyMark:getScreenPos()
      assert(badgeX + badge.layoutRect.width <= readyX, "the wins end before the ready mark" .. name)
      assertIsOnCanvas(readyMark, "the ready mark" .. name)
      closeRoom(room)
    end
  end
  GAME:setLanguage(languageCode)
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testAPhoneShowsALongNameOnAWholeCard")
end

-- Whoever has won the most has their wins in the accent color, and nobody while it is a tie
local function testTheWinsShowWhoIsAhead()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local scene = openScene(room)
  local mine = assert(scene.columns[1].winsBadge).label
  local theirs = assert(getOpponentList(scene).cards[1].winsBadge).label
  local normal, accent = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), Theme.getTextColor(Theme.TEXT_COLOR_NAMES.ACCENT)
  assert(mine.text == "0" and mine.textColor == normal and theirs.textColor == normal, "nobody is ahead at first")
  room.players[2]:setWinCount(3)
  assert(theirs.text == "3" and theirs.textColor == accent and mine.textColor == normal, "the opponent is ahead")
  room.players[1]:setWinCount(4)
  assert(mine.text == "4" and mine.textColor == accent and theirs.textColor == normal, "the player overtakes them")
  closeRoom(room)
  logger.trace("passed test testTheWinsShowWhoIsAhead")
end

local function testTheStyleChangesTheRowsAndTheRecords()
  local room = createRoom(GameModes.IDs.ONE_PLAYER_ENDLESS, 1)
  room.players[1]:setStyle(GameModes.Styles.MODERN)
  local scene = openScene(room)
  local column = scene.columns[1]
  assert(#column.records.children == 0, "modern has no records")
  selectRow(column, "style")
  pressButton(scene, room.players[1], UIKeyPress.LEFT)
  assert(table.concat(column.settingNames, " "):find("style speed difficulty", 1, true), "classic has a speed and a difficulty")
  assert(#column.records.children == 2, "and records")
  assert(column.settingNames[column.menu.selectedIndex] == "style", "the selection stays on the style")
  pressButton(scene, room.players[1], UIKeyPress.RIGHT)
  assert(table.concat(column.settingNames, " "):find("style level", 1, true), "modern has a level")
  closeRoom(room)
  logger.trace("passed test testTheStyleChangesTheRowsAndTheRecords")
end

local function testTheRowsScrollOnlyWhereTheyDoNotFit()
  setCanvasSize(1100, 660)
  local room = createRoom(GameModes.IDs.ONE_PLAYER_ENDLESS, 1)
  local player = room.players[1]
  player:setStyle(GameModes.Styles.MODERN)
  local scene = openScene(room)
  local menu = scene.columns[1].menu
  assert(not menu.layoutRules.clip, "the rows of modern fit")
  player:setStyle(GameModes.Styles.CLASSIC)
  scene:layOut()
  assert(menu.layoutRules.clip, "the rows of classic scroll")
  player:setStyle(GameModes.Styles.MODERN)
  scene:layOut()
  assert(not menu.layoutRules.clip, "the rows of modern fit again")
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  closeRoom(room)
  logger.trace("passed test testTheRowsScrollOnlyWhereTheyDoNotFit")
end

local function testTheDifficultyIsPickedFromItsList()
  local room = createRoom(GameModes.IDs.ONE_PLAYER_ENDLESS, 1)
  local player = room.players[1]
  player:setEndlessStyle(GameModes.Styles.CLASSIC)
  local scene = openScene(room)
  local column = scene.columns[1]
  local picker = column.rows.difficulty.picker
  selectRow(column, "difficulty")
  pressButton(scene, player, UIKeyPress.SELECT)
  assert(picker.isOpen, "a select opens the list of difficulties")
  pressButton(scene, player, UIKeyPress.BACK, HoldToLeave.HOLD_SECONDS)
  assert(not picker.isOpen and not scene.holdToLeave.inputSource, "back closes the list and doesn't start leaving")
  local difficulty = player.settings.difficulty
  pressButton(scene, player, UIKeyPress.RIGHT)
  assert(player.settings.difficulty == difficulty + 1 and picker.value == difficulty + 1, "right steps to the next difficulty")
  closeRoom(room)
  logger.trace("passed test testTheDifficultyIsPickedFromItsList")
end

local function testTheRankedRowSaysWhyTheMatchIsCasual()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local scene = openScene(room)
  local subtitle = getSubtitle(scene.columns[1], "ranked")
  room.players[1]:setWantsRanked(true)
  room:updateRankedStatus(false, "Levels don't match\nTouch input is not allowed")
  assert(subtitle.text == loc("ss_casual") .. ": Levels don't match (+1)", "the row says " .. subtitle.text)
  local longReason = "Neither player has finished enough placement matches against already ranked players"
  room:updateRankedStatus(false, longReason .. "\nLevels don't match")
  assert(subtitle.text == loc("ss_casual") .. ": Levels don't match (+1)", "the row says a reason that fits, not " .. subtitle.text)
  room:updateRankedStatus(false, longReason)
  assert(subtitle.text == loc("ss_casual"), "the row leaves a long reason to the panel, but says " .. subtitle.text)
  room.players[1]:setWantsRanked(false)
  assert(subtitle.text == loc("ss_casual"), "a player who wants a casual match needs no reason, but the row says " .. subtitle.text)
  room.players[1]:setWantsRanked(true)
  room:updateRankedStatus(true, "")
  assert(subtitle.text == loc("ss_ranked"), "the row of a ranked match says " .. subtitle.text)
  closeRoom(room)
  logger.trace("passed test testTheRankedRowSaysWhyTheMatchIsCasual")
end

local function testAPhoneShowsTheWholeReasonForACasualMatch()
  setCanvasSize(390, 844)
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local scene = openScene(room)
  local list = getOpponentList(scene)
  local note = assert(list.rankedNote)
  assert(not note.isVisible and not list.cards[1].isRow, "a whole card fits without a reason to show")
  room:updateRankedStatus(false, "Neither player has finished enough placement matches against already ranked players")
  scene:layOut()
  assert(note.isVisible and list.cards[1].isRow, "the reason shows under a row, as it doesn't fit under a whole card")
  local bottom = note.layoutRect.y + note.layoutRect.height
  assert(bottom <= list.layoutRect.height, "the reason ends at " .. bottom .. " in a list " .. list.layoutRect.height .. " high")
  room:updateRankedStatus(true, "")
  assert(not note.isVisible and not list.cards[1].isRow, "the player's own row says a match is ranked")
  closeRoom(room)
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testAPhoneShowsTheWholeReasonForACasualMatch")
end

local function testASpectatorReadsWhetherTheMatchIsRanked()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 0, 2)
  room:updateRankedStatus(true, "")
  local note = assert(getOpponentList(openScene(room)).rankedNote)
  assert(note.isVisible and note.label.text == loc("ss_ranked"), "the note says " .. note.label.text)
  closeRoom(room)
  logger.trace("passed test testASpectatorReadsWhetherTheMatchIsRanked")
end

local function testTheNoteSaysOnlyWhatTheRankedRowCannot()
  local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
  local note = assert(getOpponentList(openScene(room)).rankedNote)
  room.players[1]:setWantsRanked(true)
  room:updateRankedStatus(false, "Levels don't match")
  assert(not note.isVisible, "the player's own row says the only reason")
  local longReason = "Neither player has finished enough placement matches against already ranked players"
  room:updateRankedStatus(false, longReason)
  assert(note.isVisible and note.label.text == loc("ss_casual") .. ": " .. longReason, "the note says " .. note.label.text)
  room:updateRankedStatus(false, "Levels don't match\nPlayers' ratings are too far apart")
  local expected = loc("ss_casual") .. "\n• Levels don't match\n• Players' ratings are too far apart"
  assert(note.isVisible and note.label.text == expected, "each reason has a bullet, but the note says " .. note.label.text)
  local caveat = "Note: Rating adjustments for these matches will be processed when the newcomer finishes placement."
  room:updateRankedStatus(true, caveat)
  assert(note.isVisible and note.label.text == loc("ss_ranked") .. ": " .. caveat, "the note says " .. note.label.text)
  closeRoom(room)
  logger.trace("passed test testTheNoteSaysOnlyWhatTheRankedRowCannot")
end

local function testAClosedRoomLetsGoOfItsRankedRow()
  local function openAndCloseRoom()
    local room = createRoom(GameModes.IDs.TWO_PLAYER_VS, 1, 1)
    openScene(room)
    closeRoom(room)
    return room.players[1]
  end
  local player = openAndCloseRoom()
  collectgarbage("collect")
  collectgarbage("collect")
  local followerCount = 0
  for _ in pairs(player.signalSubscriptions.wantsRankedChanged) do
    followerCount = followerCount + 1
  end
  assert(followerCount == 0, followerCount .. " elements still follow the player's ranked setting")
  logger.trace("passed test testAClosedRoomLetsGoOfItsRankedRow")
end

local function testALongNameFitsItsTile()
  setCanvasSize(390, 844)
  local room = createRoom(GameModes.IDs.ONE_PLAYER_VS_SELF, 1)
  local scene = openScene(room)
  local column = scene.columns[1]
  for _, kind in ipairs({PickableMods.character, PickableMods.stage, PickableMods.panels}) do
    local id = kind.getVisibleIds()[1]
    local mod = kind.getMods()[id]
    local name = mod.display_name
    mod.display_name = ("A name with far more words than its tile has room for "):rep(3)
    column:openPicker(kind)
    openFolderOf(column, id)
    scene:layOut()
    column:showPicker(nil)
    mod.display_name = name
  end
  closeRoom(room)
  setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testALongNameFitsItsTile")
end

local function testChallengeShowsTheChallenger()
  local room = ChallengeMode.create(1, ChallengeModeSave("matchSetupSceneTests"))
  local scene = openScene(room)
  assert(#scene.columns == 1 and #getOpponentList(scene).cards == 1, "the player has a column and the challenger a card")
  assert(getOpponentList(scene).cards[1].nameplate.detailLabel.text == room:getOpponentText(), "the card says the stage")
  assert(not scene.columns[1].rows.level, "the difficulty sets the level")
  local function assertShowsStagesLevel(index)
    local picture = scene.columns[1].roomLevelArea.children[1]
    assert(picture.image == themes[config.theme].images.IMG_levels[room.stages[index].playerLevel], "the level of stage " .. index .. " shows")
  end
  assertShowsStagesLevel(1)
  room.run.stageIndex = #room.stages
  room:setStage(#room.stages)
  scene:refresh()
  assertShowsStagesLevel(#room.stages)
  assert(getOpponentList(scene).cards[1].nameplate.detailLabel.text == room:getOpponentText(), "the card says the next stage")
  room:shutdown()
  logger.trace("passed test testChallengeShowsTheChallenger")
end

---@param endlessLevel integer? nil for Classic
local function testChallengeLeavesTheEndlessSettingsAlone(endlessLevel)
  TestEndlessSettings.with(endlessLevel, function()
    local style = GAME.localPlayer.settings.style
    local room = ChallengeMode.create(6, ChallengeModeSave("matchSetupSceneTests"))
    openScene(room)
    TestEndlessSettings.assertSaved(endlessLevel, "in the setup of a challenge")
    assert(GAME.localPlayer.settings.level == 5 and GAME.localPlayer.settings.style == style,
           "the player keeps their own level and style")
    room:shutdown()
  end)
  logger.trace("passed test testChallengeLeavesTheEndlessSettingsAlone")
end

-- Opens the setup of the mode for the game's local player, whose settings are saved, and leaves the mode after the test
---@param modeId string
---@param test fun(column: PlayerColumn)?
local function openModeOfSavedPlayer(modeId, test)
  local room = assert(BattleRoom.createLocalFromGameMode(GameModes.getPreset(modeId)))
  local scene = openScene(room)
  if test then
    test(scene.columns[1])
  end
  room:shutdown()
end

local function testTheStylePickedForEndlessIsKept()
  TestEndlessSettings.with(nil, function()
    openModeOfSavedPlayer(GameModes.IDs.ONE_PLAYER_VS_SELF)
    TestEndlessSettings.assertSaved(nil, "after Vs Yourself, which is played modern")
    openModeOfSavedPlayer(GameModes.IDs.ONE_PLAYER_ENDLESS, function(column)
      assert(column.rows.difficulty, "Endless opens in the classic style picked in it")
      column.rows.style.buttonGroup.buttons[2]:onClick()
      TestEndlessSettings.assertSaved(5, "once Modern is picked")
    end)
    openModeOfSavedPlayer(GameModes.IDs.ONE_PLAYER_TIME_ATTACK, function(column)
      assert(column.rows.level, "Time Attack opens in the style picked in Endless")
      column.rows.style.buttonGroup.buttons[1]:onClick()
      TestEndlessSettings.assertSaved(nil, "once Classic is picked")
    end)
  end)
  logger.trace("passed test testTheStylePickedForEndlessIsKept")
end

testEveryModeFitsTheCanvas()
testTheFreeForAllRoomFitsTheCanvas()
testTheInputDevicesOfTwoPlayersFitAPhone()
testLongStatsCanBeRead()
testAPlayerInPlacementShowsTheirProgress()
testTheRatingIsOnTheLeaguePictureAtEverySize()
testAnOfflineRoomShowsNoRating()
testOpponentsAreWholeCardsWhileTheyFit()
testNothingMovesWhenAnOpponentGetsReady()
testTheHeadersOfTwoPlayersFitInEveryLanguage()
testThePanelsShowEveryColorOfTheLevel()
testFourLocalPlayersFitALandscapeCanvas()
testTheLoadingPictureIsAsLargeInANarrowColumn()
testAResizedCanvasMakesTheColumnsAgain()
testAnOpenPickerStaysOpenOnAResizedCanvas()
testACanvasResizedUnderAnotherSceneFitsOnReturning()
testAnOpenListClosesOnAResizedCanvas()
testTheOpenInputDevicesFitAResizedCanvas()
testPickingAStageShowsItOnTheRow()
testHoldingACharacterPicksItsStageAndPanels()
testAShortSelectPicksTheCharacterAlone()
testOnlyACharacterThatBringsSomethingOffersTheHold()
testAPickerOpenedOnRandomOverFoldersOffersNoHold()
testReadyKeepsTheOtherRowsAsTheyAre()
testAHeldBackLeavesAndATapDoesNot()
testAnotherPlayersTapDoesNotEndAHold()
testAMatchEndsAHold()
testTheHintsFollowAPlayerGettingReady()
testASpectatorHoldsBackToLeave()
testAnOpponentsCardFollowsThem()
testARandomPickStaysASecret()
testASlowOpponentsCardFitsANarrowPhone()
testARowHasRoomForTheNameBesideTheWins()
testAPhoneShowsALongNameOnAWholeCard()
testTheWinsShowWhoIsAhead()
testTheStyleChangesTheRowsAndTheRecords()
testTheRowsScrollOnlyWhereTheyDoNotFit()
testTheDifficultyIsPickedFromItsList()
testTheRankedRowSaysWhyTheMatchIsCasual()
testAPhoneShowsTheWholeReasonForACasualMatch()
testASpectatorReadsWhetherTheMatchIsRanked()
testTheNoteSaysOnlyWhatTheRankedRowCannot()
testAClosedRoomLetsGoOfItsRankedRow()
testALongNameFitsItsTile()
testChallengeShowsTheChallenger()
testChallengeLeavesTheEndlessSettingsAlone(nil)
testChallengeLeavesTheEndlessSettingsAlone(5)
testTheStylePickedForEndlessIsKept()
