---@diagnostic disable: invisible, inject-field
local BattleRoom = require("client.src.BattleRoom")
local ClientProtocol = require("common.network.ClientProtocol")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local Boosts = require("server.Boosts")
local LeagueHealthLevelRule = require("server.LeagueHealthLevelRule")
local logger = require("common.lib.logger")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local MatchDrawingTestingUtils = require("client.tests.MatchDrawingTestingUtils")
local MatchSetupScene = require("client.src.scenes.MatchSetupScene")
local MockPersistence = require("server.tests.MockPersistence")
local NetworkProtocol = require("common.network.NetworkProtocol")
local SceneRecorder = require("client.tests.SceneRecorder")
local ServerMessages = require("client.src.network.ServerMessages")
local PickableMods = require("client.src.scenes.characterSelect.PickableMods")
local ServerTesting = require("server.tests.ServerTesting")
local Signal = require("common.lib.signal")
local SoundController = require("client.src.music.SoundController")
local tableUtils = require("common.lib.tableUtils")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local UIKeyPress = require("client.src.input.UIKeyPress")

local assertEqual = TestUtils.assertEqual

-- A server with a free for all room Alice waits in, and Bob's client that hears from it without a connection between them
---@class RoomTest
---@field server Server
---@field serverRoom Room
---@field boosts Boosts the server room's
---@field alice ServerPlayer
---@field bob ServerPlayer the player on this client
---@field room BattleRoom nil until Bob joined
---@field scene MatchSetupScene? nil until Bob joined
---@field navigationStack NavigationStack
---@field leaveCount integer how often the client told the server that it leaves

---@param test RoomTest
local function deliverToServer(test, message)
  ServerTesting.receiveMessage(test.bob, message.messageText)
end

---@param test RoomTest
---@return table netClient
local function createNetClient(test)
  local netClient = {}
  Signal.turnIntoEmitter(netClient)
  netClient:createSignal("clientDisconnected")
  function netClient:pingOf() end
  function netClient:sendInput(input)
    assert(test.serverRoom.game):receiveInput(test.bob, input)
  end
  function netClient:sendMatchResult(matchNumber, places, performances, gameOverClock)
    deliverToServer(test, ClientProtocol.sendMatchResult(test.room.roomNumber, matchNumber, places, performances, gameOverClock))
  end
  function netClient:leaveRoom()
    test.leaveCount = test.leaveCount + 1
  end
  function netClient:isConnected()
    return true
  end
  local function sendSettings(player)
    deliverToServer(test, ClientProtocol.sendPlayerSettings(ServerMessages.toServerMenuState(player)))
  end
  function netClient:registerPlayerUpdates()
    for _, signalName in ipairs({"characterIdChanged", "wantsReadyChanged"}) do
      GAME.localPlayer:connectSignal(signalName, GAME.localPlayer, sendSettings)
    end
  end
  function netClient:unregisterPlayerUpdates()
    for _, signalName in ipairs({"characterIdChanged", "wantsReadyChanged"}) do
      GAME.localPlayer:disconnectSignal(signalName, GAME.localPlayer, sendSettings)
    end
  end
  return netClient
end

-- Hands the client what the server sent Bob
---@param test RoomTest
local function deliverToClient(test)
  repeat
    local messages, inputs = ServerTesting.takeSentMessages(test.bob)
    for _, messageText in ipairs(messages) do
      local message = ServerMessages.sanitizeMessage(messageText)
      if message.roomUpdate and test.room then
        assert(test.room.serverHost):receiveUpdate(message.roomUpdate)
      elseif message.roomUpdate then
        test.room = BattleRoom.createFromServerMessage(message.roomUpdate)
        GAME.netClient.room = test.room
        test.scene = MatchSetupScene({battleRoom = test.room})
        test.navigationStack:push(test.scene)
      elseif message.matchLoad then
        test.room:loadMatch(message.matchLoad.matchNumber, message.matchLoad.replay, message.matchLoad.hasBegun)
        deliverToServer(test, ClientProtocol.sendMatchLoaded(test.room.roomNumber, message.matchLoad.matchNumber))
      elseif message.matchBegin then
        assert(assert(test.room.match).serverConnection):begin()
      end
    end
    for _, input in ipairs(inputs) do
      local _, body = NetworkProtocol.getMessageFromString(input, true)
      local match = test.room.match
      if match then
        assert(match.serverConnection):receiveInputBundle(assert(body))
      end
    end
  until #messages == 0
