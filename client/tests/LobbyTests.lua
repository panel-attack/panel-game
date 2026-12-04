local LobbyScene = require("client.src.scenes.LobbyScene")
local TestScreen = require("client.tests.TestScreen")
local ReleaseBuild = require("client.tests.ReleaseBuild")
local ConnectionWarning = require("client.src.ui.ConnectionWarning")
local NavigationStack = require("client.src.NavigationStack")
local NetClient = require("client.src.network.NetClient")
local Scene = require("client.src.scenes.Scene")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local class = require("common.lib.class")

---@param publicIds PublicPlayerID[]
---@return PersonalizedLobbyDataV2
local function lobbyDataWith(publicIds)
  local players = {}
  for _, publicId in ipairs(publicIds) do
    players[publicId] = {publicId = publicId, name = "Player" .. publicId, state = "lobby", ratings = {}}
  end
  return {players = players, outgoingChallenges = {}, incomingChallenges = {}, rooms = {}}
end

---@param lobby LobbyScene
---@param lobbyData PersonalizedLobbyDataV2
local function updateLobby(lobby, lobbyData)
  GAME.netClient.lobbyDataV2 = lobbyData
  lobby:onLobbyStateUpdate(lobbyData)
end

---@param lobby LobbyScene
---@param publicId PublicPlayerID
---@return Button?
local function playerButton(lobby, publicId)
  for _, child in ipairs(lobby.lobbyMenu.children) do
    if child.lobbyType == "player" and child.player.publicId == publicId then
      ---@cast child Button
      return child
    end
  end
end

---@param lobby LobbyScene
---@return ConnectionWarning?
local function challengeWarning(lobby)
  for _, child in ipairs(lobby.uiRoot.children) do
    if child.TYPE == ConnectionWarning.TYPE then
      ---@cast child ConnectionWarning
      return child
    end
  end
end

local function testTheChallengeWarningFollowsTheMenuWhenThePlayerMovesUp()
  local savedLobbyData = GAME.netClient.lobbyDataV2
  local lobby = LobbyScene({})
  TestScreen.put(lobby.uiRoot)
  updateLobby(lobby, lobbyDataWith({9001, 9002, 9003}))
  local button = playerButton(lobby, 9003)
  assert(button, "the lobby should list player 9003")
  lobby.lobbyMenu:select(button)
  lobby:openPlayerSubMenu(9003, button)
  lobby:layOut()
  local _, menuYBefore = lobby.playerSubMenu:getScreenPos()

  updateLobby(lobby, lobbyDataWith({9002, 9003}))
  lobby:layOut()

  local warning = challengeWarning(lobby)
  assert(warning, "the challenge menu should still have its connection warning")
  local movedButton = playerButton(lobby, 9003)
  assert(movedButton, "the lobby should still list player 9003")
  local _, buttonY = movedButton:getScreenPos()
  local _, menuY = lobby.playerSubMenu:getScreenPos()
  local _, warningY = warning:getScreenPos()
  assert(menuY < menuYBefore, "the challenge menu should move up a row, from " .. menuYBefore .. " but is at " .. menuY)
  assert(menuY == buttonY, "the challenge menu should stay level with the player's button at " .. buttonY .. " but is at " .. menuY)
  assert(warningY == menuY, "the warning should move up a row with the challenge menu, at " .. menuY .. " but is at " .. warningY)

  GAME.netClient:disconnectSubscriber(lobby)
  GAME.netClient.lobbyDataV2 = savedLobbyData
end

testTheChallengeWarningFollowsTheMenuWhenThePlayerMovesUp()

local function testTheChallengeWarningsCardStartsAPaddingRightOfTheMenuAtItsTop()
  local savedLobbyData = GAME.netClient.lobbyDataV2
  local lobby = LobbyScene({})
  TestScreen.put(lobby.uiRoot)
  updateLobby(lobby, lobbyDataWith({9001, 9002}))
  local button = playerButton(lobby, 9002)
  assert(button, "the lobby should list player 9002")
  lobby.lobbyMenu:select(button)
  lobby:openPlayerSubMenu(9002, button)
  lobby:layOut()

  local warning = challengeWarning(lobby)
  assert(warning, "the challenge menu should have a connection warning")
  local menuX, menuY = lobby.playerSubMenu:getScreenPos()
  local x, y = warning:getScreenPos()
  local expectedX = menuX + lobby.playerSubMenu.layoutRect.width + ConnectionWarning.PADDING
  assert(x == expectedX, "the card should start a padding right of the menu, at x " .. expectedX .. " but is at " .. x)
  assert(y == menuY, "the card's top should line up with the menu's top, at y " .. menuY .. " but is at " .. y)

  GAME.netClient:disconnectSubscriber(lobby)
  GAME.netClient.lobbyDataV2 = savedLobbyData
