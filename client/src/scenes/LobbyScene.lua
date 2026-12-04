local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local logger = require("common.lib.logger")
local util = require("common.lib.util")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local GameModes = require("common.data.GameModes")
local tableUtils = require("common.lib.tableUtils")
local InputSource = require("client.src.input.InputSource")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local LOBBY_MENU_WIDTH = 300
local LOBBY_MENU_HEIGHT = 540
-- the gap between a player's button and the line to their challenge menu, and between the line and the menu
local SUB_MENU_LINE_GAP = 8
local SUB_MENU_BUTTON_RULES = {sizing = {horizontal = Layout.fixed(120)}}

---@param publicId PublicPlayerID
---@return string # the layout id of the player's button, which their challenge menu is pinned to
local function playerButtonId(publicId)
  return "lobbyPlayer" .. publicId
end

-- expects a serverIp and serverPort as a param (unless already set in GAME.connected_server_ip & GAME.connected_server_port respectively)
---@class LobbyScene : Scene
---@field lobbyMenu ScrollMenu
---@field lobbyMessage Label
---@field playerSubMenuConnectionWarning ConnectionWarning? beside the challenge menu while it is open
---@field playerSubMenuButton Button? the player's button the open challenge menu is beside
---@field isReconnectPending boolean? if the connection dropped unintentionally and the lobby logs back in on its next update
local LobbyScene = class(
function(self, sceneParams)
  self.music = {"main"}

  self.leaderboard = ui.Leaderboard({isVisible = false, layoutRules = {floating = Layout.floatAt("centerCenter", 200)}})
  self.lobbyMessage = ui.Label.createBody({text = "lb_select_player"})
  self.loginStateLabel = ui.Label.createBody({text = loc("lb_login"), translate = false})
  self.backgroundImg = themes[config.theme].images.bg_main
  self.lobbyMenu = nil
  self.lobbyMenuXoffsetMap = {
    [true] = -200,
    [false] = 0
  }

  self:load(sceneParams)
end, Scene)

LobbyScene.name = "LobbyScene"

----------
-- exit --
----------

local function exitMenu(backButton)
  backButton:playCancelSfx()
  GAME.netClient:logout()
  GAME.navigationStack:pop()
end

-------------
-- startup --
-------------

function LobbyScene:load(sceneParams)
  if not GAME.netClient:isConnected() and sceneParams.serverIp then
    GAME.netClient:login(sceneParams.serverIp, sceneParams.serverPort)
  end

  GAME.netClient:connectSignal("lobbyStateV2Update", self, self.onLobbyStateUpdate)
  GAME.netClient:connectSignal("clientDisconnected", self, self.onDisconnect)
  GAME.netClient:connectSignal("leaderboardUpdate", self.leaderboard, self.leaderboard.updateData)
  GAME.netClient:connectSignal("loginFinished", self, self.onLoginFinish)

  self:initLobbyMenu()
  self.uiRoot:addChild(self.leaderboard)
end

