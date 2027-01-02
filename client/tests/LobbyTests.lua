local LobbyScene = require("client.src.scenes.LobbyScene")
local LeagueRatingCaption = require("client.src.ui.LeagueRatingCaption")
local ConnectionWarning = require("client.src.ui.ConnectionWarning")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local NetClient = require("client.src.network.NetClient")
local LoginRoutine = require("client.src.network.LoginRoutine")
local OnlineLeaderboard = require("client.src.network.OnlineLeaderboard")
local OnlinePlayer = require("common.data.OnlinePlayer")
local ModeRating = require("common.data.ModeRating")
local NavigationStack = require("client.src.NavigationStack")
local Scene = require("client.src.scenes.Scene")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local LeagueLadder = require("common.data.LeagueLadder")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")
local TestInput = require("client.tests.TestInput")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestScreen = require("client.tests.TestScreen")
local touchHandler = require("client.src.ui.touchHandler")
local logger = require("common.lib.logger")
local Time = require("common.lib.Time")

local assertEqual = require("common.tests.TestUtils").assertEqual

local REQUESTS = {"requestRoom", "challengePlayerById", "withdrawChallengeForId", "requestSpectate", "requestLeaderboard", "logout",
                  "sendPlayerSettings", "login"}
local LEAGUE_LADDER = LeagueLadder({{name = "Copper"}, {name = "Bronze", minRating = 1125}, {name = "Gold", minRating = 1425},
                                    {name = "Diamond", minRating = 1725}, {name = "Grandmaster", minRating = 2025}})

-- Returns a player of the lobby named by their public ID, in the room or in the lobby when nil, without ratings
---@param publicId PublicPlayerID
---@param roomNumber roomNumber?
---@return LobbyPlayer
local function lobbyPlayer(publicId, roomNumber)
  local name = "Player" .. publicId
  local state = "lobby"
  if roomNumber then
    state = "playing"
  end
  return {publicId = publicId, name = name, state = state, roomNumber = roomNumber, player = OnlinePlayer(publicId, name, {})}
end

---@param lobbyData PersonalizedLobbyDataV2
---@param publicId PublicPlayerID
---@param rating integer
local function setVersusRating(lobbyData, publicId, rating)
  lobbyData.players[publicId].player.ratings[GameModes.IDs.TWO_PLAYER_VS] = ModeRating({rating = rating})
end

---@param publicIds PublicPlayerID[]
---@return PersonalizedLobbyDataV2
local function lobbyDataWith(publicIds)
  local players = {}
  for _, publicId in ipairs(publicIds) do
    players[publicId] = lobbyPlayer(publicId)
  end
  return {players = players, outgoingChallenges = {}, incomingChallenges = {}, rooms = {}, isClosedToNewRooms = false}
end

---@param lobby LobbyScene
---@param lobbyData PersonalizedLobbyDataV2
local function updateLobby(lobby, lobbyData)
  GAME.netClient.lobbyDataV2 = lobbyData
  lobby:onLobbyStateUpdate(lobbyData)
end

local settle = SceneRecorder.settle