end

---@param test RoomTest
---@param seconds number
local function advance(test, seconds)
  test.server.now = test.server.now + seconds
  test.server:update()
  deliverToClient(test)
  SceneRecorder.settle()
end

---@param testFunction fun(test: RoomTest)
local function runInRoom(testFunction)
  SceneRecorder.runOnStack(MainMenuScene(), function(_, stack)
    local test = {leaveCount = 0, navigationStack = stack}
    local server = ServerTesting.getTestServer()
    server.now = 1000
    server.clock = function() return server.now end
    local serverRoom = server:openFreeForAllRoom()
    test.server = server
    test.serverRoom = serverRoom
    test.boosts = Boosts(MockPersistence)
    serverRoom.levelRule = LeagueHealthLevelRule(nil, test.boosts)
    test.bob = ServerTesting.login(server, ServerTesting.players[1])
    test.alice = ServerTesting.login(server, ServerTesting.players[2])
    ServerTesting.clearOutgoingMessages({test.bob, test.alice})
    local publicId, name = GAME.localPlayer.publicId, GAME.localPlayer.name
    GAME.localPlayer.publicId, GAME.localPlayer.name = test.bob.publicPlayerID, test.bob.name
    local netClient = GAME.netClient
    GAME.netClient = createNetClient(test)
    local wantsReady = GAME.localPlayer.settings.wantsReady
    GAME.localPlayer.settings.wantsReady = false
    GAME.localPlayer:unrestrictInputs()
    GAME.localPlayer.lastUsedInputConfiguration = nil

    testFunction(test)

    test.room:shutdown()
    GAME.localPlayer.settings.wantsReady = wantsReady
    GAME.netClient = netClient
    GAME.localPlayer.publicId, GAME.localPlayer.name = publicId, name
  end)
end

---@param test RoomTest
---@param player ServerPlayer
local function openRoom(test, player)
  ServerTesting.receiveMessage(player, ClientProtocol.requestSpectate(player.name, test.serverRoom.roomNumber).messageText)
  advance(test, 0.1)
end

-- Has the player open the room and press Ready, Bob after claiming a device
---@param test RoomTest
---@param player ServerPlayer
local function join(test, player)
  openRoom(test, player)
  if player == test.bob then
    GAME.localPlayer:restrictInputs(GAME.input.inputConfigurations[1])
    GAME.localPlayer:setWantsReady(false)
    GAME.localPlayer:setWantsReady(true)
  else
    ServerTesting.receiveMessage(player, ClientProtocol.sendPlayerSettings({wants_ready = true}).messageText)
  end
  advance(test, 0.1)
end

---@param test RoomTest
---@param player ServerPlayer
local function leave(test, player)
  test.server:removePlayerFromRoom(player, test.serverRoom)
end

---@param test RoomTest
local function sendAlicesLoaded(test)
  local message = ClientProtocol.sendMatchLoaded(test.room.roomNumber, test.serverRoom.matchCount)
  ServerTesting.receiveMessage(test.alice, message.messageText)
  advance(test, 0.1)
end