function LobbyScene:initLobbyMenu()
  self.lobbyMenuWidth = 140
  local buttonRules = {sizing = {horizontal = Layout.fixed(self.lobbyMenuWidth)}}
  self.onePlayerEndlessButton = ui.TextButton({
    label = ui.Label.createBody({text = "mm_1_endless"}),
    layoutRules = buttonRules,
    onClick = function()
      GAME.netClient:requestRoom(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS))
    end
  })
  self.onePlayerTimeAttackButton = ui.TextButton({
    label = ui.Label.createBody({text = "mm_1_time"}),
    layoutRules = buttonRules,
    onClick = function()
      GAME.netClient:requestRoom(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_TIME_ATTACK))
    end
  })
  self.onePlayerVsButton = ui.TextButton({
    label = ui.Label.createBody({text = "mm_1_vs"}),
    layoutRules = buttonRules,
    onClick = function()
      if GAME.localPlayer.settings.style ~= GameModes.Styles.MODERN then
        GAME.localPlayer:setStyle(GameModes.Styles.MODERN)
        GAME.netClient:sendPlayerSettings(GAME.localPlayer)
      end
      GAME.netClient:requestRoom(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_VS_SELF))
    end
  })
  self.leaderboardToggleLabel = ui.Label.createBody({text = "lb_show_board"})
  self.showLeaderboardButton = ui.TextButton({
    label = self.leaderboardToggleLabel,
    layoutRules = buttonRules,
    onClick = function()
      self:toggleLeaderboard()
    end
  })
  self.backButton = ui.TextButton({
    label = ui.Label.createBody({text = "lb_back"}),
    layoutRules = buttonRules,
    onClick = exitMenu
  })

  self.roomPanel = ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(300, 540), floating = Layout.floatAt("centerCenter", 440)},
    isVisible = false
  })

  self.roomInfo = ui.Label.createBody({
    text = "",
    translate = false,
  })

  self.roomTimer = ui.Label.createBody({
    text = "00:00",
    translate = false,
    layoutRules = {floating = Layout.floatAt("leftTop", 0, GraphicsUtil.fontSize * 4)}
  })

  self.roomPanel:addChild(self.roomInfo)
  self.roomPanel:addChild(self.roomTimer)

  self.lobbyMenuStartingUp = true
  self.lobbyMenu = ui.ScrollMenu({
    layoutRules = {
      sizing = Layout.fixedSize(LOBBY_MENU_WIDTH, LOBBY_MENU_HEIGHT),
      floating = Layout.floatAt("centerCenter", self.lobbyMenuXoffsetMap[false])
    }
  })

  -- a select or a back on the leaderboard closes it
  self.leaderboard.back = function()
    self:closeLeaderboard()
  end

  self.uiRoot:addChild(self.lobbyMenu)
  self.uiRoot:focusChild(self.lobbyMenu, InputSource.anyPlayer)
  self.uiRoot:addChild(self.roomPanel)
end

-----------------
-- leaderboard --
-----------------

function LobbyScene:toggleLeaderboard()
  if self.leaderboard.isVisible then
    self:closeLeaderboard()
  else
    self:openLeaderboard()
  end
end

-- Shows the leaderboard beside the lobby menu and focuses it
function LobbyScene:openLeaderboard()
  if self.playerSubMenu then
    self:closePlayerSubMenu()
  end
  GAME.netClient:requestLeaderboard(GameModes.IDs.TWO_PLAYER_VS)
  self.uiRoot:focusChild(self.leaderboard, InputSource.anyPlayer)
  self:setLeaderboardVisible(true)
end

-- Hides the leaderboard and focuses the lobby menu
function LobbyScene:closeLeaderboard()
  self.uiRoot:focusChild(self.lobbyMenu, InputSource.anyPlayer)
  self:setLeaderboardVisible(false)
end

-- Shows or hides the leaderboard and moves the lobby menu aside for it
---@param isVisible boolean
function LobbyScene:setLeaderboardVisible(isVisible)
  self:playMoveSfx()
  self.leaderboardToggleLabel:setText(isVisible and "lb_hide_board" or "lb_show_board")
  self.leaderboard:setVisibility(isVisible)
  self.lobbyMenu:setLayoutRule("floating", Layout.floatAt("centerCenter", self.lobbyMenuXoffsetMap[isVisible]))
end

--------------------------------
-- Processing server messages --
--------------------------------

-- sends a challenge for the opponent with that id
---@param publicId PublicPlayerID
---@param gameModeId GameModeID
function LobbyScene:requestGameFunction(publicId, gameModeId)
  return function()
    if GAME.localPlayer.settings.style ~= GameModes.Styles.MODERN then
      GAME.localPlayer:setStyle(GameModes.Styles.MODERN)
      GAME.netClient:sendPlayerSettings(GAME.localPlayer)
    end
    GAME.netClient:challengePlayerById(publicId, gameModeId)
    self:playValidationSfx()
  end
end

-- requests to spectate the specified room
---@param room LobbyRoomV2
---@return function
function LobbyScene:requestSpectateFunction(room)
  return function()
    GAME.netClient:requestSpectate(room.roomNumber)
    self:playValidationSfx()
  end
end