-- Runs the test on a new lobby opened from Home on a navigation stack of its own, with the net client in the state, logged in
-- just now to a server that sent the league ladder, recording the requests the lobby makes instead of sending them, and restores the net client after
---@param netState NetClientStates
---@param test fun(lobby: LobbyScene, requests: {name: string, args: any[]}[], stack: NavigationStack)
---@param width number? the screen's width, the canvas's when nil
---@param height number? the screen's height, the canvas's when nil
local function withLobbyInState(netState, test, width, height)
  local client = GAME.netClient
  local saved = {state = client.state, loginState = client.loginState, loginTime = client.loginTime, lobbyDataV2 = client.lobbyDataV2,
                 leagueLadder = client.leagueLadder}
  local requests = {}
  for _, name in ipairs(REQUESTS) do
    client[name] = function(_, ...)
      requests[#requests + 1] = {name = name, args = {...}}
    end
  end
  client.state, client.loginState, client.loginTime = netState, "Logging in", GAME.timer
  client.lobbyDataV2 = lobbyDataWith({9001, 9002})
  client.leagueLadder = LEAGUE_LADDER
  SceneRecorder.runOnStack(MainMenuScene(), function(_, stack)
    local lobby = LobbyScene({})
    stack:push(lobby)
    settle()
    test(lobby, requests, stack)
    client:disconnectSubscriber(lobby)
  end, width, height)
  for _, name in ipairs(REQUESTS) do
    client[name] = nil
  end
  client.state, client.loginState, client.loginTime, client.lobbyDataV2 = saved.state, saved.loginState, saved.loginTime, saved.lobbyDataV2
  client.leagueLadder = saved.leagueLadder
end

---@param test fun(lobby: LobbyScene, requests: {name: string, args: any[]}[], stack: NavigationStack)
---@param width number? the screen's width, the canvas's when nil
---@param height number? the screen's height, the canvas's when nil
local function withLobby(test, width, height)
  withLobbyInState(NetClient.STATES.ONLINE, test, width, height)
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

---@return string # the titles of the rows shown, in their order
local function rowTitles()
  local titles = {}
  for i, row in ipairs(shownMenuRows().shownRows) do
    titles[i] = row.title
  end
  return table.concat(titles, ",")
end

-- Returns the shown row of the title and where it is
---@param title string
---@return MenuRow
---@return integer
local function rowTitled(title)
  for i, row in ipairs(shownMenuRows().shownRows) do
    if row.title == title then
      return row, i
    end
  end
  error("no row is titled " .. title .. " among " .. rowTitles())
end

-- Moves the presses from the tabs, which the lobby opens on, down to the rows, past the fixed rows of a tab with them
local function goToRows()
  local menuRows = shownMenuRows()
  for _ = 1, #menuRows.shownFixedRows + 1 do
    if menuRows.focusedPart ~= menuRows.menu then
      press(UIKeyPress.DOWN)
    end
  end
end

-- Selects the shown row of the title and presses select on it
---@param title string
local function selectAndOpen(title)
  local _, index = rowTitled(title)
  goToRows()
  shownMenuRows().menu:setSelectedIndex(index)
  settle()
  press(UIKeyPress.SELECT)
end

---@param requests {name: string, args: any[]}[]
---@param name string
---@return any[]? args the arguments of the last request of the name
local function lastRequest(requests, name)
  for i = #requests, 1, -1 do
    if requests[i].name == name then
      return requests[i].args
    end
  end
end

---@param roomNumber integer
---@param players PublicPlayerID[]
---@param gameModeId GameModeID
---@return LobbyRoomV2
local function room(roomNumber, players, gameModeId)
  return {roomNumber = roomNumber, players = players, gameModeId = gameModeId, state = "playing", wins = {2, 1},
          spectators = {77}}
end

-- Runs the test recording the validation and cancel sounds played, by name
---@param test fun(sounds: string[])
local function withSounds(test)
  local theme = GAME.theme
  local validation, cancel = rawget(theme, "playValidationSfx"), rawget(theme, "playCancelSfx")
  local sounds = {}
  rawset(theme, "playValidationSfx", function() sounds[#sounds + 1] = "validation" end)
  rawset(theme, "playCancelSfx", function() sounds[#sounds + 1] = "cancel" end)
  test(sounds)
  rawset(theme, "playValidationSfx", validation)
  rawset(theme, "playCancelSfx", cancel)
end

---@return string # the name of the player's own row
local function ownRowTitle()
  return "Player" .. GAME.localPlayer.publicId
end

---@param daysAgo integer
---@return string # the UTC day the given number of days before today, as the server writes it
local function lastRankedGameDate(daysAgo)
  return Time.formatDate("!%Y-%m-%d", os.time() - daysAgo * 24 * 60 * 60)
end

-- Returns a player of the server's leaderboard with their versus rating and the day of their last ranked game, nil for none
---@param name string
---@param rating integer
---@param publicPlayerID PublicPlayerID
---@param lastRankedGameDate string?
---@return OnlinePlayer
local function rankedPlayer(name, rating, publicPlayerID, lastRankedGameDate)
  local versusRating = ModeRating({rating = rating, lastRankedGameDate = lastRankedGameDate})
  return OnlinePlayer(publicPlayerID, name, {[GameModes.IDs.TWO_PLAYER_VS] = versusRating})
end

-- Shows the server's leaderboard report on the lobby, as the net client hands it over once received
---@param lobby LobbyScene
---@param report OnlinePlayer[]
local function showLeaderboard(lobby, report)
  lobby:onLeaderboardUpdate(OnlineLeaderboard(report, GAME.netClient.leagueLadder, GAME.localPlayer.publicId))
end

---@param count integer
---@param ownRank integer?
---@return OnlinePlayer[] # count ranked players who played a ranked game today, the one of ownRank the player's own
local function leaderboardOf(count, ownRank)
  local leaderboard = {}
  for rank = 1, count do
    local publicPlayerID = 5000 + rank
    if rank == ownRank then
      publicPlayerID = GAME.localPlayer.publicId
    end
    leaderboard[rank] = rankedPlayer("Ranked" .. rank, 3000 - rank, publicPlayerID, lastRankedGameDate(0))
  end
  return leaderboard
end

local function testTheLobbyIsTabsOfPlayersSinglePlayerAndTheLeaderboard()
  withLobby(function(lobby)
    local tabs = assert(shownMenuRows().tabs).buttonGroup
    assertEqual(#tabs.buttons, 3, "The tabs")
    assertEqual(assert(tabs.buttons[1].label).text, loc("lb_players"), "The first tab")
    assertEqual(assert(tabs.buttons[2].label).text, loc("menu_single_player"), "The second tab")
    assertEqual(assert(tabs.buttons[3].label).text, loc("lb_leaderboard"), "The third tab")
    assertEqual(tabs.selectedIndex, 1, "The tab the lobby opens on")
    assertEqual(shownPage().topBar.heading.text, loc("menu_online"), "The heading")
    assert(shownPage().topBar.backButton.isVisible, "the top bar has the back arrow")
  end)
  logger.trace("passed test testTheLobbyIsTabsOfPlayersSinglePlayerAndTheLeaderboard")
end

-- The lobby opens with the presses on its tabs, where left and right change the tab; down reaches the rows and up from the first
-- row the tabs again, so a controller with no page buttons reaches every tab
local function testTheTabsTakeThePressesUntilDownAndAgainOnUpFromTheFirstRow()
  withLobby(function()
    local menuRows = shownMenuRows()
    local tabs = assert(menuRows.tabs)
    assert(menuRows.focusedPart == tabs and tabs.row.isSelected, "the lobby opens with the tabs selected")
    assert(not menuRows.menu.menuItems[menuRows.menu.selectedIndex].isSelected, "no row shows selected while the tabs are")

    press(UIKeyPress.RIGHT)
    assertEqual(tabs:getPickedIndex(), 2, "The tab after right on the tabs")
    assertEqual(menuRows.focusedPart, tabs, "The part with the presses after changing the tab")
    press(UIKeyPress.LEFT)

    press(UIKeyPress.DOWN)
    assert(menuRows.focusedPart == menuRows.menu and not tabs.row.isSelected, "down from the tabs reaches the rows")
    assertEqual(menuRows.menu.selectedIndex, 1, "The row selected, the first")
    assert(menuRows.menu.menuItems[1].isSelected, "the first row shows selected")
    press(UIKeyPress.DOWN)
    press(UIKeyPress.UP)
    assertEqual(menuRows.focusedPart, menuRows.menu, "The part with the presses after up from the second row")
    press(UIKeyPress.UP)
    assert(menuRows.focusedPart == tabs and tabs.row.isSelected, "up from the first row reaches the tabs")
  end)
  logger.trace("passed test testTheTabsTakeThePressesUntilDownAndAgainOnUpFromTheFirstRow")
end

-- The players are listed by their versus rating, highest first, then those without one by name, you among them, and the rooms
-- under a heading, each a line of its players with their games won and what they are doing
local function testThePlayersTabListsTheOthersByRatingThenTheRoomsUnderAHeading()
  withLobby(function(lobby)
    local data = lobbyDataWith({9002, 9001, 9006, 9007, GAME.localPlayer.publicId})
    data.rooms[4] = room(4, {9005}, GameModes.IDs.ONE_PLAYER_ENDLESS)
    data.rooms[3] = room(3, {9003, 9004}, GameModes.IDs.TWO_PLAYER_VS)
    setVersusRating(data, 9001, 1500)
    setVersusRating(data, 9002, 1612)
    data.players[9006].name = "Zinnia"
    data.players[9007].name = "Bramble"
    for _, publicId in ipairs({9003, 9004, 9005}) do
      local roomNumber = 3
      if publicId == 9005 then
        roomNumber = 4
      end
      data.players[publicId] = lobbyPlayer(publicId, roomNumber)
    end
    updateLobby(lobby, data)
    settle()
    local playing = " · " .. loc("lb_room_playing")
    local versusTitle = "Player9003 2 – 1 Player9004" .. playing
    assertEqual(rowTitles(), "Player9002,Player9001,Bramble," .. ownRowTitle() .. ",Zinnia," .. versusTitle
                .. ",Player9005" .. playing, "The rows")
    local versusRoom, endlessRoom = rowTitled(versusTitle), rowTitled("Player9005" .. playing)
    assertEqual(versusRoom.heading, loc("lb_spectate"), "The heading over the first room")
    assert(endlessRoom.heading == nil, "only the first room has the heading")
    for _, row in ipairs(shownMenuRows().shownRows) do
      assert(row.icon == nil and row.subtitle == nil, "a row has no icon or subtitle, not " .. tostring(row.icon) .. " and "
             .. tostring(row.subtitle))
    end
  end)
  logger.trace("passed test testThePlayersTabListsTheOthersByRatingThenTheRoomsUnderAHeading")
end

-- The free for all room, which opening joins, is over the rooms to watch, whatever their numbers, under a heading of its own
local function testTheFreeForAllRoomIsNotUnderTheRoomsToWatch()
  withLobby(function(lobby)
    local data = lobbyDataWith({})
    data.rooms[3] = room(3, {9003, 9004}, GameModes.IDs.TWO_PLAYER_VS)
    data.rooms[4] = room(4, {}, GameModes.IDs.FREE_FOR_ALL)
    data.players[9003] = lobbyPlayer(9003, 3)
    data.players[9004] = lobbyPlayer(9004, 3)
    updateLobby(lobby, data)
    settle()
    local playing = " · " .. loc("lb_room_playing")
    local freeForAllTitle, versusTitle = loc("lb_free_for_all", 0) .. playing, "Player9003 2 – 1 Player9004" .. playing
    assertEqual(rowTitles(), freeForAllTitle .. "," .. versusTitle, "The rows")
    assertEqual(rowTitled(freeForAllTitle).heading, loc("lb_join"), "The heading over the room to join")
    assertEqual(rowTitled(versusTitle).heading, loc("lb_spectate"), "The heading over the room to watch")
  end)
  logger.trace("passed test testTheFreeForAllRoomIsNotUnderTheRoomsToWatch")
end

-- A room's line gives each player's rating in the room's mode beside their name, and none for a mode without ratings
local function testARoomsLineShowsItsPlayersRatingsInItsMode()
  withLobby(function(lobby)
    local data = lobbyDataWith({})
    data.rooms[3] = room(3, {9003, 9004}, GameModes.IDs.TWO_PLAYER_VS)
    data.rooms[4] = room(4, {9005}, GameModes.IDs.ONE_PLAYER_ENDLESS)
    data.players[9003] = lobbyPlayer(9003, 3)
    setVersusRating(data, 9003, 1700)
    data.players[9004] = lobbyPlayer(9004, 3)
    data.players[9005] = lobbyPlayer(9005, 4)
    setVersusRating(data, 9005, 1500)
    updateLobby(lobby, data)
    settle()
    local playing = " · " .. loc("lb_room_playing")
    assertEqual(rowTitles(), "Player9003 (1700) 2 – 1 Player9004" .. playing .. ",Player9005" .. playing, "The rooms' lines")
  end)
  logger.trace("passed test testARoomsLineShowsItsPlayersRatingsInItsMode")
end

-- A room selected stays selected when the lobby changes its line and the rows before it
local function testASelectedRoomStaysSelectedWhenTheLobbyChanges()
  withLobby(function(lobby)
    local data = lobbyDataWith({9001, GAME.localPlayer.publicId})
    data.rooms[3] = room(3, {9003, 9004}, GameModes.IDs.TWO_PLAYER_VS)
    data.rooms[4] = room(4, {9005, 9006}, GameModes.IDs.TWO_PLAYER_VS)
    for _, publicId in ipairs({9003, 9004}) do
      data.players[publicId] = lobbyPlayer(publicId, 3)
    end
    for _, publicId in ipairs({9005, 9006}) do
      data.players[publicId] = lobbyPlayer(publicId, 4)
    end
    updateLobby(lobby, data)
    settle()
    local _, index = rowTitled("Player9005 2 – 1 Player9006 · " .. loc("lb_room_playing"))
    goToRows()
    shownMenuRows().menu:setSelectedIndex(index)
    settle()

    data.rooms[3] = nil
    data.players[9003].roomNumber = nil
    data.players[9004].roomNumber = nil
    data.rooms[4].wins = {3, 1}
    updateLobby(lobby, data)
    settle()
    local menuRows = shownMenuRows()
    assertEqual(menuRows.shownRows[menuRows.menu.selectedIndex].title, "Player9005 3 – 1 Player9006 · " .. loc("lb_room_playing"),
                "The row selected after the lobby changed")
  end)
  logger.trace("passed test testASelectedRoomStaysSelectedWhenTheLobbyChanges")
end

-- Returns the time a room's game started, as the server sends it, for a game that has run the seconds
---@param seconds integer
---@return CalendarDate
local function startedSecondsAgo(seconds)
  return Time.getDate("*t", to_UTC(os.time()) - GAME.netClient.serverTimeDelta - 3 - seconds)
end

-- A playing room's line ends with how long its game has run, its time going on as the lobby is shown
local function testAPlayingRoomsLineShowsItsTimeGoingOn()
  withLobby(function(lobby)
    local data = lobbyDataWith({})
    data.rooms[3] = room(3, {9003, 9004}, GameModes.IDs.TWO_PLAYER_VS)
    data.rooms[3].gameStartTime = startedSecondsAgo(72)
    data.players[9003] = lobbyPlayer(9003, 3)
    data.players[9004] = lobbyPlayer(9004, 3)
    updateLobby(lobby, data)
    settle()
    local prefix = "Player9003 2 – 1 Player9004 · " .. loc("lb_room_playing") .. " · "
    local title = shownMenuRows().menu.menuItems[1].title.text
    assertEqual(title:sub(1, #prefix), prefix, "The room's line before its time")
    assert(title:sub(#prefix + 1) == "1:12" or title:sub(#prefix + 1) == "1:13", "the room's time should be 1:12, not " .. title)
    data.rooms[3].gameStartTime = startedSecondsAgo(200)
    lobby.playersTab.roomRows.timesShownAt = nil
    settle()
    title = shownMenuRows().menu.menuItems[1].title.text
    assert(title:sub(#prefix + 1) == "3:20" or title:sub(#prefix + 1) == "3:21", "the time should go on to 3:20, not " .. title)
  end)
  logger.trace("passed test testAPlayingRoomsLineShowsItsTimeGoingOn")
end

-- The note over the players is the server's welcome, then a while after logging in what to do or that no one else is there
local function testThePlayersNoteIsTheWelcomeThenWhatToDo()
  withLobby(function(lobby)
    lobby:onLoginFinish({loggedIn = true, message = "Welcome back,\nPlayer"})
    settle()
    assertEqual(shownMenuRows().menu.children[1].label.text, "Welcome back, Player", "The note right after logging in")
    GAME.netClient.loginTime = GAME.timer - 6
    settle()
    assertEqual(shownMenuRows().menu.children[1].label.text, loc("lb_select_player"), "The note a while later")
    updateLobby(lobby, lobbyDataWith({GAME.localPlayer.publicId}))
    settle()
    assertEqual(shownMenuRows().menu.children[1].label.text, loc("lb_alone"), "The note with no one else in the lobby")
    assertEqual(#shownMenuRows().menu.menuItems, 0, "The rows with no one else in the lobby")
  end)
  logger.trace("passed test testThePlayersNoteIsTheWelcomeThenWhatToDo")
end

-- A player's row is their name, with a badge for a challenge standing between you
local function testAPlayersRowShowsTheirChallenge()
  withLobby(function(lobby)
    local data = lobbyDataWith({9001, 9002, 9003})
    data.incomingChallenges[9001] = {[GameModes.IDs.TWO_PLAYER_VS] = true}
    data.outgoingChallenges[9002] = {[GameModes.IDs.TWO_PLAYER_TIME_ATTACK] = true}
    data.outgoingChallenges[9003] = {[GameModes.IDs.TWO_PLAYER_VS] = false}
    updateLobby(lobby, data)
    settle()
    local challenger, challenged, withdrawn = rowTitled("Player9001"), rowTitled("Player9002"), rowTitled("Player9003")
    assert(challenger.badge == loc("lb_received") and challenger.isBadgeHighlighted, "a challenge to you shows highlighted")
    assert(challenged.badge == loc("lb_request") and challenged.isBadgeDashed, "your challenge shows dashed")
    assert(withdrawn.badge == nil, "a withdrawn challenge doesn't show")
  end)
  logger.trace("passed test testAPlayersRowShowsTheirChallenge")
end

-- A player's row shows the picture of their versus rating's league beside their name with their rating shimmering over its circle,
-- in the colors the theme gives the picture, and a player without a rating keeps the picture's room so the names line up
local function testAPlayersRowShowsTheirLeague()
  withLobby(function(lobby)
    local data = lobbyDataWith({9001, 9002, 9003})
    setVersusRating(data, 9001, 1750)
    setVersusRating(data, 9002, 1200)
    updateLobby(lobby, data)
    settle()
    local diamond, bronze, unranked = rowTitled("Player9001"), rowTitled("Player9002"), rowTitled("Player9003")
    assert(diamond.createIconCaption ~= nil, "a player with a rating has it over the picture")
    assert(unranked.createIconCaption == nil, "a player without a rating has no rating over the picture's room")
    assert(diamond.iconImage == GAME.theme:loadLeaguePicture("Diamond"), "a 1750 rating shows Diamond's picture")
    assert(bronze.iconImage == GAME.theme:loadLeaguePicture("Bronze"), "a 1200 rating shows Bronze's picture")
    assert(unranked.iconImage == nil and unranked.keepsIconRoom, "a player without a rating has no picture and keeps its room")
    local items = shownMenuRows().menu.menuItems
    assertEqual(items[1].title.layoutRect.x, items[3].title.layoutRect.x, "The left of the names with and without a picture")
    local caption = items[1].iconCaption
    local layout = GAME.theme:getLeaguePictureLayout("Diamond")
    assertEqual(caption.label.text, "1750", "The rating drawn over the picture")
    assert(layout)
    assert(caption.colors == layout.textColors, "the rating is written in the theme's colors for Diamond's picture")
    assert(caption.label.textShader == LeagueRatingCaption.SHIMMER_SHADER, "the rating's letters shimmer")
    local outline = caption.label.outlineColor
    assert(outline[1] == layout.textColors.outline[1] and outline[3] == layout.textColors.outline[3],
           "the rating is outlined in the theme's outline color for Diamond's picture")
    local pixel = 1 / GAME.globalCanvas:getDPIScale()
    for _, item in ipairs(items) do
      local rating = item.iconCaption
      if rating and rating.colors then
        local pictureX, pictureY = item.icon:getScreenPos()
        local labelX, labelY = rating.label:getScreenPos()
        local shiftX, shiftY = rating:getTextShift()
        local textX = labelX + math.round(rating.label:getTextX()) + shiftX
        local textY = labelY + math.round(rating.label.paddingTop) + shiftY
        local inkX, inkY = rating:getInkCenter()
        local offX = textX + inkX - (pictureX + rating.middle[1] * item.icon.layoutRect.width)
        local offY = textY + inkY - (pictureY + rating.middle[2] * item.icon.layoutRect.height)
        assert(math.abs(textX / pixel - math.round(textX / pixel)) < 0.01 and math.abs(textY / pixel - math.round(textY / pixel)) < 0.01,
               "the rating " .. rating.label.text .. " is drawn on the pixel grid, at " .. textX .. ", " .. textY)
        assert(math.abs(offX) <= pixel / 2 and math.abs(offY) <= pixel / 2, "the middle of " .. rating.label.text
               .. "'s digits is on the circle's middle to the pixel, " .. offX .. ", " .. offY .. " points off")
      end
    end
  end)
  logger.trace("passed test testAPlayersRowShowsTheirLeague")
end

-- The shine on a rating sweeps from its left to its right and starts over, so the rating's letters catch the light in turn
local function testTheShineSweepsAcrossARating()
  withLobby(function(lobby)
    local data = lobbyDataWith({9001})
    setVersusRating(data, 9001, 1750)
    updateLobby(lobby, data)
    settle()
    local _, rowIndex = rowTitled("Player9001")
    local caption = shownMenuRows().menu.menuItems[rowIndex].iconCaption
    local width = caption.label.drawable:getWidth()
    local start = caption:getShineX()
    caption:update(LeagueRatingCaption.SHINE_SWEEP_SECONDS / 2)
    local halfway = caption:getShineX()
    caption:update(LeagueRatingCaption.SHINE_SWEEP_SECONDS / 2)
    assert(start < 0, "the shine starts left of the rating, at " .. start)
    assert(math.abs(halfway - width / 2) < 0.5, "the shine is over the rating's middle halfway through, at " .. halfway)
    assert(math.abs(caption:getShineX() - start) < 0.01, "the shine starts over after a whole sweep, at " .. caption:getShineX())
  end)
  logger.trace("passed test testTheShineSweepsAcrossARating")
end

---@param lobby LobbyScene
---@return string # the titles of the choices of the player's challenges showing over the lobby, in their order
local function challengeTitles(lobby)
  local titles = {}
  for i, item in ipairs(assert(lobby.playersTab.challengeOverlay).menu.menuItems) do
    titles[i] = item.title.text
  end
  return table.concat(titles, ",")
end

---@param lobby LobbyScene
---@param index integer
---@return string? text the text of the action badge of the challenge's row
---@return MenuItemBadge? badge
local function challengeAction(lobby, index)
  local badge = assert(lobby.playersTab.challengeOverlay).menu.menuItems[index].badges[1]
  return badge and badge.label.text, badge
end

---@param lobby LobbyScene
---@param index integer
---@return string # the line under the title of the challenge's row
local function challengeLine(lobby, index)
  return assert(lobby.playersTab.challengeOverlay).menu.menuItems[index].subtitle.text
end

---@param lobby LobbyScene
---@return boolean # whether a player's challenges show over the lobby
local function areChallengesShowing(lobby)
  local overlay = lobby.playersTab.challengeOverlay
  return overlay ~= nil and overlay.parent == lobby.uiRoot and not overlay.isClosed
end

-- Your own row is highlighted and the selection passes over it: up and down, the wheel and a touch never land on it, so it
-- opens nothing
local function testYourOwnRowIsHighlightedAndNeverSelected()
  withLobby(function(lobby, requests)
    local data = lobbyDataWith({9001, 9002, GAME.localPlayer.publicId})
    setVersusRating(data, 9001, 1800)
    setVersusRating(data, GAME.localPlayer.publicId, 1700)
    setVersusRating(data, 9002, 1600)
    updateLobby(lobby, data)
    settle()
    local ownRow, ownIndex = rowTitled(ownRowTitle())
    assert(ownRow.isOwn and not rowTitled("Player9001").isOwn, "your own row, and only yours, is highlighted")
    assertEqual(ownIndex, 2, "The place of your row, between the 1800 and the 1600")
    local ownItem = shownMenuRows().menu.menuItems[ownIndex]
    assertEqual(ownItem:getCurrentDrawState(), "own", "Your row's look")
    assert(ownItem.title.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL), "your name is in the normal color")
    goToRows()
    local menu = shownMenuRows().menu
    assertEqual(menu.selectedIndex, 1, "The row selected first, the 1800")
    press(UIKeyPress.DOWN)
    assertEqual(menu.selectedIndex, 3, "The row down selects, past your own")
    press(UIKeyPress.UP)
    assertEqual(menu.selectedIndex, 1, "The row up selects, past your own")
    menu:onScroll(0, -1)
    assertEqual(menu.selectedIndex, 3, "The row the wheel selects, past your own")
    menu:selectChild(menu.menuItems[2])
    assertEqual(menu.selectedIndex, 3, "The row selected after a touch on your own, still the one before")
    menu.menuItems[2]:activate()
    settle()
    assert(#requests == 0 and not areChallengesShowing(lobby), "a touch on your own row opens nothing")
  end)
  logger.trace("passed test testYourOwnRowIsHighlightedAndNeverSelected")
end

-- Returns the room between the menu's first two rows
---@param menu Menu
---@return number
local function roomBetweenFirstRows(menu)
  local first, second = menu.menuItems[1], menu.menuItems[2]
  local _, firstY = first:getScreenPos()
  local _, secondY = second:getScreenPos()
  return secondY - firstY - first.layoutRect.height
end

-- The players' and the leaderboard's rows are a line each, a touch target high and 4 apart, so many of them fit, and so are the
-- leaderboard's filters
local function testThePlayersRowsAreOneLineAndTheLeaderboardATable()
  withLobby(function(lobby)
    local menuRows = shownMenuRows()
    local menu = menuRows.menu
    assertEqual(menu.menuItems[1].layoutRect.height, 44, "The height of a player's row")
    assertEqual(roomBetweenFirstRows(menu), 4, "The room between the players' rows")
    assertEqual(menuRows.rowsArea:getCurrentDrawState(), "default", "The players' rows area's draw state, no table")
    press(UIKeyPress.PREVIOUS_PAGE)
    showLeaderboard(lobby, leaderboardOf(20, 3))
    settle()
    local lines = menu.menuItems
    assertEqual(lines[1].layoutRect.height, 44, "The height of a leaderboard line")
    assertEqual(roomBetweenFirstRows(menu), 0, "The room between the leaderboard's lines")
    local header = assert(menuRows.card, "the leaderboard has a header")
    local _, headerY = header:getScreenPos()
    local _, firstLineY = lines[1]:getScreenPos()
    assertEqual(firstLineY - headerY - header.layoutRect.height, 0, "The room between the header and the first line")
    assertEqual(menuRows.rowsArea:getCurrentDrawState(), "table", "The leaderboard's rows area's draw state, a table's plate")
    assert(lines[1].isShaded ~= lines[2].isShaded and lines[1].isShaded == lines[3].isShaded,
           "every other leaderboard line is shaded")
    local fixedMenu = shownMenuRows().fixedMenu
    assertEqual(fixedMenu.menuItems[1].layoutRect.height, 44, "The height of the league filter")
    assertEqual(fixedMenu.menuItems[2].layoutRect.height, 44, "The height of the activity filter")
    assertEqual(roomBetweenFirstRows(fixedMenu), 4, "The room between the filters")
  end)
  logger.trace("passed test testThePlayersRowsAreOneLineAndTheLeaderboardATable")
end

-- Opening a player shows a card over the lobby: their name and the picture of their league with their rating, then a row per mode
-- they can be challenged to saying what it is and that picking it challenges them, the first selected, and a note on how
-- challenges work, leaving the lobby's rows as they were
local function testOpeningAPlayerShowsTheirChallengesOverTheLobby()
  withLobby(function(lobby)
    local data = lobbyDataWith({9001, 9002})
    setVersusRating(data, 9001, 1500)
    updateLobby(lobby, data)
    selectAndOpen("Player9001")
    assert(areChallengesShowing(lobby), "the player's challenges show over the lobby")
    local overlay = lobby.playersTab.challengeOverlay
    assert(overlay)
    assertEqual(overlay.nameLabel.text, "Player9001", "The name over the challenges")
    assertEqual(assert(assert(overlay.leagueRating).caption).label.text, "1500", "The rating over the challenges")
    assert(assert(overlay.leagueRating).picture ~= nil, "the league's picture shows beside the name")
    assertEqual(challengeTitles(lobby), loc("menu_versus") .. "," .. loc("menu_time_attack"), "The challenges")
    assertEqual(challengeLine(lobby, 1), loc("menu_versus_sub"), "The line under versus")
    assertEqual(challengeLine(lobby, 2), loc("menu_time_attack_2p_sub"), "The line under time attack")
    local action, badge = challengeAction(lobby, 1)
    assertEqual(action, loc("lb_challenge"), "What picking versus does")
    assert(badge and not badge.isDashed and not badge.isHighlighted, "challenging is drawn plain")
    assertEqual(overlay.note.shownText, loc("lb_challenge_note", "Player9001"), "The note under the challenges")
    assertEqual(overlay.menu.selectedIndex, 1, "The challenge selected, versus")
    assertEqual(rowTitles(), "Player9001,Player9002", "The lobby's rows under the challenges")
  end)
  logger.trace("passed test testOpeningAPlayerShowsTheirChallengesOverTheLobby")
end

-- A tap on a player gives the presses to their challenges, and they keep them as the lobby changes under them: down moves between
-- the modes, and left and right change no tab under them
local function testTappingAPlayerGivesTheirChallengesThePresses()
  withLobby(function(lobby)
    local menuRows = shownMenuRows()
    local tabIndex = assert(menuRows.tabs):getPickedIndex()
    local row = menuRows.menu.menuItems[select(2, rowTitled("Player9001"))]
    local x, y = row:getScreenPos()
    touchHandler:touch(x + 8, y + 8)
    touchHandler:release(x + 8, y + 8)
    settle()
    assert(areChallengesShowing(lobby), "a tap on the player shows their challenges")
    updateLobby(lobby, lobbyDataWith({9001, 9002, 9003}))
    settle()
    press(UIKeyPress.DOWN)
    assertEqual(assert(lobby.playersTab.challengeOverlay).menu.selectedIndex, 2, "The challenge selected after down, time attack")
    press(UIKeyPress.RIGHT)
    assertEqual(assert(menuRows.tabs):getPickedIndex(), tabIndex, "The tab picked after right over the challenges")
    assert(areChallengesShowing(lobby), "the challenges still show")
  end)
  logger.trace("passed test testTappingAPlayerGivesTheirChallengesThePresses")
end

-- Select on versus challenges the player, played modern, and the card stays, its row turning into the wait for them once the
-- server has the challenge
local function testSelectOnVersusChallengesThePlayerPlayedModern()
  withLobby(function(lobby, requests)
    local style = GAME.localPlayer.settings.style
    GAME.localPlayer.settings.style = GameModes.Styles.CLASSIC
    selectAndOpen("Player9001")
    press(UIKeyPress.SELECT)
    local args = lastRequest(requests, "challengePlayerById")
    local isModern = GAME.localPlayer.settings.style == GameModes.Styles.MODERN
    GAME.localPlayer.settings.style = style
    assert(args and args[1] == 9001 and args[2] == GameModes.IDs.TWO_PLAYER_VS, "select on versus challenges the player")
    assert(isModern and lastRequest(requests, "sendPlayerSettings"), "a challenge is played modern, which the server is told")
    assert(areChallengesShowing(lobby), "the challenges stay showing")
    local data = lobbyDataWith({9001, 9002})
    data.outgoingChallenges[9001] = {[GameModes.IDs.TWO_PLAYER_VS] = true}
    updateLobby(lobby, data)
    settle()
    assertEqual(challengeLine(lobby, 1), loc("lb_waiting_for", "Player9001"), "The line under versus once sent")
  end)
  logger.trace("passed test testSelectOnVersusChallengesThePlayerPlayedModern")
end

-- A challenge you sent says you wait for them and picking it cancels it
local function testSelectOnAChallengeSentWithdrawsIt()
  withLobby(function(lobby, requests)
    local data = lobbyDataWith({9001})
    data.outgoingChallenges[9001] = {[GameModes.IDs.TWO_PLAYER_TIME_ATTACK] = true}
    updateLobby(lobby, data)
    selectAndOpen("Player9001")
    local action, badge = challengeAction(lobby, 2)
    assertEqual(action, loc("lb_cancel"), "What picking the challenge sent does")
    assert(badge and badge.isDashed, "cancelling is drawn dashed")
    assertEqual(challengeLine(lobby, 2), loc("lb_waiting_for", "Player9001"), "The line under the challenge sent")
    assertEqual(challengeAction(lobby, 1), loc("lb_challenge"), "What picking the other mode does")
    press(UIKeyPress.DOWN)
    press(UIKeyPress.SELECT)
    local args = lastRequest(requests, "withdrawChallengeForId")
    assert(args and args[1] == 9001 and args[2] == GameModes.IDs.TWO_PLAYER_TIME_ATTACK, "select withdraws the challenge")
    assert(lastRequest(requests, "challengePlayerById") == nil, "and sends none")
  end)
  logger.trace("passed test testSelectOnAChallengeSentWithdrawsIt")
end

-- Their challenge arriving while the card shows turns its mode's row into theirs to accept, its line in the accent color
local function testAChallengeArrivingWhileOpenShowsThere()
  withLobby(function(lobby)
    selectAndOpen("Player9002")
    local data = lobbyDataWith({9001, 9002})
    data.incomingChallenges[9002] = {[GameModes.IDs.TWO_PLAYER_VS] = true}
    updateLobby(lobby, data)
    settle()
    assert(areChallengesShowing(lobby), "the player's challenges stay showing")
    local action, badge = challengeAction(lobby, 1)
    assertEqual(action, loc("lb_accept"), "What picking their challenge does")
    assert(badge and badge.isHighlighted, "accepting is drawn highlighted")
    assertEqual(challengeLine(lobby, 1), loc("lb_challenged_you", "Player9002"), "The line under their challenge")
    local line = assert(lobby.playersTab.challengeOverlay).menu.menuItems[1].subtitle
    assert(line.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.ACCENT), "their challenge's line is in the accent color")
  end)
  logger.trace("passed test testAChallengeArrivingWhileOpenShowsThere")
end

-- Accepting their challenge challenges them to the same mode back, which starts the match
local function testAcceptingChallengesThemToTheSameModeBack()
  withLobby(function(lobby, requests)
    local data = lobbyDataWith({9001})
    data.incomingChallenges[9001] = {[GameModes.IDs.TWO_PLAYER_TIME_ATTACK] = true}
    updateLobby(lobby, data)
    selectAndOpen("Player9001")
    press(UIKeyPress.DOWN)
    press(UIKeyPress.SELECT)
    local args = lastRequest(requests, "challengePlayerById")
    assert(args and args[1] == 9001 and args[2] == GameModes.IDs.TWO_PLAYER_TIME_ATTACK, "accepting challenges them back")
  end)
  logger.trace("passed test testAcceptingChallengesThemToTheSameModeBack")
end

-- The back arrow left of the name takes the card away, as a back does
local function testTheBackArrowClosesTheChallenges()
  withLobby(function(lobby)
    selectAndOpen("Player9001")
    assert(lobby.playersTab.challengeOverlay).backButton:onClick()
    settle()
    assert(not areChallengesShowing(lobby), "the back arrow takes the challenges away")
  end)
  logger.trace("passed test testTheBackArrowClosesTheChallenges")
end

-- The card shows how good your and their connections are only while one makes rollback likely, taking no room otherwise
local function testTheChallengesWarnWhileRollbackIsLikely()
  withLobby(function(lobby)
    selectAndOpen("Player9001")
    local warning = assert(lobby.playersTab.challengeOverlay).connectionWarning
    assert(not warning.isVisible and warning.layoutRules.floating, "no warning while the connections are fine")
    GAME.netClient.pingOf = function(_, publicId)
      if publicId == 9001 then
        return {average = ConnectionWarning.rollbackMilliseconds() + 1, jitter = 0}
      end
    end
    settle()
    local isWarningShown = warning.isVisible and not warning.layoutRules.floating
    GAME.netClient.pingOf = nil
    assert(isWarningShown, "the warning shows while their connection makes rollback likely")
  end)
  logger.trace("passed test testTheChallengesWarnWhileRollbackIsLikely")
end

-- On a phone held upright the card fits inside the screen with room at its edges and above the hints, as a menu page does
local function testTheChallengesFitAPhoneHeldUpright()
  withLobby(function(lobby)
    selectAndOpen("Player9001")
    local card = assert(lobby.playersTab.challengeOverlay).card
    local x, y = card:getScreenPos()
    local rect = card.layoutRect
    assert(x >= 12 and x + rect.width <= 378, "the card is across the screen inside its edges, at " .. x .. " " .. rect.width .. " wide")
    assert(y >= 12 and y + rect.height <= 844 - 12 - 48, "the card is above the hints, at " .. y .. " " .. rect.height .. " high")
  end, 390, 844)
  logger.trace("passed test testTheChallengesFitAPhoneHeldUpright")
end

local function testThePlayersChallengesCloseWhenTheyLeave()
  withLobby(function(lobby)
    selectAndOpen("Player9002")
    updateLobby(lobby, lobbyDataWith({9001}))
    settle()
    assertEqual(rowTitles(), "Player9001", "The rows once the player left")
    assert(not areChallengesShowing(lobby), "the player's challenges were taken away")
  end)
  logger.trace("passed test testThePlayersChallengesCloseWhenTheyLeave")
end

-- The player accepting a challenge goes into a room, which takes their card away without the cancel sound a back plays
local function testAChallengeAcceptedTakesTheCardAwayWithoutTheCancelSound()
  withLobby(function(lobby)
    selectAndOpen("Player9001")
    local lobbyData = lobbyDataWith({9001, 9002})
    lobbyData.players[9001].roomNumber = 3
    lobbyData.rooms[3] = room(3, {9001, 9003}, GameModes.IDs.TWO_PLAYER_VS)
    withSounds(function(sounds)
      updateLobby(lobby, lobbyData)
      settle()
      assert(not areChallengesShowing(lobby), "the card goes once the player is in a room")
      assertEqual(table.concat(sounds, ","), "", "The sounds played as the card went")
    end)
  end)
  logger.trace("passed test testAChallengeAcceptedTakesTheCardAwayWithoutTheCancelSound")
end

-- A back while a player's challenges show takes them away, leaving the player selected, and the next back leaves the lobby
local function testBackClosesAPlayersChallengesThenLeaves()
  withLobby(function(lobby, requests, stack)
    local home = stack.scenes[1]
    selectAndOpen("Player9001")

    press(UIKeyPress.BACK)

    assert(not areChallengesShowing(lobby), "back takes the challenges away")
    assertEqual(shownMenuRows().menu.selectedIndex, 1, "The row selected, the player's")
    assert(lastRequest(requests, "logout") == nil, "the first back doesn't leave")
    press(UIKeyPress.BACK)
    assert(stack:getActiveScene() == home and lastRequest(requests, "logout"), "the next back logs out and leaves")
  end)
  logger.trace("passed test testBackClosesAPlayersChallengesThenLeaves")
end

local function testSelectOnARoomSpectatesIt()
  withLobby(function(lobby, requests)
    local data = lobbyDataWith({})
    data.rooms[3] = room(3, {9003, 9004}, GameModes.IDs.TWO_PLAYER_VS)
    data.players[9003] = lobbyPlayer(9003, 3)
    data.players[9004] = lobbyPlayer(9004, 3)
    updateLobby(lobby, data)
    settle()
    goToRows()
    press(UIKeyPress.SELECT)
    local args = lastRequest(requests, "requestSpectate")
    assert(args and args[1] == 3, "select spectates the room")
  end)
  logger.trace("passed test testSelectOnARoomSpectatesIt")
end

local function testTheSinglePlayerTabRequestsItsRooms()
  withLobby(function(lobby, requests)
    local style = GAME.localPlayer.settings.style
    GAME.localPlayer.settings.style = GameModes.Styles.CLASSIC
    press(UIKeyPress.NEXT_PAGE)
    local titles = rowTitles()
    selectAndOpen(loc("menu_endless"))
    local endlessRoom = assert(lastRequest(requests, "requestRoom"))[1].name
    selectAndOpen(loc("menu_time_attack"))
    local timeAttackRoom = assert(lastRequest(requests, "requestRoom"))[1].name
    selectAndOpen(loc("menu_vs_yourself"))
    local vsSelfRoom = assert(lastRequest(requests, "requestRoom"))[1].name
    local isModern = GAME.localPlayer.settings.style == GameModes.Styles.MODERN
    GAME.localPlayer.settings.style = style
    assertEqual(titles, loc("menu_endless") .. "," .. loc("menu_time_attack") .. "," .. loc("menu_vs_yourself"), "The single player rows")
    assertEqual(endlessRoom, GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS).name, "Endless's room")
    assertEqual(timeAttackRoom, GameModes.getPreset(GameModes.IDs.ONE_PLAYER_TIME_ATTACK).name, "Time Attack's room")
    assertEqual(vsSelfRoom, GameModes.getPreset(GameModes.IDs.ONE_PLAYER_VS_SELF).name, "Vs Yourself's room")
    assert(isModern, "vs yourself plays modern")
  end)
  logger.trace("passed test testTheSinglePlayerTabRequestsItsRooms")
end

-- The leaderboard tab asks for the leaderboard when picked and opens on the player's own line, ranked and named as theirs
local function testTheLeaderboardTabAsksForItAndOpensOnYourLine()
  withLobby(function(lobby, requests)
    press(UIKeyPress.PREVIOUS_PAGE)
    local args = lastRequest(requests, "requestLeaderboard")
    assert(args and args[1] == GameModes.IDs.TWO_PLAYER_VS, "picking the leaderboard asks for versus's")
    assertEqual(shownMenuRows().menu.children[1].label.text, loc("lb_leaderboard_loading"), "The note until it arrives")
    assert(shownMenuRows().card ~= nil, "the column names show over the lines")
    showLeaderboard(lobby, leaderboardOf(40, 30))
    settle()
    local items = shownMenuRows().menu.menuItems
    local selected = items[shownMenuRows().menu.selectedIndex]
    assertEqual(#items, 40, "The rows of a short leaderboard, every line")
    assertEqual(selected.rankLabel.text, "30", "The rank of the line selected, the player's own")
    assertEqual(selected.title.text, "Ranked30", "The name on the player's own line")
    assert(selected.isOwn and not items[1].isOwn, "the player's own line, and only theirs, is highlighted")
    selected:setSelected(false)
    assertEqual(selected:getCurrentDrawState(), "own", "The draw state of the player's own line when not selected")
    assert(selected.title.textColor == Theme.getTextColor(Theme.TEXT_COLOR_NAMES.ACCENT), "the name on your line is in the accent color")
    selected:setSelected(true)
    assertEqual(selected.ratingLabel.text, "2970", "The rating on the player's own line")
    assertEqual(selected.layoutRect.height, 44, "The height of a line")
    assertEqual(#GAME.navigationStack.hintBar.hints, 2, "The hints on a line, tab and back, as a line opens nothing")
  end)
  logger.trace("passed test testTheLeaderboardTabAsksForItAndOpensOnYourLine")
end

-- A long leaderboard shows the lines around the selected one, and the ones around it as the selection nears the end of those
local function testALongLeaderboardShowsTheLinesAroundTheSelection()
  withLobby(function(lobby)
    press(UIKeyPress.PREVIOUS_PAGE)
    showLeaderboard(lobby, leaderboardOf(500, 200))
    settle()
    local menu = shownMenuRows().menu
    assertEqual(#menu.menuItems, 60, "The rows shown of a long leaderboard, 60 lines")
    assertEqual(menu.menuItems[menu.selectedIndex].rankLabel.text, "200", "The rank selected")
    local _, selectedY = menu.menuItems[menu.selectedIndex]:getScreenPos()
    local _, leagueRowY = shownMenuRows().fixedMenu.menuItems[1]:getScreenPos()
    local _, linesTop = menu:getScreenPos()
    assert(leagueRowY > 0 and leagueRowY < linesTop, "the league row shows over the lines")
    goToRows()
    for _ = 1, 25 do
      press(UIKeyPress.DOWN)
    end
    local selected = menu.menuItems[menu.selectedIndex]
    local _, movedY = selected:getScreenPos()
    assertEqual(selected.rankLabel.text, "225", "The rank selected after going down 25 lines")
    assert(menu.menuItems[menu.selectedIndex + 10] ~= nil, "lines show past the selected one again")
    assert(movedY >= selectedY, "the selected line stays where it is on the screen or below")
    local _, movedLeagueRowY = shownMenuRows().fixedMenu.menuItems[1]:getScreenPos()
    assertEqual(movedLeagueRowY, leagueRowY, "The league row's top after the lines scrolled, where it was")
  end)
  logger.trace("passed test testALongLeaderboardShowsTheLinesAroundTheSelection")
end

-- Scrolling a long leaderboard by a touch or the wheel shows the lines scrolled to, both ways, not only the ones first shown
local function testScrollingALongLeaderboardShowsTheLinesScrolledTo()
  withLobby(function(lobby)
    press(UIKeyPress.PREVIOUS_PAGE)
    showLeaderboard(lobby, leaderboardOf(500, 200))
    settle()
    local menu = shownMenuRows().menu
    for _ = 1, 40 do
      menu:scrollBy(0, -5 * Layout.TOUCH_TARGET_SIZE)
      settle()
    end
    local lastRank = tonumber(menu.menuItems[#menu.menuItems].rankLabel.text)
    assert(lastRank >= 400, "scrolling 200 lines down shows the lines there, the last shown being rank " .. lastRank)
    for _ = 1, 80 do
      menu:scrollBy(0, 5 * Layout.TOUCH_TARGET_SIZE)
      settle()
    end
    assertEqual(menu.menuItems[1].rankLabel.text, "1", "The first rank shown after scrolling back to the top")
  end)
  logger.trace("passed test testScrollingALongLeaderboardShowsTheLinesScrolledTo")
end

local function testBackOnOnlineLogsOutAndLeaves()
  withLobby(function(_, requests, stack)
    local home = stack.scenes[1]
    withSounds(function(sounds)
      press(UIKeyPress.BACK)
      assertEqual(table.concat(sounds, ","), "cancel", "The sounds back played")
    end)
    assert(stack:getActiveScene() == home and lastRequest(requests, "logout"), "back logs out and leaves")
  end)
  logger.trace("passed test testBackOnOnlineLogsOutAndLeaves")
end

-- Picking a league shows its lines from the first, or, in your own league, centers your line on the screen, selected
local function testPickingALeagueShowsItsFirstLineOrYours()
  withLobby(function(lobby)
    press(UIKeyPress.PREVIOUS_PAGE)
    local leaderboard = leaderboardOf(500, 200)
    for rank, player in ipairs(leaderboard) do
      assert(player:getRating(GameModes.IDs.TWO_PLAYER_VS)).rating = 3000 - rank * 3
    end
    showLeaderboard(lobby, leaderboard)
    settle()
    local menuRows = shownMenuRows()
    local menu = menuRows.menu
    local picker = menuRows.fixedMenu.menuItems[1].picker
    assertEqual(picker.label.text, "Grandmaster", "The league picked, yours")

    picker:pick(3)
    settle()
    local _, scrollY = menu:getFlowOffset()
    assertEqual(picker.label.text, "Diamond", "The league picked")
    assertEqual(menu.menuItems[1].rankLabel.text, "326", "The first line of Diamond, rank 326")
    assert(scrollY == 0 and menu.selectedIndex == 1, "another league shows from its first line, selected")

    picker:pick(2)
    settle()
    local own = menu.menuItems[menu.selectedIndex]
    local _, ownY = own:getScreenPos()
    local _, menuY = menu:getScreenPos()
    local offCenter = ownY + own.layoutRect.height / 2 - (menuY + menu.layoutRect.height / 2)
    assertEqual(own.rankLabel.text, "200", "The line selected in your league, yours")
    assert(math.abs(offCenter) <= 2, "your line is in the middle of the screen, off by " .. offCenter)
  end)
  logger.trace("passed test testPickingALeagueShowsItsFirstLineOrYours")
end

-- Returns a leaderboard of the players, best first, each with the day of their last ranked game: Ace's today, Brook's 90 days
-- ago, Cove's 91, Dale's 3, and none for the third, yours
---@return OnlinePlayer[]
local function leaderboardOfLeagues()
  return {
    rankedPlayer("Ace", 2100, 101, lastRankedGameDate(0)),
    rankedPlayer("Brook", 1800, 102, lastRankedGameDate(90)),
    rankedPlayer("Me", 1790, GAME.localPlayer.publicId),
    rankedPlayer("Cove", 1760, 104, lastRankedGameDate(91)),
    rankedPlayer("Dale", 1500, 105, lastRankedGameDate(3)),
  }
end

---@return string # the names and ranks on the leaderboard's lines
local function leaderboardLines()
  local lines = {}
  for _, item in ipairs(shownMenuRows().menu.menuItems) do
    lines[#lines + 1] = item.rankLabel.text .. " " .. item.title.text
  end
  return table.concat(lines, ",")
end

-- The leaderboard opens on the players of your league who played a ranked game in the last 90 days, ranked among every league's
-- who did; its days row picks other days, which the config keeps, and its league row another league or every one
local function testTheLeaderboardShowsYourLeaguesPlayersOfTheLastDays()
  local activeDays = config.leaderboardActiveDays
  config.leaderboardActiveDays = 90
  withLobby(function(lobby)
    press(UIKeyPress.PREVIOUS_PAGE)
    showLeaderboard(lobby, leaderboardOfLeagues())
    settle()
    local you = "Me"
    assertEqual(leaderboardLines(), "2 Brook,3 " .. you, "The lines of your league's active players")
    local fixedMenu = shownMenuRows().fixedMenu
    assertEqual(fixedMenu.menuItems[1].picker.label.text, "Diamond", "The league picked, yours")

    press(UIKeyPress.DOWN)
    assertEqual(shownMenuRows().focusedPart, shownMenuRows().fixedMenu, "The part down from the tabs reaches, the filters")
    press(UIKeyPress.DOWN)
    local days = fixedMenu.menuItems[2].picker
    assertEqual(days.label.text, loc("lb_last_days", 90), "The days picked")
    days:pick(5)
    settle()
    assertEqual(leaderboardLines(), "2 Brook,3 " .. you .. ",4 Cove", "The lines of any time, with Cove's of 91 days ago")
    assert(config.leaderboardActiveDays == 0, "the config keeps the days")
    days:pick(1)
    settle()
    assertEqual(leaderboardLines(), "2 " .. you, "The lines of the last 7 days, ranked after Ace of today")
    assertEqual(fixedMenu.selectedIndex, 2, "The filter selected, still the days")

    fixedMenu.menuItems[1].picker:pick(1)
    settle()
    assertEqual(leaderboardLines(), "1 Ace,2 " .. you .. ",3 Dale", "The lines of every league of the last 7 days")
  end)
  config.leaderboardActiveDays = activeDays
  logger.trace("passed test testTheLeaderboardShowsYourLeaguesPlayersOfTheLastDays")
end

-- The filters show before the server sent the leaderboard; one picked by then applies to the leaderboard once it arrives
local function testAFilterPickedWhileTheLeaderboardLoadsAppliesOnceItArrives()
  local activeDays = config.leaderboardActiveDays
  config.leaderboardActiveDays = 90
  withLobby(function(lobby)
    press(UIKeyPress.PREVIOUS_PAGE)
    shownMenuRows().fixedMenu.menuItems[1].picker:pick(2)
    settle()
    assertEqual(shownMenuRows().menu.children[1].label.text, loc("lb_leaderboard_loading"), "The note until the leaderboard arrives")

    showLeaderboard(lobby, leaderboardOfLeagues())
    settle()
    assertEqual(leaderboardLines(), "1 Ace", "The lines of the highest league, the one picked")
  end)
  config.leaderboardActiveDays = activeDays
  logger.trace("passed test testAFilterPickedWhileTheLeaderboardLoadsAppliesOnceItArrives")
end

-- A leaderboard line shows the picture of the player's league beside their name, the lowest league's too
local function testALeaderboardLineShowsThePlayersLeague()
  withLobby(function(lobby)
    press(UIKeyPress.PREVIOUS_PAGE)
    local leaderboard = leaderboardOfLeagues()
    leaderboard[#leaderboard + 1] = rankedPlayer("Newt", 0, 106, lastRankedGameDate(1))
    showLeaderboard(lobby, leaderboard)
    shownMenuRows().fixedMenu.menuItems[1].picker:pick(1)
    settle()
    local items = shownMenuRows().menu.menuItems
    assert(items[1].leaguePicture.image == GAME.theme:loadMenuImage("leagues/Grandmaster"), "a 2100 rating shows Grandmaster's")
    assert(items[4].leaguePicture.image == GAME.theme:loadMenuImage("leagues/Gold"), "a 1500 rating shows Gold's")
    assert(items[5].leaguePicture.image == GAME.theme:loadMenuImage("leagues/Copper"), "a 0 rating shows Copper's")
  end)
  logger.trace("passed test testALeaderboardLineShowsThePlayersLeague")
end

-- A server that sent no league ladder leaves the leagues unknown: the leaderboard shows every player without a league row, and no
-- line shows a league picture, keeping its room so the names line up. A leaderboard from a server that sent one picks among its
-- leagues.
local function testWithoutALeagueLadderTheLeaderboardShowsEveryLeague()
  local activeDays = config.leaderboardActiveDays
  config.leaderboardActiveDays = 90
  withLobby(function(lobby)
    GAME.netClient.leagueLadder = nil
    press(UIKeyPress.PREVIOUS_PAGE)
    showLeaderboard(lobby, leaderboardOfLeagues())
    settle()
    assertEqual(leaderboardLines(), "1 Ace,2 Brook,3 Me,4 Dale",
                "The lines of every league's active players")
    assertEqual(#shownMenuRows().shownFixedRows, 1, "The filters without a ladder, the days row alone")
    assertEqual(shownMenuRows().shownFixedRows[1].title, loc("lb_last_ranked_game"), "The filter without a ladder")
    local items = shownMenuRows().menu.menuItems
    assert(items[1].leaguePicture == nil, "a line shows no league picture")
    assertEqual(items[1].title.layoutRect.x, items[2].title.layoutRect.x, "The left of the names")

    GAME.netClient.leagueLadder = LEAGUE_LADDER
    showLeaderboard(lobby, leaderboardOfLeagues())
    settle()
    local picker = shownMenuRows().fixedMenu.menuItems[1].picker
    assertEqual(#picker.choices, 6, "The league row's choices with a ladder, every league and the ladder's 5")
    assertEqual(picker.label.text, "Diamond", "The league picked, yours")
  end)
  config.leaderboardActiveDays = activeDays
  logger.trace("passed test testWithoutALeagueLadderTheLeaderboardShowsEveryLeague")
end

-- A dropped connection takes a player's challenges away, as the login may not find them in the lobby, so a confirm sends nothing
local function testADroppedConnectionTakesAPlayersChallengesAway()
  withLobby(function(lobby, requests)
    selectAndOpen("Player9001")
    GAME.netClient.state = NetClient.STATES.LOGIN
    settle()

    press(UIKeyPress.SELECT)

    assert(not areChallengesShowing(lobby), "logging in again takes the challenges away")
    assert(lastRequest(requests, "challengePlayerById") == nil, "a confirm while logging in sends no challenge")
    GAME.netClient.state = NetClient.STATES.ONLINE
  end)
  logger.trace("passed test testADroppedConnectionTakesAPlayersChallengesAway")
end

-- While logging in the note over the players says how far it got, and the lobby takes no presses or touches
local function testTheLobbyShowsTheLoginAndTakesNothingWhileLoggingIn()
  withLobbyInState(NetClient.STATES.LOGIN, function(lobby)
    settle()
    assertEqual(shownMenuRows().menu.children[1].label.text, "Logging in", "The note while logging in")
    press(UIKeyPress.NEXT_PAGE)
    assertEqual(assert(lobby.menuRows.tabs):getPickedIndex(), 1, "The tab picked after a press for the next one while logging in")
    local row = shownMenuRows().menu.menuItems[select(2, rowTitled("Player9001"))]
    local x, y = row:getScreenPos()
    touchHandler:touch(x + 8, y + 8)
    touchHandler:release(x + 8, y + 8)
    settle()
    assert(not areChallengesShowing(lobby), "a tap on a player while logging in shows nothing")
    GAME.netClient.state = NetClient.STATES.ONLINE
    settle()
    press(UIKeyPress.NEXT_PAGE)
    assertEqual(assert(lobby.menuRows.tabs):getPickedIndex(), 2, "The tab picked after a press for the next one once logged in")
  end)
  logger.trace("passed test testTheLobbyShowsTheLoginAndTakesNothingWhileLoggingIn")
end

-- The wait for a restarting server can take minutes, so the tab with the note on it shows, whichever was open
local function testTheLobbyShowsTheNoteWhileTheServerRestarts()
  withLobby(function(lobby)
    local tabs = assert(lobby.menuRows.tabs)
    press(UIKeyPress.PREVIOUS_PAGE)
    assertEqual(tabs:getPickedIndex(), 3, "The tab picked before the restart")
    local client = GAME.netClient
    local loginRoutine = client.loginRoutine
    client.loginRoutine = LoginRoutine(client.tcpClient, "127.0.0.1", 49569, true)
    client.loginRoutine.isServerRestarting = true
    client.state, client.loginState = NetClient.STATES.LOGIN, "Restarting"
    settle()
    assertEqual(tabs:getPickedIndex(), 1, "The tab picked while the server restarts")
    assertEqual(shownMenuRows().menu.children[1].label.text, "Restarting", "The note while the server restarts")
    client.loginRoutine = loginRoutine
  end)
  logger.trace("passed test testTheLobbyShowsTheNoteWhileTheServerRestarts")
end

local function testTheTabsThatStartGamesSayWhenNoNewRoomsCanOpen()
  withLobby(function(lobby)
    local lobbyData = lobbyDataWith({9001, 9002})
    lobbyData.isClosedToNewRooms = true
    updateLobby(lobby, lobbyData)
    settle()
    assertEqual(shownMenuRows().menu.children[1].label.text, loc("lb_no_new_rooms"), "The players tab's note")
    press(UIKeyPress.NEXT_PAGE)
    assertEqual(shownMenuRows().menu.children[1].label.text, loc("lb_no_new_rooms"), "The single player tab's note")
    updateLobby(lobby, lobbyDataWith({9001, 9002}))
    settle()
    assertEqual(#shownMenuRows().headings, 0, "The single player tab's notes once rooms can open again")
  end)
  logger.trace("passed test testTheTabsThatStartGamesSayWhenNoNewRoomsCanOpen")
end

-- Back while logging in, a press or a tap on the back arrow, gives up the login and leaves the lobby
local function testBackWhileLoggingInLogsOutAndLeaves()
  for _, how in ipairs({"press", "tap"}) do
    withLobbyInState(NetClient.STATES.LOGIN, function(_, requests, stack)
      local home = stack.scenes[1]
      if how == "press" then
        press(UIKeyPress.BACK)
      else
        local backButton = shownPage().topBar.backButton
        local x, y = backButton:getScreenPos()
        touchHandler:touch(x + 8, y + 8)
        touchHandler:release(x + 8, y + 8)
        settle()
      end
      assert(stack.scenes[#stack.scenes] == home and lastRequest(requests, "logout"), "a " .. how .. " of back while logging in logs out and leaves")
    end)
  end
  logger.trace("passed test testBackWhileLoggingInLogsOutAndLeaves")
end

-- A failed login leaves the lobby with its reason, even from a player's challenges
local function testAFailedLoginLeavesWithItsReason()
  withLobby(function(lobby, _, stack)
    local home = stack.scenes[1]
    selectAndOpen("Player9001")
    lobby:onLoginFinish({loggedIn = false, message = "Error: name is taken"})
    local transition = stack.transition
    assert(transition ~= nil and stack.scenes[#stack.scenes] == home, "a failed login leaves the lobby with a message")
    assert(TestScreen.findLabel(transition.uiRoot, "Error: name is taken"), "the reason is shown as the login wrote it")
  end)
  logger.trace("passed test testAFailedLoginLeavesWithItsReason")
end

-- A client the server logged out, since its account logged in on another computer, leaves the lobby and everything over it
local function testALogoutByTheServerLeavesSayingWhy()
  withLobby(function(_, requests, stack)
    local home = stack.scenes[1]
    selectAndOpen("Player9001")
    GAME.netClient:emitSignal("loggedOutByServer")
    local transition = stack.transition
    assert(transition ~= nil and stack.scenes[#stack.scenes] == home, "the lobby is left with a message")
    assert(TestScreen.findLabel(transition.uiRoot, loc("lb_logged_in_elsewhere")), "the message says why")
    assert(lastRequest(requests, "login") == nil, "it doesn't log in again")
  end)
  logger.trace("passed test testALogoutByTheServerLeavesSayingWhy")
end

local function testADroppedConnectionLogsInAgain()
  withLobby(function(lobby, requests)
    lobby:onDisconnect(false)
    settle()
    local login = lastRequest(requests, "login")
    assert(login, "a dropped connection logs in again")
    assertEqual(login[3], true, "Whether the login is a reconnect")
    requests[#requests] = nil
    lobby:onDisconnect(true)
    settle()
    assert(lastRequest(requests, "login") == nil, "leaving the lobby doesn't")
  end)
  logger.trace("passed test testADroppedConnectionLogsInAgain")
end

-- A lobby that was left hears nothing from the server, so a failed login in the next lobby leaves only that one
local function testALobbyLeftHearsNothingFromTheServer()
  withLobby(function(lobby, _, stack)
    local home = stack.scenes[1]
    press(UIKeyPress.BACK)
    local nextLobby = LobbyScene({})
    stack:push(nextLobby)
    settle()

    GAME.netClient:emitSignal("loginFinished", {loggedIn = false, message = "Error: name is taken"})

    GAME.netClient:disconnectSubscriber(nextLobby)
    assert(lobby ~= nextLobby and stack.scenes[#stack.scenes] == home, "the failed login left the next lobby for Home")
  end)
  logger.trace("passed test testALobbyLeftHearsNothingFromTheServer")
end

-- The client clears its lobby data when the connection drops, and the lobby stays up to log in again; until the
-- server's next lobby state arrives, a click on a player the lobby still showed went to a player the data no longer had
local function testTheLobbyDropsItsPlayersWhenTheClientClearsItsLobbyData()
  withLobby(function(lobby)
    assert(rowTitles():find("Player9002", 1, true), "the lobby should list player 9002")

    GAME.netClient:disconnect(true)
    settle()

    assert(not rowTitles():find("Player9002", 1, true), "the lobby should stop listing players the client no longer has data for")
  end)
  logger.trace("passed test testTheLobbyDropsItsPlayersWhenTheClientClearsItsLobbyData")
end

testTheLobbyIsTabsOfPlayersSinglePlayerAndTheLeaderboard()
testTheTabsTakeThePressesUntilDownAndAgainOnUpFromTheFirstRow()
testThePlayersTabListsTheOthersByRatingThenTheRoomsUnderAHeading()
testTheFreeForAllRoomIsNotUnderTheRoomsToWatch()
testAPlayingRoomsLineShowsItsTimeGoingOn()
testARoomsLineShowsItsPlayersRatingsInItsMode()
testASelectedRoomStaysSelectedWhenTheLobbyChanges()
testThePlayersNoteIsTheWelcomeThenWhatToDo()
testAPlayersRowShowsTheirChallenge()
testAPlayersRowShowsTheirLeague()
testTheShineSweepsAcrossARating()
testYourOwnRowIsHighlightedAndNeverSelected()
testThePlayersRowsAreOneLineAndTheLeaderboardATable()
testOpeningAPlayerShowsTheirChallengesOverTheLobby()
testTappingAPlayerGivesTheirChallengesThePresses()
testSelectOnVersusChallengesThePlayerPlayedModern()
testSelectOnAChallengeSentWithdrawsIt()
testAChallengeArrivingWhileOpenShowsThere()
testAcceptingChallengesThemToTheSameModeBack()
testTheBackArrowClosesTheChallenges()
testTheChallengesWarnWhileRollbackIsLikely()
testTheChallengesFitAPhoneHeldUpright()
testThePlayersChallengesCloseWhenTheyLeave()
testAChallengeAcceptedTakesTheCardAwayWithoutTheCancelSound()
testBackClosesAPlayersChallengesThenLeaves()
testSelectOnARoomSpectatesIt()
testTheSinglePlayerTabRequestsItsRooms()
testTheLeaderboardTabAsksForItAndOpensOnYourLine()
testALongLeaderboardShowsTheLinesAroundTheSelection()
testScrollingALongLeaderboardShowsTheLinesScrolledTo()
testPickingALeagueShowsItsFirstLineOrYours()
testTheLeaderboardShowsYourLeaguesPlayersOfTheLastDays()
testAFilterPickedWhileTheLeaderboardLoadsAppliesOnceItArrives()
testALeaderboardLineShowsThePlayersLeague()
testWithoutALeagueLadderTheLeaderboardShowsEveryLeague()
testBackOnOnlineLogsOutAndLeaves()
testADroppedConnectionTakesAPlayersChallengesAway()
testTheLobbyShowsTheLoginAndTakesNothingWhileLoggingIn()
testTheLobbyShowsTheNoteWhileTheServerRestarts()
testTheTabsThatStartGamesSayWhenNoNewRoomsCanOpen()
testBackWhileLoggingInLogsOutAndLeaves()
testAFailedLoginLeavesWithItsReason()
testALogoutByTheServerLeavesSayingWhy()
testADroppedConnectionLogsInAgain()
testALobbyLeftHearsNothingFromTheServer()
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
  test(lobby, navigationStack, function()
    return logins
  end)
  GAME.netClient.login = nil
  GAME.netClient.state = savedState
  GAME.netClient.loginTime = savedLoginTime
  GAME.netClient:disconnectSubscriber(lobby)
  GAME.navigationStack = savedNavigationStack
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