local function testTheRoomShowsWhoIsInItAndWhatItWaitsFor()
  runInRoom(function(test)
    join(test, test.bob)
    local scene = assert(test.scene)
    local panel = assert(scene.nextMatchPanel)
    assertEqual(#scene.columns, 1, "Columns for Bob")
    assertEqual(scene.columns[1].player, GAME.localPlayer, "The player of the column")
    assertEqual(panel.opponentList, nil, "The list of the others when alone")
    assertEqual(assert(panel.heading).label.shownText, loc("ffa_waiting_for_players"), "Status when alone")
    join(test, test.alice)
    assertEqual(#assert(panel.opponentList).cards, 1, "Others shown after Alice joined")
    assertEqual(assert(panel.opponentList).cards[1].player.name, "Alice", "The other player shown")
    assert(assert(test.room.serverHost).nextMatchTime, "the next match has no time although two players are in the room")
    assertEqual(assert(panel.heading).label.shownText, loc("ffa_next_match", 15), "Status once Alice joined")
    leave(test, test.alice)
    advance(test, 0.1)
    assertEqual(panel.opponentList, nil, "The list of the others after Alice left")
  end)
  logger.trace("passed test testTheRoomShowsWhoIsInItAndWhatItWaitsFor")
end

-- The match loads with Bob's stack local, begins once everyone loaded it, and is over when Alice gives up, after which the
-- next one takes its place
local function testMatchesFollowEachOther()
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    local match = assert(test.room.match, "the first match didn't load")
    assert(match:isWaitingToBegin(), "the first match began before Alice loaded it")
    assert(match.stacks[1].is_local and not match.stacks[2].is_local, "Bob's stack isn't the only local one")
    assert(not match:isOnlyWatched(), "Bob plays in the match")
    sendAlicesLoaded(test)
    assert(not match:isWaitingToBegin(), "the match didn't begin although everyone loaded it")

    for _ = 1, 30 do
      match:run()
      assert(test.serverRoom.game):receiveInput(test.alice, KeyDataEncoding.idle)
      advance(test, 1 / 60)
    end
    assertEqual(match.stacks[1].engine.clock, 30, "Frames Bob played")

    leave(test, test.alice)
    for _ = 1, 30 do
      match:run()
      advance(test, 1 / 60)
    end
    assert(match.ended, "the match isn't over although Alice gave up")
    assertEqual(assert(match:getWinningTeam())[1], match.stacks[1].player, "The winner")
    advance(test, 0.1)
    assertEqual(test.room.players[1]:getWinCountForDisplay(), 1, "Bob's wins")

    join(test, test.alice)
    advance(test, 15.1)
    assert(test.room.match and test.room.match ~= match, "the second match didn't load")
    assertEqual(#test.navigationStack.scenes, 3, "Scenes on the stack with the second match shown")
  end)
  logger.trace("passed test testMatchesFollowEachOther")
end

local function testTheMatchKnowsEveryonesBoost()
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    local boost = test.boosts:getBoost(test.alice.publicPlayerID)
    boost.healthMultiplier, boost.attackMultiplier = 1.5, 1.21
    advance(test, 15.1)
    boost.healthMultiplier, boost.attackMultiplier = 1, 1
    local match = assert(test.room.match)
    local bobs, alices = assert(match.players[1].boost), assert(match.players[2].boost)
    assertEqual(bobs.healthMultiplier, 1, "Bob's health")
    assertEqual(alices.healthMultiplier, 1.5, "Alice's health")
    assertEqual(alices.attackMultiplier, 1.21, "Alice's attacks")
    local boostInReplay = assert(match.stacks[2]:toReplayMetadata(2).boost)
    assertEqual(boostInReplay.healthMultiplier, 1.5, "Alice's health in the client's replay")
  end)
  logger.trace("passed test testTheMatchKnowsEveryonesBoost")
end

-- Alice gives up and joins again, so another match follows 15 seconds later. Until then the room shows the results.
---@param test RoomTest
local function endMatchByAliceGivingUp(test)
  local match = assert(test.room.match)
  leave(test, test.alice)
  join(test, test.alice)
  for _ = 1, 30 do
    match:run()
    advance(test, 1 / 60)
  end
  assert(match.ended, "the match isn't over although Alice gave up")
end

local function testTheResultsAreShownBetweenMatches()
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    sendAlicesLoaded(test)
    local panel = assert(assert(test.scene).nextMatchPanel)
    assertEqual(panel.resultsTable, nil, "The results before any match ended")
    endMatchByAliceGivingUp(test)
    advance(test, 0.1)

    assertEqual(panel.opponentList, nil, "The list of the others between the matches")
    local resultsTable = assert(panel.resultsTable, "no results are shown between the matches")
    assertEqual(resultsTable.titleLabel.shownText, assert(test.room.serverHost):getStatus(), "The title of the results")
    local results = resultsTable.results.players
    assertEqual(#results, 2, "Players in the results")
    assertEqual(results[1].name, "Bob", "The first")
    assertEqual(results[1].isOwn, true, "Bob's result is this client's")
    assertEqual(results[1].place, 1, "Bob's place")
    assertEqual(results[2].place, 2, "Alice's place")
    local change = assert(resultsTable.rows[1].nextHealth)
    assertEqual(change.percent, 0, "Change of Bob's health, as he pressed nothing")

    local boost = test.boosts:getBoost(test.bob.publicPlayerID)
    boost.healthMultiplier = 1.1
    test.serverRoom:broadcastUpdate()
    deliverToClient(test)
    boost.healthMultiplier = 1
    assertEqual(change.percent, 10, "Change of Bob's health once the server told it")

    advance(test, 14)
    assertEqual(test.room.match, nil, "The match after 14 seconds")
    advance(test, 1.1)
    assert(test.room.match, "the next match didn't load after 15 seconds")
  end)
  logger.trace("passed test testTheResultsAreShownBetweenMatches")
end

-- Bob presses nothing, so the end of the match stays on his screen until the next one loads
local function testTheEndOfAMatchIsShownUntilTheNextOne()
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    sendAlicesLoaded(test)
    endMatchByAliceGivingUp(test)
    advance(test, 0.1)
    local scene = assert(test.room.matchScene)
    scene.gameOverStartTime = scene.gameOverStartTime - 14
    scene:update(1 / 60)
    SceneRecorder.settle()
    assertEqual(test.navigationStack:getActiveScene(), scene, "The scene 14 seconds after the end")

    local box = MatchDrawingTestingUtils.findElements(scene.match.view.rootElement, "MatchResultBox")[1]
    local host = assert(test.room.serverHost)
    host.nextMatchTime = love.timer.getTime() + 4.5
    box:updateSelf()
    assertEqual(box.roomStatusLabel.shownText, loc("ffa_next_match", 5), "The status under the result")

    advance(test, 15.1)
    assert(test.room.matchScene ~= scene, "the next match didn't load")
    assertEqual(test.navigationStack:getActiveScene(), test.room.matchScene, "The scene once the next match loaded")
  end)
  logger.trace("passed test testTheEndOfAMatchIsShownUntilTheNextOne")