---@param publicId PublicPlayerID
---@param gameModeId GameModeID?
---@return string
function LobbyScene.getPlayerNameWithRating(publicId, gameModeId)
  local player = GAME.netClient.lobbyDataV2.players[publicId]

  if not player then
    logger.warn("Tried to get rating for unknown player id " .. publicId)
    return tostring(publicId)
  else
    gameModeId = gameModeId or GameModes.IDs.TWO_PLAYER_VS
    if player.ratings[gameModeId] then
      return player.name .. " (" .. player.ratings[gameModeId] .. ")"
    else
      return player.name
    end
  end
end

---@param gameModeChallengeState table<GameModeID, boolean>
local function challengeActive(gameModeChallengeState)
  for gameMode, challenging in pairs(gameModeChallengeState) do
    if challenging then
      return true
    end
  end
  return false
end

---@param personalizedLobbyData PersonalizedLobbyDataV2
function LobbyScene:createPlayerButtons(personalizedLobbyData)
  local playerButtons = {}

  for publicId, player in pairs(personalizedLobbyData.players) do
    local isLocalPlayer = (publicId == GAME.localPlayer.publicId)
    local hasRoom = not not player.roomNumber
    if not isLocalPlayer and not hasRoom then
      local playerName
      if personalizedLobbyData.incomingChallenges[publicId] and challengeActive(personalizedLobbyData.incomingChallenges[publicId]) then
        playerName = LobbyScene.getPlayerNameWithRating(publicId) .. " " .. loc("lb_received")
      elseif personalizedLobbyData.outgoingChallenges[publicId] and challengeActive(personalizedLobbyData.outgoingChallenges[publicId]) then
        playerName = LobbyScene.getPlayerNameWithRating(publicId) .. " " .. loc("lb_request")
      else
        playerName = LobbyScene.getPlayerNameWithRating(publicId)
      end

      local button = ui.TextButton({
        label = ui.Label.createBody({text = playerName, translate = false}),
        layoutRules = {id = playerButtonId(publicId), sizing = {horizontal = Layout.fixed(self.lobbyMenuWidth)}},
        onClick =
          function(button)
            self:openPlayerSubMenu(publicId, button)
            self:playValidationSfx()
          end
        })
      button.lobbyType = "player"
      button.player = player
      playerButtons[#playerButtons+1] = button
    end
  end

  table.sort(playerButtons, function(a, b)
    -- a more sensible order could be login time or idle status but the server does not track those at the moment
    -- but we need a consistent order
    return a.player.publicId < b.player.publicId
  end)

  return playerButtons
end

---@param personalizedLobbyData PersonalizedLobbyDataV2
function LobbyScene:createRoomButtons(personalizedLobbyData)
  local roomButtons = {}

  for _, room in pairs(personalizedLobbyData.rooms) do
    ---@type table<integer, string>
    local playerStrings = {}
    for i, playerId in ipairs(room.players) do
      playerStrings[i] = LobbyScene.getPlayerNameWithRating(playerId, room.gameModeId)
    end

    local roomName

    if #room.players == 1 then
      roomName = loc("lb_spectate") .. " " .. playerStrings[1] .. " (" .. room.state .. ")"
    else
      roomName = loc("lb_spectate") .. "\n" .. playerStrings[1] .. "\nvs\n" .. playerStrings[2] .. "\n(" .. room.state .. ")"
    end

    local icon
    if room.gameModeId == GameModes.IDs.TWO_PLAYER_VS or room.gameModeId == GameModes.IDs.ONE_PLAYER_VS_SELF then
      icon = GAME.theme:getFightImage()
    elseif room.gameModeId == GameModes.IDs.TWO_PLAYER_TIME_ATTACK or room.gameModeId == GameModes.IDs.ONE_PLAYER_TIME_ATTACK then
      icon = GAME.theme:getStopwatchImage()
    elseif room.gameModeId == GameModes.IDs.ONE_PLAYER_ENDLESS then
      icon = GAME.theme:getEndlessImage()
    else
      icon = GAME.theme:chainImage(0)
    end

    local button = ui.IconTextButton({
      label = ui.Label.createBody({text = roomName, translate = false, wrapWidth = LOBBY_MENU_WIDTH - 19}),
      iconSize = 16,
      icon = icon,
      layoutRules = {sizing = {horizontal = Layout.fixed(self.lobbyMenuWidth)}},
      onClick = self:requestSpectateFunction(room)
    })
    button.lobbyType = "room"
    button.room = room
    roomButtons[#roomButtons+1] = button
  end

  table.sort(roomButtons, function(a, b)
    return a.room.roomNumber < b.room.roomNumber
  end)

  return roomButtons
end

---@param playerId PublicPlayerID
---@param button Button the button the click that opens this submenu originated from
function LobbyScene:openPlayerSubMenu(playerId, button)
  if self.playerSubMenu then
    self:closePlayerSubMenu()
  end
  if self.leaderboard.isVisible then
    self:closeLeaderboard()
  end

  local lobbyDataV2 = GAME.netClient.lobbyDataV2

  -- beside the player's button, following it when the list is rebuilt
  local subMenu = ui.ScrollMenu({
    padding = 0,
    childGap = 8,
    layoutRules = {
      id = "playerSubMenu",
      sizing = Layout.fixedSize(120, 88),
      floating = {
        attachTo = "element",
        parentId = playerButtonId(playerId),
        offset = {x = LOBBY_MENU_WIDTH + SUB_MENU_LINE_GAP},
      },
    },
  })

  subMenu.playerId = playerId

  local vsButton = ui.LobbyChallengeButton({
    gameModeId = GameModes.IDs.TWO_PLAYER_VS,
    iconSize = 16,
    playerId = playerId,
    label = ui.Label.createBody({text = "vs"}),
    acceptImage = GAME.theme:getFightImage(),
    proposeImage = GAME.theme:getCheckboxImage(false),
    withdrawImage = GAME.theme:getCheckboxImage(true),
    layoutRules = SUB_MENU_BUTTON_RULES
  })
  
  subMenu:addChild(vsButton)

  local timeAttackButton = ui.LobbyChallengeButton({
    gameModeId = GameModes.IDs.TWO_PLAYER_TIME_ATTACK,
    iconSize = 16,
    playerId = playerId,
    label = ui.Label.createBody({text = "gm_time_attack"}),
    acceptImage = GAME.theme:getFightImage(),
    proposeImage = GAME.theme:getCheckboxImage(false),
    withdrawImage = GAME.theme:getCheckboxImage(true),
    layoutRules = SUB_MENU_BUTTON_RULES
  })
  subMenu:addChild(timeAttackButton)

  if lobbyDataV2.outgoingChallenges[playerId] then
    if lobbyDataV2.outgoingChallenges[playerId][GameModes.IDs.TWO_PLAYER_VS] == true then
      vsButton:setState(vsButton.challengeStates.PROPOSING)
    end
    if lobbyDataV2.outgoingChallenges[playerId][GameModes.IDs.TWO_PLAYER_TIME_ATTACK] == true then
      timeAttackButton:setState(timeAttackButton.challengeStates.PROPOSING)
    end
  end

  if lobbyDataV2.incomingChallenges[playerId] then
    if lobbyDataV2.incomingChallenges[playerId][GameModes.IDs.TWO_PLAYER_VS] then
      vsButton:setState(vsButton.challengeStates.CHALLENGED)
    end
    if lobbyDataV2.incomingChallenges[playerId][GameModes.IDs.TWO_PLAYER_TIME_ATTACK] then
      timeAttackButton:setState(timeAttackButton.challengeStates.CHALLENGED)
    end
  end

  local backButton = ui.TextButton({
    label = ui.Label.createBody({text = "back"}),
    layoutRules = SUB_MENU_BUTTON_RULES,
    onClick = function()
      self:playCancelSfx()
      self:closePlayerSubMenu()
    end})

  subMenu:addChild(backButton)
  subMenu:select(vsButton)
  self.playerSubMenu = subMenu
  self:pinPlayerSubMenu()

  -- lies over the whole scene and draws the line from the button to the menu where the last layout put them
  local subMenuLine = ui.UiElement({layoutRules = {floating = Layout.floatAt("leftTop")}})
  -- Intentional override
  subMenuLine.drawSelf = function()
    self:drawSubMenuLine()
  end
  self.subMenuLine = subMenuLine
  self.playerSubMenuButton = button

  self.playerSubMenuConnectionWarning = self:createChallengeConnectionWarning(playerId)

  self.uiRoot:focusChild(subMenu, InputSource.anyPlayer)

  self.uiRoot:addChild(subMenu)
  self.uiRoot:addChild(subMenuLine)
  self.uiRoot:addChild(self.playerSubMenuConnectionWarning)
end

-- Keeps the challenge menu level with its player's button where the list is scrolled to. The layout places what floats
-- beside a button as if the list weren't scrolled, so the menu's offset carries the scroll.
function LobbyScene:pinPlayerSubMenu()
  local _, scrollY = self.lobbyMenu:getFlowOffset()
  local floating = self.playerSubMenu.layoutRules.floating
  ---@cast floating -nil
  if floating.offset.y ~= scrollY then
    self.playerSubMenu:setLayoutRule("floating", {
      attachTo = floating.attachTo,
      parentId = floating.parentId,
      offset = {x = floating.offset.x, y = scrollY},
    })
  end
end

-- Takes the player submenu off the screen and focuses the lobby menu
function LobbyScene:closePlayerSubMenu()
  self.playerSubMenu:detach()
  self.playerSubMenu = nil
  self.subMenuLine:detach()
  self.subMenuLine = nil
  self.playerSubMenuButton = nil
  self.playerSubMenuConnectionWarning:detach()
  self.playerSubMenuConnectionWarning = nil
  self.uiRoot:focusChild(self.lobbyMenu, InputSource.anyPlayer)
end

-- A warning card right of the challenge menu, its top level with the menu's, that shows while your or the challenged
-- player's connection makes rollback likely
---@param playerId PublicPlayerID
---@return ConnectionWarning
function LobbyScene:createChallengeConnectionWarning(playerId)
  return ui.ConnectionWarning({
    layoutRules = {
      floating = {
        attachTo = "element",
        parentId = "playerSubMenu",
        attachPoints = {element = "leftTop", parent = "rightTop"},
        offset = {x = ui.ConnectionWarning.PADDING},
      },
    },
    players = {
      {publicId = GAME.localPlayer.publicId, name = GAME.localPlayer.name},
      {publicId = playerId, name = GAME.netClient.lobbyDataV2.players[playerId].name},
    },
  })
end

-- rebuilds the UI based on the new lobby information
---@param lobbyDataV2 PersonalizedLobbyDataV2
function LobbyScene:onLobbyStateUpdate(lobbyDataV2)
  local copy = shallowcpy(self.lobbyMenu.children)
  local previousIndex = self.lobbyMenu.selectedIndex

  self.lobbyMenu:setSelectedIndex(nil)

  for i = #self.lobbyMenu.children, 1, -1 do
    self.lobbyMenu.children[i]:detach()
  end

  self.lobbyMenu:addChild(self.lobbyMessage)

  local playerButtons = self:createPlayerButtons(lobbyDataV2)

  for _, button in ipairs(playerButtons) do
    self.lobbyMenu:addChild(button)
  end

  local roomButtons = self:createRoomButtons(lobbyDataV2)

  for _, button in ipairs(roomButtons) do
    self.lobbyMenu:addChild(button)
  end

  self.lobbyMenu:addChild(self.onePlayerEndlessButton)
  self.lobbyMenu:addChild(self.onePlayerTimeAttackButton)
  self.lobbyMenu:addChild(self.onePlayerVsButton)
  self.lobbyMenu:addChild(self.showLeaderboardButton)
  self.lobbyMenu:addChild(self.backButton)

  if self.lobbyMenuStartingUp then
    self.lobbyMenu:select(self.lobbyMenu.children[2])
    self.lobbyMenuStartingUp = false
  elseif previousIndex then
    if copy[previousIndex].lobbyType then
      local previousButton = copy[previousIndex]
      local found = false
      if previousButton.lobbyType == "player" then
        for i, playerButton in ipairs(playerButtons) do
          if previousButton.player.publicId == playerButton.player.publicId then
            self.lobbyMenu:select(playerButton)
            found = true
            break
          end
        end
      elseif previousButton.lobbyType == "room" then
        for i, roomButton in ipairs(roomButtons) do
          if previousButton.room.roomNumber == roomButton.room.roomNumber then
            self.lobbyMenu:select(roomButton)
            found = true
            break
          end
        end
      end

      if not found then
        for index = previousIndex, 2, -1 do
          if self.lobbyMenu:select(self.lobbyMenu.children[index]) then
            break
          end
        end
      end
    elseif previousIndex == 1 then
      self.lobbyMenu:select(self.onePlayerEndlessButton)
    else
      local reverseOffset = #copy - previousIndex
      if reverseOffset == 0 then
        self.lobbyMenu:select(self.backButton)
      elseif reverseOffset == 1 then
        self.lobbyMenu:select(self.showLeaderboardButton)
      elseif reverseOffset == 2 then
        self.lobbyMenu:select(self.onePlayerVsButton)
      elseif reverseOffset == 3 then
        self.lobbyMenu:select(self.onePlayerTimeAttackButton)
      elseif reverseOffset == 4 then
        self.lobbyMenu:select(self.onePlayerEndlessButton)
      else
        logger.warn("Unexpectedly couldn't find previous non-player/room selection, resetting to first interactable element")
        self.lobbyMenu:select(self.onePlayerEndlessButton)
      end
    end
  end

  if self.playerSubMenu then
    local subMenuPlayerButton = tableUtils.first(playerButtons, function(button)
      return button.player.publicId == self.playerSubMenu.playerId
    end)
    -- a player who left or joined a room has no button
    if not subMenuPlayerButton then
      self:closePlayerSubMenu()
    else
      for _, button in ipairs(self.playerSubMenu.children) do
        if button.gameModeId then
          ---@cast button LobbyChallengeButton
          if lobbyDataV2.incomingChallenges[self.playerSubMenu.playerId] and lobbyDataV2.incomingChallenges[self.playerSubMenu.playerId][button.gameModeId] == true then
            button:setState(button.challengeStates.CHALLENGED)
          elseif lobbyDataV2.outgoingChallenges[self.playerSubMenu.playerId] and lobbyDataV2.outgoingChallenges[self.playerSubMenu.playerId][button.gameModeId] == true then
            button:setState(button.challengeStates.PROPOSING)
          else
            button:setState(button.challengeStates.NEUTRAL)
          end
        end
      end

      -- the menu is pinned to the button's id and the warning to the menu, so both follow the new button on their own
      self.playerSubMenuButton = subMenuPlayerButton
    end
  end

  self:updateRoomPanel(true)
end

------------------------------
-- scene core functionality --
------------------------------
local NO_INPUT_SOURCES = {}

-- Nothing navigates the lobby until the login is through
---@return InputSource[]
function LobbyScene:getInputSources()
  if GAME.netClient:isLoggingIn() then
    return NO_INPUT_SOURCES
  end
  return Scene.getInputSources(self)
end

function LobbyScene:updateSelf(dt)
  if self.isReconnectPending then
    self.isReconnectPending = false
    GAME.netClient:login(GAME.connected_server_ip, GAME.connected_server_port)
  end

  self.backgroundImg:play(self.animator)

  self:updateRoomPanel()

  if self.playerSubMenu then
    self:pinPlayerSubMenu()
  end

  if GAME.netClient:isLoggingIn() then
    self.loginStateLabel:setText(GAME.netClient.loginState or "")
  else
    if GAME.timer > GAME.netClient.loginTime + 5 then
      if tableUtils.length(GAME.netClient.lobbyDataV2.players) == 1 then
        self.lobbyMessage:setText("lb_alone", nil, true)
      else
        self.lobbyMessage:setText("lb_select_player", nil, true)
      end
    end
  end
end

---@param updateInfo boolean? if the info text should be updated even if the room number did not change
function LobbyScene:updateRoomPanel(updateInfo)
  local selected = self.lobbyMenu.children[self.lobbyMenu.selectedIndex]
  if not selected or not selected.room then
    if self.roomPanel.isVisible then
      self.roomPanel:setVisibility(false)
    end
  else
    if not self.roomPanel.isVisible then
      self.roomPanel:setVisibility(true)
    end

    local room = selected.room
    if room.roomNumber ~= self.roomPanel.roomNumber or updateInfo then
      self.roomPanel.roomNumber = room.roomNumber
      local text
      if #room.players == 2 then
        local p1Id = room.players[1]
        local p2Id = room.players[2]
        local p1Info = GAME.netClient.lobbyDataV2.players[p1Id]
        local p2Info = GAME.netClient.lobbyDataV2.players[p2Id]
        if p1Info and p2Info then
          local p1Name = p1Info.name
          local p2Name = p2Info.name
          text = string.format("%s %d : %d %s\n%s\n%s %d", p1Name, room.wins[1], room.wins[2], p2Name, room.state, loc("pl_spectators"), #room.spectators)
        else
          logger.warn(string.format("Failed to retrieve data for playerId %d or %d\nLobby data is %s", p1Id, p2Id, table_to_string(GAME.netClient.lobbyDataV2)))
          text = string.format("%d : %d \n%s\n%s %d\n%s", room.wins[1], room.wins[2], room.state, loc("pl_spectators"), #room.spectators, "Failed to retrieve player info")
        end
      elseif #room.players == 1 then
        text = string.format("%s\n%s %d", room.state, loc("pl_spectators"), #room.spectators)
      end
      self.roomInfo:setText(text, nil, false)
    end

    local timer = self.roomTimer.text
    if room.state == "playing" then
      if room.gameStartTime then
        local durationInSeconds = os.difftime(to_UTC(os.time()), os.time(room.gameStartTime)) - 3 - GAME.netClient.serverTimeDelta
        if durationInSeconds < 0 then
          timer = string.format("-00:%02d", math.abs(durationInSeconds))
        else
          timer = string.format("%02d:%02d", math.floor(durationInSeconds / 60), durationInSeconds % 60)
        end
      end
  
      if timer ~= self.roomTimer.text then
        self.roomTimer:setText(timer, nil, false)
      end
    elseif timer ~= "00:00" then
      self.roomTimer:setText("00:00", nil, false)
    end
  end
end

function LobbyScene:draw()
  self.backgroundImg:draw()
  self:drawCommunityMessage()
  if GAME.netClient:isLoggingIn() then
    -- the label is a tree of its own, laid out at the origin
    love.graphics.push("transform")
    love.graphics.translate(500, 350)
    self.loginStateLabel:draw()
    love.graphics.pop()
  else
    self.uiRoot:draw()
  end
end

-- Draws the line from the open challenge menu's player button to the menu, at their places in the last layout
function LobbyScene:drawSubMenuLine()
  local button = self.playerSubMenuButton
  local buttonX, buttonY = button:getScreenPos()
  local menuX = self.playerSubMenu:getScreenPos()
  local y = buttonY + button.layoutRect.height / 2
  love.graphics.setColor(1, 1, 1, 0.6)
  love.graphics.setLineWidth(2)
  love.graphics.line(buttonX + button.layoutRect.width + SUB_MENU_LINE_GAP, y, menuX - SUB_MENU_LINE_GAP, y)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

-- An unintended disconnect logs back in on the lobby's next update, which only runs while the lobby is the active scene.
-- A room's scene returns to the lobby on the same disconnect, so this always reconnects once that transition finishes.
function LobbyScene:onDisconnect(voluntary)
  self.isReconnectPending = not voluntary
end

function LobbyScene:onLoginFinish(result)
  if result.loggedIn then
    self.lobbyMessage:setText(result.message, nil, false)
  else
    local messageTransition = MessageTransition(love.timer.getTime(), 5, result.message)
    GAME.navigationStack:pop(messageTransition)
  end
end

return LobbyScene