end

testTheChallengeWarningsCardStartsAPaddingRightOfTheMenuAtItsTop()

-- Runs the test on a lobby listing the players, putting the net client's lobby data back afterwards
---@param publicIds PublicPlayerID[]
---@param test fun(lobby: LobbyScene)
local function withLobby(publicIds, test)
  local savedLobbyData = GAME.netClient.lobbyDataV2
  local lobby = LobbyScene({})
  TestScreen.put(lobby.uiRoot)
  local success, err = pcall(function()
    updateLobby(lobby, lobbyDataWith(publicIds))
    lobby:layOut()
    test(lobby)
  end)
  GAME.netClient:disconnectSubscriber(lobby)
  GAME.netClient.lobbyDataV2 = savedLobbyData
  if not success then
    error(err, 0)
  end
end

---@param lobby LobbyScene
---@param publicId PublicPlayerID
local function openSubMenuOf(lobby, publicId)
  local button = playerButton(lobby, publicId)
  assert(button, "the lobby should list player " .. publicId)
  lobby.lobbyMenu:select(button)
  lobby:openPlayerSubMenu(publicId, button)
  lobby:layOut()
end

local function testTheSubMenuClosesWhenItsPlayerJoinsARoomWhileAnotherEntryIsSelected()
  withLobby({9001, 9002, 9003}, function(lobby)
    openSubMenuOf(lobby, 9002)
    -- as a touch that drags the list from another entry does
    lobby.lobbyMenu:select(playerButton(lobby, 9003))

    local lobbyData = lobbyDataWith({9001, 9002, 9003})
    lobbyData.players[9002].roomNumber = 1
    updateLobby(lobby, lobbyData)
    lobby:layOut()

    assert(not lobby.playerSubMenu, "the challenge menu should close with its player off the list")
  end)
end

local function testTheLineStaysOnTheSubMenusPlayerWhileAnotherEntryIsSelected()
  withLobby({9001, 9002, 9003}, function(lobby)
    openSubMenuOf(lobby, 9002)
    lobby.lobbyMenu:select(playerButton(lobby, 9003))

    updateLobby(lobby, lobbyDataWith({9001, 9002, 9003}))

    assert(lobby.playerSubMenuButton == playerButton(lobby, 9002), "the line should start at player 9002's button")
  end)
end

local function testTheSelectedPlayerStaysSelectedWhenOneAboveLeaves()
  withLobby({9001, 9002, 9003}, function(lobby)
    lobby.lobbyMenu:select(playerButton(lobby, 9003))

    updateLobby(lobby, lobbyDataWith({9002, 9003}))

    local selected = lobby.lobbyMenu.children[lobby.lobbyMenu.selectedIndex]
    assert(selected == playerButton(lobby, 9003), "player 9003 should still be selected")
  end)
end

-- Asserts that the challenge menu's top is level with its player's button where the list is scrolled to
---@param lobby LobbyScene
---@param publicId PublicPlayerID
local function assertSubMenuIsLevelWith(lobby, publicId)
  local savedLoginTime = GAME.netClient.loginTime
  GAME.netClient.loginTime = GAME.timer
  lobby:updateSelf(1 / 60)
  GAME.netClient.loginTime = savedLoginTime
  lobby:layOut()
  local _, buttonY = playerButton(lobby, publicId):getScreenPos()
  local _, menuY = lobby.playerSubMenu:getScreenPos()
  assert(menuY == buttonY, "the challenge menu should be level with the button at " .. buttonY .. " but is at " .. menuY)
end

local function testTheSubMenuIsBesideItsPlayerInAScrolledList()
  local publicIds = {}
  for i = 1, 40 do
    publicIds[i] = 9000 + i
  end
  withLobby(publicIds, function(lobby)
    openSubMenuOf(lobby, 9040)
    assert(lobby.lobbyMenu.scrollY < 0, "the list should be scrolled to show the last player")
    assertSubMenuIsLevelWith(lobby, 9040)

    lobby.lobbyMenu:scrollBy(0, 100)
    assertSubMenuIsLevelWith(lobby, 9040)
  end)
end

testTheSubMenuClosesWhenItsPlayerJoinsARoomWhileAnotherEntryIsSelected()
testTheLineStaysOnTheSubMenusPlayerWhileAnotherEntryIsSelected()
testTheSelectedPlayerStaysSelectedWhenOneAboveLeaves()
ReleaseBuild.run(testTheSubMenuIsBesideItsPlayerInAScrolledList)