end

local function testTheServerSaysIfPlayersCanTaunt()
  for _, hasTaunts in ipairs({false, true}) do
    runInRoom(function(test)
      assertEqual(test.serverRoom.hasTaunts, false, "Taunts in the free for all room")
      test.serverRoom.hasTaunts = hasTaunts
      join(test, test.bob)
      join(test, test.alice)
      advance(test, 15.1)
      for i, stack in ipairs(assert(test.room.match).stacks) do
        assertEqual(stack.hasTaunts, hasTaunts, "Taunts of stack " .. i)
      end
      sendAlicesLoaded(test)
      ServerTesting.receiveMessage(test.alice, ClientProtocol.sendTaunt("up", 1).messageText)
      test.server:update()
      local messages = ServerTesting.takeSentMessages(test.bob)
      local heardTaunt = tableUtils.trueForAny(messages, function(message) return message.type == "taunt" end)
      assertEqual(heardTaunt, hasTaunts, "Alice's taunt reaches Bob")
    end)
  end
  logger.trace("passed test testTheServerSaysIfPlayersCanTaunt")
end

-- Bob's inputs reach the server last, so his match is decided by a bundle and not by a frame it runs
local function testAMatchDecidedByTheLastBundleIsReported()
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    sendAlicesLoaded(test)
    local lateInputs = {}
    local netClient = GAME.netClient
    local sendInput = netClient.sendInput
    netClient.sendInput = function(_, input)
      lateInputs[#lateInputs + 1] = input
    end
    leave(test, test.alice)
    local match = assert(test.room.match)
    for _ = 1, 30 do
      match:run()
      advance(test, 1 / 60)
    end
    assert(not match.ended, "the match is over although Bob's inputs aren't final")

    netClient.sendInput = sendInput
    for _, input in ipairs(lateInputs) do
      netClient:sendInput(input)
    end
    advance(test, 1 / 60)
    match:run()
    assert(match.ended, "the end of the match wasn't handled")
    advance(test, 0.1)
    assertEqual(test.room.players[1]:getWinCountForDisplay(), 1, "Bob's wins")
  end)
  logger.trace("passed test testAMatchDecidedByTheLastBundleIsReported")
end

-- Bob gave up by leaving, so after joining again he only watches the match he was in, to its end
local function testAPlayerWhoLeftWatchesTheirMatchAfterJoiningAgain()
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    sendAlicesLoaded(test)
    leave(test, test.bob)
    join(test, test.bob)

    local match = assert(test.room.match)
    assert(match:isOnlyWatched(), "Bob plays again although he gave up")
    for _ = 1, 30 do
      assert(test.serverRoom.game):receiveInput(test.alice, KeyDataEncoding.idle)
      advance(test, 1 / 60)
      match:run()
    end
    assert(match.ended, "the match isn't over although Bob gave up")
    assertEqual(assert(match:getWinningTeam())[1], match.stacks[2].player, "The winner")
  end)
  logger.trace("passed test testAPlayerWhoLeftWatchesTheirMatchAfterJoiningAgain")
end