-- The client clears its lobby data when the connection drops, and the lobby stays up to log in again; until the
-- server's next lobby state arrives, a click on a player the lobby still showed went to a player the data no longer had
local function testTheLobbyDropsItsPlayersWhenTheClientClearsItsLobbyData()
  local savedLobbyData = GAME.netClient.lobbyDataV2
  local lobby = LobbyScene({})
  updateLobby(lobby, lobbyDataWith({9001, 9002}))
  assert(playerButton(lobby, 9002), "the lobby should list player 9002")

  GAME.netClient:disconnect(true)

  local remainingButton = playerButton(lobby, 9002)
  GAME.netClient:disconnectSubscriber(lobby)
  GAME.netClient.lobbyDataV2 = savedLobbyData
  assert(remainingButton == nil, "the lobby should stop listing players the client no longer has data for")
end

testTheLobbyDropsItsPlayersWhenTheClientClearsItsLobbyData()

-- Stands in for the room's scenes above the lobby: its character select and its match
---@class RoomSceneStandIn : Scene
local RoomSceneStandIn = class(function(self) end, Scene)
RoomSceneStandIn.name = "RoomSceneStandIn"

-- Runs the test on a lobby under a room's character select and match, the way the lobby sits while its player plays,
-- with logins counted instead of opening a connection
---@param test fun(lobby: LobbyScene, navigationStack: NavigationStack, loginCount: fun(): integer)
local function withLobbyUnderAMatch(test)
  local savedNavigationStack = GAME.navigationStack
  local savedState = GAME.netClient.state
  local savedLoginTime = GAME.netClient.loginTime
  -- the lobby's player logged in before going into the room
  GAME.netClient.loginTime = GAME.timer
  local lobby = LobbyScene({})
  local navigationStack = NavigationStack({})
  navigationStack.scenes = {lobby, RoomSceneStandIn({}), RoomSceneStandIn({})}
  GAME.navigationStack = navigationStack
  local logins = 0
  GAME.netClient.login = function(netClient)
    logins = logins + 1
    netClient.state = NetClient.STATES.LOGIN
  end
  local success, err = pcall(test, lobby, navigationStack, function()
    return logins
  end)
  GAME.netClient.login = nil
  GAME.netClient.state = savedState
  GAME.netClient.loginTime = savedLoginTime
  GAME.netClient:disconnectSubscriber(lobby)
  GAME.navigationStack = savedNavigationStack
  if not success then
    error(err, 0)
  end
end

-- Updates the navigation stack until it has shown the lobby and updated it once
---@param navigationStack NavigationStack
---@param lobby LobbyScene
local function updateUntilTheLobbyHasUpdated(navigationStack, lobby)
  for _ = 1, 10 do
    local wasLobbyActive = navigationStack:getActiveScene() == lobby and not navigationStack.transition
    navigationStack:updateSelf(1)
    if wasLobbyActive then
      return
    end
  end
  error("the navigation stack should have gone back to the lobby")
end

-- A match aborted for latency goes back to character select behind a message that shows for 5 seconds, and the
-- connection that caused the latency error often drops while it shows. The net client tells the lobby and the room of
-- the drop in no set order; the room's handler goes back to the lobby.
---@param firstTold "lobby"|"room" which of the two the net client tells first
local function assertLosingTheConnectionDuringALatencyMessageReconnectsOnce(firstTold)
  withLobbyUnderAMatch(function(lobby, navigationStack, loginCount)
    navigationStack:pop(MessageTransition(GAME.timer, 5, "ss_latency_error"))
    assert(navigationStack.transition, "the latency message should be showing")

    if firstTold == "lobby" then
      lobby:onDisconnect(false)
      navigationStack:popToLowest(LobbyScene)
    else
      navigationStack:popToLowest(LobbyScene)
      lobby:onDisconnect(false)
    end
    updateUntilTheLobbyHasUpdated(navigationStack, lobby)

    assert(loginCount() == 1, "with the " .. firstTold .. " told first, the lobby should log back in once, but logged in " .. loginCount() .. " times")
  end)
end

local function testLosingTheConnectionDuringALatencyMessageReconnectsWithTheLobbyToldFirst()
  assertLosingTheConnectionDuringALatencyMessageReconnectsOnce("lobby")
end

local function testLosingTheConnectionDuringALatencyMessageReconnectsWithTheRoomToldFirst()
  assertLosingTheConnectionDuringALatencyMessageReconnectsOnce("room")
end

local function testLoggingOutInARoomDoesNotReconnect()
  withLobbyUnderAMatch(function(lobby, navigationStack, loginCount)
    lobby:onDisconnect(true)
    navigationStack:popToLowest(LobbyScene)
    updateUntilTheLobbyHasUpdated(navigationStack, lobby)

    assert(loginCount() == 0, "a voluntary logout should stay offline, but logged in " .. loginCount() .. " times")
  end)
end

testLosingTheConnectionDuringALatencyMessageReconnectsWithTheRoomToldFirst()
testLosingTheConnectionDuringALatencyMessageReconnectsWithTheLobbyToldFirst()
testLoggingOutInARoomDoesNotReconnect()