-- Alice still loads the match when Bob leaves and comes back, which gives him no controls as he gave up already
local function testAPlayerWhoLeftWhileLoadingOnlyWatches()
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    advance(test, 0.1)
    leave(test, test.bob)
    join(test, test.bob)
    local match = assert(test.room.match)
    assert(match:isWaitingToBegin() and match:isOnlyWatched(), "Bob plays although he gave up")

    sendAlicesLoaded(test)
    for _ = 1, 30 do
      assert(test.serverRoom.game):receiveInput(test.alice, KeyDataEncoding.idle)
      advance(test, 1 / 60)
      match:run()
    end
    assert(match.ended, "the match isn't over although Bob gave up")
  end)
  logger.trace("passed test testAPlayerWhoLeftWhileLoadingOnlyWatches")
end

-- Returns the ids of two characters that are no bundles
---@return string
---@return string
local function findTwoCharacterIds()
  local ids = {}
  for id, character in pairs(characters) do
    if not character:isBundle() then
      ids[#ids + 1] = id
    end
  end
  return assert(ids[1]), assert(ids[2])
end

local function testCharactersArePickedAgainAfterAMatch()
  local settings = GAME.localPlayer.settings
  local selectedId, currentId = settings.selectedCharacterId, settings.characterId
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    sendAlicesLoaded(test)
    local match = assert(test.room.match)
    settings.characterId, settings.selectedCharacterId = findTwoCharacterIds()
    settings.lockCharacterAndStage = nil
    leave(test, test.alice)
    for _ = 1, 30 do
      match:run()
      advance(test, 1 / 60)
    end
    assert(match.ended, "the match isn't over although Alice gave up")
    join(test, test.alice)

    assertEqual(test.bob.character, settings.selectedCharacterId, "Bob's character on the server")
    assertEqual(test.room.players[1].settings.characterId, settings.selectedCharacterId, "Bob's character in the room")
  end)
  settings.selectedCharacterId, settings.characterId = selectedId, currentId
  logger.trace("passed test testCharactersArePickedAgainAfterAMatch")
end

-- Closing the scene that catches up with a match, which is silent, turns the sound on again
local function testTheSoundComesBackWhenCatchingUpIsCutShort()
  local masterVolume = config.master_volume
  config.master_volume = 1
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    sendAlicesLoaded(test)
    leave(test, test.bob)
    join(test, test.bob)
    test.navigationStack:getActiveScene():update(0)
    assert(GAME.muteSound, "catching up is silent")
    test.room:leave()
    SceneRecorder.settle()
    assert(not GAME.muteSound, "the sound is still off after leaving")
  end)
  SoundController:setMasterVolume(masterVolume)
  logger.trace("passed test testTheSoundComesBackWhenCatchingUpIsCutShort")
end

-- Bob picks another character while his picker is open and someone joins, which the server tells everyone and nothing undoes
local function testAPickBetweenMatchesReachesEveryone()
  local settings = GAME.localPlayer.settings
  local selectedId, currentId = settings.selectedCharacterId, settings.characterId
  runInRoom(function(test)
    join(test, test.bob)
    local scene = assert(test.scene)
    local column = scene.columns[1]
    column:openPicker(PickableMods.character)
    local firstId, secondId = findTwoCharacterIds()
    local pickedId = firstId
    if settings.characterId == firstId then
      pickedId = secondId
    end
    join(test, test.alice)
    assertEqual(scene.columns[1], column, "Bob's column after Alice joined")
    assert(column.picker, "the picker closed when Alice joined")

    ServerTesting.clearOutgoingMessages({test.alice})
    GAME.localPlayer:setCharacter(pickedId)
    advance(test, 0.1)
    local messages = ServerTesting.takeSentMessages(test.alice)
    assertEqual(#messages, 1, "Messages to Alice about the pick")
    assertEqual(settings.characterId, pickedId, "Bob's character once the server told it")

    advance(test, 15.1)
    assertEqual(assert(test.room.match).stacks[1].player.settings.characterId, pickedId, "Bob's character in the match")
  end)
  GAME.localPlayer:setCharacter(selectedId)
  settings.characterId = currentId
  logger.trace("passed test testAPickBetweenMatchesReachesEveryone")
end

-- Bob is asked for a device first. No match starts while he looks at the room, and the next one starts once he is ready.
local function testReadyJoinsTheMatches()
  runInRoom(function(test)
    join(test, test.alice)
    openRoom(test, test.bob)
    local scene = assert(test.scene)
    scene:update(0)
    assert(scene.inputDeviceOverlay:isActive(), "Bob isn't asked for a device")
    advance(test, 15.1)
    assertEqual(test.serverRoom.game, nil, "The match while Bob isn't ready")
    assertEqual(#assert(assert(scene.nextMatchPanel).opponentList).cards, 1, "Others shown before Bob is ready")

    GAME.localPlayer:restrictInputs(GAME.input.inputConfigurations[1])
    scene.columns[1]:toggleReady()
    advance(test, 0.1)
    assert(not scene.columns[1]:isLocked() and scene.columns[1].rows.character.isEnabled, "Bob can't change his character once ready")
    advance(test, 15.1)
    assert(test.room.match, "no match started although Bob is ready")
  end)
  logger.trace("passed test testReadyJoinsTheMatches")
end

-- Bob stays ready from match to match, also while he changes his settings, until he presses Ready again
local function testReadyLastsUntilItIsPressedAgain()
  local settings = GAME.localPlayer.settings
  local selectedId, currentId = settings.selectedCharacterId, settings.characterId
  local firstId, secondId = findTwoCharacterIds()
  runInRoom(function(test)
    openRoom(test, test.bob)
    GAME.localPlayer:restrictInputs(GAME.input.inputConfigurations[1])
    GAME.localPlayer:setCharacter(firstId)
    local column = assert(test.scene).columns[1]
    column:toggleReady()
    join(test, test.alice)
    advance(test, 15.1)
    sendAlicesLoaded(test)
    endMatchByAliceGivingUp(test)
    assertEqual(test.bob.wantsReady, true, "Bob is ready after the match")

    GAME.localPlayer:setCharacter(secondId)
    advance(test, 0.1)
    assertEqual(test.bob.wantsReady, true, "Bob is ready after he changed his character")
    assertEqual(test.bob.character, secondId, "Bob's character on the server")

    column:toggleReady()
    advance(test, 15.1)
    assertEqual(test.bob.wantsReady, false, "Bob is ready after he pressed Ready again")
    assertEqual(test.serverRoom.game, nil, "The match without Bob")
  end)
  GAME.localPlayer:setCharacter(selectedId)
  settings.characterId = currentId
  logger.trace("passed test testReadyLastsUntilItIsPressedAgain")
end

local function testLeavingClosesTheMatchAndTheRoom()
  runInRoom(function(test)
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    test.room:leave()
    SceneRecorder.settle()
    assertEqual(test.leaveCount, 1, "Times the server was told")
    assert(not test.navigationStack:isTopScene(MatchSetupScene), "the room is still shown")
    assertEqual(#test.navigationStack.scenes, 1, "Scenes left on the stack")
  end)
  logger.trace("passed test testLeavingClosesTheMatchAndTheRoom")
end

local function testLeavingAfterAMatchGoesBackOneScene()
  runInRoom(function(test)
    test.navigationStack:push(MainMenuScene())
    SceneRecorder.settle()
    join(test, test.bob)
    join(test, test.alice)
    advance(test, 15.1)
    sendAlicesLoaded(test)
    endMatchByAliceGivingUp(test)
    test.navigationStack:pop()
    SceneRecorder.settle()
    assert(test.navigationStack:isTopScene(MatchSetupScene), "the room isn't shown after the match")

    assert(test.scene):leave()
    SceneRecorder.settle()
    assertEqual(#test.navigationStack.scenes, 2, "Scenes left on the stack")
  end)
  logger.trace("passed test testLeavingAfterAMatchGoesBackOneScene")
end

testTheRoomShowsWhoIsInItAndWhatItWaitsFor()
testMatchesFollowEachOther()
testTheMatchKnowsEveryonesBoost()
testTheResultsAreShownBetweenMatches()
testTheEndOfAMatchIsShownUntilTheNextOne()
testTheServerSaysIfPlayersCanTaunt()
testAMatchDecidedByTheLastBundleIsReported()
testAPlayerWhoLeftWatchesTheirMatchAfterJoiningAgain()
testAPlayerWhoLeftWhileLoadingOnlyWatches()
testCharactersArePickedAgainAfterAMatch()
testTheSoundComesBackWhenCatchingUpIsCutShort()
testAPickBetweenMatchesReachesEveryone()
testReadyJoinsTheMatches()
testReadyLastsUntilItIsPressedAgain()
testLeavingClosesTheMatchAndTheRoom()
testLeavingAfterAMatchGoesBackOneScene()
