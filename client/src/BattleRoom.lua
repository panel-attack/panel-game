local logger = require("common.lib.logger")
local Player = require("client.src.Player")
local tableUtils = require("common.lib.tableUtils")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local class = require("common.lib.class")
local Signal = require("common.lib.signal")
local MessageTransition = require("client.src.scenes.Transitions.MessageTransition")
local ModController = require("client.src.mods.ModController")
local ModLoader = require("client.src.mods.ModLoader")
local ClientMatch = require("client.src.ClientMatch")
local BlackFadeTransition = require("client.src.scenes.Transitions.BlackFadeTransition")
local Easings = require("client.src.Easings")
local system = require("client.src.system")
local GeneratorSource = require("common.engine.GeneratorSource")
local DebugSettings = require("client.src.debug.DebugSettings")
local PuzzleGameScene = require("client.src.scenes.PuzzleGameScene")
local PortraitGameScene = require("client.src.scenes.PortraitGameScene")
local GameCatchUpScene = require("client.src.scenes.GameCatchUpScene")
local LevelData = require("common.data.LevelData")
local LobbyScene = require("client.src.scenes.LobbyScene")

-- What one start of a match changes from the room's usual matches
---@class MatchStartOptions
---@field sceneParameters table? parameters for this match's scene alone, over the room's sceneParameters
---@field stackSettingOverrides table<MatchParticipant, StackSettingOverrides>? settings players' stacks play with in this match alone, over the room's
---@field needsCatchUp boolean? if the match has run without this client, which catches up with it before showing it

-- A Battle Room is a session of matches, keeping track of the room number, player settings, wins / losses etc
---@class BattleRoom : Signal
---@field mode GameMode The game mode configuration defining rules, player count, and match settings for this battle room
---@field players Player[]
---@field spectators string[]
---@field spectating boolean
---@field allAssetsLoaded boolean
---@field ranked boolean
---@field state BattleRoomState
---@field matchesPlayed integer
---@field online boolean true for a room the server created, whose matches the server starts and scores
---@field gameScene table
---@field match ClientMatch
---@field panelSource table?
---@field roomNumber integer?
---@field sceneParameters table?
---@field stackSettingOverrides table<MatchParticipant, StackSettingOverrides> settings the mode has players' stacks play with instead of their
--- own, which stay as the player chose them because the local player's are saved to the config
---@field matchScene Scene? the scene the room's last match was shown in
---@field preferredStageId string? if set, this stage will be used for all matches in the session
---@field openedFromScene Scene? the scene the mode was opened from, which the player goes back to where the mode is left at once:
--- the scene on top of the navigation stack when the room was made, unless the mode says another
---@overload fun(mode: GameMode, gameScene: table?, online: boolean?): BattleRoom
BattleRoom = class(
function(self, mode, gameScene, online)
  assert(mode)
  self.mode = mode
  self.players = {}
  self.spectators = {}
  self.spectating = false
  self.allAssetsLoaded = false
  self.ranked = false
  self.state = 1
  self.matchesPlayed = 0
  self.panelSource = nil
  self.roomNumber = nil
  self.gameScene = gameScene or require("client.src.scenes." .. mode.gameScene)
  self.sceneParameters = nil
  self.stackSettingOverrides = {}
  local scenes = GAME.navigationStack.scenes
  self.openedFromScene = scenes[#scenes]
  self.online = online == true
  if self.online then
    GAME.netClient:connectSignal("clientDisconnected", self, self.onDisconnect)
  end

  Signal.turnIntoEmitter(self)
  self:createSignal("rankedStatusChanged")
  self:createSignal("allAssetsLoadedChanged")
end)

---@enum BattleRoomState
BattleRoom.states = { Setup = 1, MatchInProgress = 2 }

---@param leagueLadder LeagueLadder? the ladder that names the players' leagues, nil for a server that sent none
function BattleRoom.createFromServerMessage(message, leagueLadder)
  local gameMode = GameModes.createFromServerData(message.gameMode)
  local battleRoom = BattleRoom(gameMode, nil, true)
  battleRoom.roomNumber = message.roomNumber

  if message.spectate_request_granted then
    logger.debug("Joining a room as spectator")
    for i = 1, #message.players do
      local player = Player(message.players[i].name, message.players[i].publicId or -i, false)
      battleRoom:addPlayer(player)
      player:updateSettings(message.players[i].settings)
    end

    for i = 1, #battleRoom.players do
      if message.players[i].ratingInfo then
        battleRoom.players[i]:setRatingInfo(message.players[i].ratingInfo, leagueLadder)
      end
    end
    if message.winCounts then
      battleRoom:setWinCounts(message.winCounts)
    end
    battleRoom.spectating = true
  else
    local gameMode = message.gameMode
    for i, player in ipairs(message.players) do
      local p

      -- match by name so devs can play against themselves still; eventually we'll want to match by publicId instead
      if player.name == GAME.localPlayer.name then
        logger.debug("Local player is player number " .. player.playerNumber)
        p = GAME.localPlayer
        if GAME.localPlayer.publicId < 0 and player.publicId > 0 then
          GAME.localPlayer.publicId = player.publicId
        end
      else
        p = Player(player.name, player.publicId or -i, false)
      end

      -- updateSettings will set levelData which triggers levelDataChanged signal
      -- which will automatically update style based on the levelData
      p:updateSettings(player.settings)

      if player.ratingInfo then
        p:setRatingInfo(player.ratingInfo, leagueLadder)
      end

      p.playerNumber = player.playerNumber
      battleRoom:addPlayer(p)
    end
  end

  battleRoom:updateRankedStatus(message.ranked, table.concat(message.reasons or {}, "\n"))

  battleRoom:restoreInputConfigurations()
  GAME.netClient:registerPlayerUpdates(battleRoom)

  return battleRoom
end

-- Creates a local (offline) BattleRoom from a GameMode configuration.
-- For single-player modes, uses the game's main local player. For multi-player modes,
-- creates temporary local players that don't persist settings changes.
---@param gameMode GameMode The game mode configuration defining rules and player count
---@param gameScene table? Optional scene class to use for matches (defaults to mode's gameScene)
---@param settingChangesUpdateConfig boolean? If true, setting changes update config (default: true). Only applies to single-player modes.
---@return BattleRoom? battleRoom The created battle room, or nil if input configuration assignment fails
function BattleRoom.createLocalFromGameMode(gameMode, gameScene, settingChangesUpdateConfig)
  if settingChangesUpdateConfig == nil then
    settingChangesUpdateConfig = true
  end

  local battleRoom = BattleRoom(gameMode, gameScene)

  if settingChangesUpdateConfig and gameMode.playerCount == 1 then
    battleRoom:addPlayer(GAME.localPlayer)
  else
    -- with more than 1 local player we can't be sure which player is the "real" regular user
    -- so make them both local players that don't update config settings
    for i = 1, gameMode.playerCount do
      local player = Player.createLocalPlayerFromConfig()
      player.name = loc("player_n", i)
      battleRoom:addPlayer(player)
    end
  end

  if battleRoom:restoreInputConfigurations() then
    return battleRoom
  else
    return nil
  end
end

function BattleRoom.setWinCounts(self, winCounts)
  for _, player in ipairs(self.players) do
    -- win counts are sent indexed by player number
    player:setWinCount(winCounts[player.playerNumber])
  end

  self:updateWinrates()
end

function BattleRoom:updateWinrates()
  local gamesPlayed
  if tableUtils.trueForAny(self.players, function(p) return p.isLocal end) then
    gamesPlayed = self.matchesPlayed
  else
    gamesPlayed = self:totalGames()
  end
  for _, player in ipairs(self.players) do
    if gamesPlayed > 0 then
      local winrate = 100 * math.round(player.wins / gamesPlayed, 2)
      player:setWinrate(winrate)
    else
      player:setWinrate(0)
    end
  end
end

-- Counts a match that has a result, once the players' wins include it. Online that is up to the server, which counts some aborts
-- as losses.
function BattleRoom:countPlayedMatch()
  self.matchesPlayed = self.matchesPlayed + 1
  self:updateWinrates()
end

-- returns the total amount of games played, derived from the sum of wins across all players
-- (this means draws don't count as games, reference BattleRoom.matchesPlayed if you want draws included)
function BattleRoom:totalGames()
  local totalGames = 0
  for i = 1, #self.players do
    totalGames = totalGames + self.players[i].wins
  end
  return totalGames
end

---@return PanelSource
function BattleRoom:createPanelSource()
  if self.panelSource then
    return self.panelSource
  else
    return GeneratorSource(math.random(1, 999999), self.mode.stackInteraction ~= GameModes.StackInteractions.NONE)
  end
end

-- creates a match with the players in the BattleRoom
---@return ClientMatch
function BattleRoom:createMatch()
  self.match = ClientMatch.createFromBattleRoom(self)

  self.match:connectSignal("matchEnded", self, self.onMatchEnded)

  for _, player in ipairs(self.players) do
    self.match:connectSignal("matchEnded", player, player.onMatchEnded)
  end

  return self.match
end

---@param gameMode GameMode
function BattleRoom:setGameMode(gameMode)
  self.mode = gameMode
  if gameMode.gameScene then
    self.gameScene = require("client.src.scenes." .. gameMode.gameScene)
  end
end

-- adds an existing Player to the BattleRoom
function BattleRoom:addPlayer(player)
  if not player.playerNumber then
    player.playerNumber = #self.players + 1
  end
  self.players[#self.players + 1] = player

  if player.isLocal then
    self:connectSignal("allAssetsLoadedChanged", player, player.setLoaded)
  end
end

function BattleRoom:updateLoadingState()
  local fullyLoaded = true
  for i = 1, #self.players do
    local player = self.players[i]
    if not characters[player.settings.characterId].fullyLoaded or not stages[player.settings.stageId].fullyLoaded then
      fullyLoaded = false
    end
  end

  if self.allAssetsLoaded ~= fullyLoaded then
    self.allAssetsLoaded = fullyLoaded
    self:emitSignal("allAssetsLoadedChanged", self.allAssetsLoaded)
    if self.allAssetsLoaded then
      -- force a collect of assets that may have gotten unloaded as part of the modloader
      collectgarbage("collect")
      collectgarbage("collect")
    end
  end

  if not self.allAssetsLoaded then
    self:startLoadingNewAssets()
  end
end

function BattleRoom:refreshReadyStates()
  local minimumCondition = tableUtils.trueForAll(self.players, function(p)
    -- everyone remote finished loading and actually wants to start
    return p.isLocal or (p.hasLoaded and p.settings.wantsReady)
  end)

  for _, player in ipairs(self.players) do
    if player.isLocal then
      -- every local human player has an input configuration assigned; touch substitutes for an inputConfiguration
      local ready = minimumCondition
        and self.allAssetsLoaded and player.settings.wantsReady
        and (not player.human or (player.inputConfiguration or player.settings.inputMethod == "touch"))
      player:setReady(ready)
    else
      -- non local players send us their ready via network
    end
  end
end

-- returns true if all players are ready, false otherwise
function BattleRoom:allReady()
  for playerNumber = 1, #self.players do
    if not self.players[playerNumber].ready then
      return false
    end
  end

  return true
end

function BattleRoom:updateRankedStatus(rankedStatus, comments)
  if self.online then
    self.ranked = rankedStatus
    self.rankedComments = comments or ""
    self:emitSignal("rankedStatusChanged", rankedStatus, comments)
  else
    error("Trying to apply ranked state to the room even though it is either not online or does not support ranked")
  end
end

-- Gives the room's players their settings in the match the server started, which may have changed since this client last heard.
-- Mods aren't matched to the server's: they can only differ when a chosen mod is missing on this client.
---@param replay ReplayV3
function BattleRoom:applyReplaySettings(replay)
  for _, player in ipairs(self.players) do
    if player.human then
      local stack = replay.stacks[player.playerNumber]
      local metadata = tableUtils.first(replay.metadata.stacks, function(s) return s.stackIndex == player.playerNumber end)
      if metadata and metadata.level and metadata.level ~= player.settings.level then
        player:setLevel(metadata.level)
      end
      if LevelData.validate(stack.levelData) and not LevelData.__eq(stack.levelData, player.settings.levelData) then
        setmetatable(stack.levelData, LevelData)
        player:setLevelData(stack.levelData)
      end
      if stack.inputMethod ~= player.settings.inputMethod then
        -- Touch is unclaimed on every return to character select, so a player who readies up with it last, or takes that back,
        -- can have a setting here that differs from what the server started the match with.
        player:setInputMethod(stack.inputMethod)
      end
      if player.isLocal and not player.inputConfiguration then
        self:restoreInputConfigurationForMatch(player)
      end
    end
  end
end

-- Gives a player who lost their input configuration while the server started the match one that fits their input method
---@param player Player
function BattleRoom:restoreInputConfigurationForMatch(player)
  local lastUsedInputConfiguration = player.lastUsedInputConfiguration
  if player.settings.inputMethod == "touch" then
    player:restrictInputs(GAME.input.getTouchInputConfiguration())
  elseif lastUsedInputConfiguration then
    -- the other clients already play the match with the server's input method, so a touch configuration can't be used
    assert(lastUsedInputConfiguration.deviceType ~= "touch",
           "Player's input configuration does not match input method " .. player.settings.inputMethod .. " sent by server.")
    player:restrictInputs(lastUsedInputConfiguration)
  end
end

-- Drops a match a spectator is behind on or still catching up with, so that its end doesn't end the next one
function BattleRoom:dropMatch()
  if self.match then
    self.match:disconnectSignal("matchEnded", self)
    self.match:deinit()
    self.match = nil
  end
end

-- Loads a match the server started and shows it. It waits for the server to begin it, or catches up with it if it already runs.
---@param matchNumber integer
---@param replay ReplayV3 with the inputs until now
---@param hasBegun boolean
---@return ClientMatch match
function BattleRoom:loadMatch(matchNumber, replay, hasBegun)
  self:applyReplaySettings(replay)

  self:dropMatch()
  local match = self:startMatch(replay, {needsCatchUp = hasBegun})
  match:connectToServer(matchNumber, GAME.netClient, hasBegun)
  return match
end

-- creates a match based on the room and player settings, starts it up and switches to the Game scene
---@param replay ReplayV3?
---@param options MatchStartOptions?
---@return ClientMatch match
function BattleRoom:startMatch(replay, options)
  options = options or {}
  local match
  if replay then
    match = ClientMatch.createFromReplay(replay, self.players)
  else
    match = ClientMatch.createFromBattleRoom(self, options.stackSettingOverrides)
  end

  match:connectSignal("matchEnded", self, self.onMatchEnded)

  for _, player in ipairs(self.players) do
    match:connectSignal("matchEnded", player, player.onMatchEnded)
  end

  if (#match.players > 1 or match.stackInteraction == GameModes.StackInteractions.VERSUS) then
    GAME.rich_presence:setPresence((match:hasLocalPlayer() and "Playing" or "Spectating") .. " a " .. (self.mode.richPresenceLabel or self.mode.gameScene) ..
                                       " match", match.players[1].name .. " vs " .. (match.players[2].name), true)
  else
    GAME.rich_presence:setPresence("Playing " .. self.mode.richPresenceLabel .. " mode", nil, true)
  end

  match:start()
  self.match = match
  self.state = BattleRoom.states.MatchInProgress

  local scene = self:createScene(self:getSceneParameters(match, options.sceneParameters))
  scene:load()
  local shownScene = scene
  ---@type BlackFadeTransition?
  local transition = BlackFadeTransition(GAME.timer, 0.4, Easings.getSineIn())
  if options.needsCatchUp then
    shownScene = GameCatchUpScene(scene)
    transition = nil
  end
  -- a match started while the last one is still showing, as a puzzle's retry or next puzzle, takes its place at once; any
  -- other fades in through black
  if self.matchScene and not GAME.navigationStack.transition and GAME.navigationStack:getActiveScene() == self.matchScene then
    GAME.navigationStack:replace(shownScene)
  else
    GAME.navigationStack:push(shownScene, transition)
  end
  self.matchScene = scene

  return match
end

-- Returns the parameters the scene of the match is created with: the match and the room, the room's own parameters, and over
-- them the ones for this match alone
---@param match ClientMatch
---@param matchSceneParameters table?
---@return table
function BattleRoom:getSceneParameters(match, matchSceneParameters)
  local sceneParams = {match = match, battleRoom = self}
  for _, parameters in ipairs({self.sceneParameters or {}, matchSceneParameters or {}}) do
    for key, value in pairs(parameters) do
      sceneParams[key] = value
    end
  end
  return sceneParams
end

-- Returns what the player's stacks play with, the one place that says so: the player's own settings, under the ones the room
-- sets, under the ones for one match alone
---@param player MatchParticipant
---@param matchOverrides table<MatchParticipant, StackSettingOverrides>?
---@return StackSettings
function BattleRoom:getStackSettings(player, matchOverrides)
  local stackSettings = player:getStackSettings()
  for _, overrides in ipairs({self.stackSettingOverrides, matchOverrides}) do
    for key, value in pairs(overrides[player] or {}) do
      stackSettings[key] = value
    end
  end
  return stackSettings
end

---@param player MatchParticipant
---@return integer # how many colors, without shock, the player's panels have; a challenger, who has no level, has the first level's
function BattleRoom:getPanelColorCount(player)
  local levelData = self:getStackSettings(player).levelData or LevelPresets.getModern(1)
  return levelData.colors
end

---@param player MatchParticipant
---@return boolean # whether the player picks the level they play at, rather than the room setting it or a computer having none
function BattleRoom:isLevelPickedBy(player)
  return player:isHuman() and self.stackSettingOverrides[player] == nil
end

---@return string? # already translated text on what the players are up against, nil where their opponents' stats say it
function BattleRoom:getOpponentText()
  return nil
end

---@param sceneParams table
function BattleRoom:createScene(sceneParams)
  -- for touch android players load a different scene
  if (system.isMobileOS() or DebugSettings.simulateMobileOS()) and self.gameScene ~= PuzzleGameScene and
  --but only if they are the only local player cause for 2p vs local using portrait mode would be bad
      tableUtils.count(self.players, function(p) return p.isLocal and p.human end) == 1 then
    for _, player in ipairs(self.players) do
      if player:isLocalTouchPlayer() then
        return PortraitGameScene(sceneParams)
      end
    end
  end
  if self.gameScene then
    return self.gameScene(sceneParams)
  end
end

function BattleRoom:startLoadingNewAssets()
  if ModLoader.loading_mod == nil then
    for _, player in ipairs(self.players) do
      if not stages[player.settings.stageId].fullyLoaded then
        logger.debug("Loading stage " .. player.settings.stageId .. " as part of BattleRoom:startLoadingNewAssets")
        ModController:loadModFor(stages[player.settings.stageId], player)
      end
      if not characters[player.settings.characterId].fullyLoaded then
        logger.debug("Loading stage " .. player.settings.characterId .. " as part of BattleRoom:startLoadingNewAssets")
        ModController:loadModFor(characters[player.settings.characterId], player)
      end
    end
  end
end

-- Validates that there are enough input configurations for local players and attempts to restore previous assignments
function BattleRoom:restoreInputConfigurations()
  local localPlayers = self:getLocalHumanPlayers()

  if #GAME.input:getAssignableDevices() < #localPlayers then
    local transition = MessageTransition(GAME.timer, 5, "more_players_than_configs")
    GAME.navigationStack:popTo(self.openedFromScene, transition, function() self:shutdown() end)
    return false
  end

  for _, player in ipairs(localPlayers) do
    if player.lastUsedInputConfiguration then
      local deviceAvailable = true
      for _, otherPlayer in ipairs(localPlayers) do
        if otherPlayer ~= player and otherPlayer.inputConfiguration == player.lastUsedInputConfiguration then
          deviceAvailable = false
          break
        end
      end

      if deviceAvailable then
        local success = self:claimDeviceForPlayer(player, player.lastUsedInputConfiguration)
        if success then
          logger.debug(string.format("BattleRoom: restored device for player %d", player.playerNumber))
        end
      end
    end
  end

  return true
end

-- Gets all local human players in the battle room
---@return Player[] localHumanPlayers
function BattleRoom:getLocalHumanPlayers()
  local localPlayers = {}
  for _, player in ipairs(self.players) do
    if player.isLocal and player.human then
      localPlayers[#localPlayers + 1] = player
    end
  end
  return localPlayers
end

-- Claims an input device for a specific player
function BattleRoom:claimDeviceForPlayer(player, device)
  assert(player, "player is required")
  assert(device, "device is required")
  logger.debug(string.format("BattleRoom:claimDeviceForPlayer player=%s device=%s", tostring(player.playerNumber), tostring(device)))

  if player.inputConfiguration == device then
    logger.debug("BattleRoom:claimDeviceForPlayer device already assigned to player")
    return true
  end

  assert(not device.claimed or device.player == player, "device already claimed by another player")

  player:unrestrictInputs()
  player:restrictInputs(device)

  return true
end

function BattleRoom:update(dt)
  -- if there are still unloaded assets, we can load them 1 asset a frame in the background
  ModController:update()

  if self.state == BattleRoom.states.Setup then
    self:updateLoadingState()
    self:refreshReadyStates()
    if self:allReady() then
      -- if online we have to wait for the server message
      if not self.online then
        self:startMatch()
      end
    end
  end
end

-- Ends the room for good. Safe to call more than once: a room the client leaves is shut down right away and
-- the server's leave_room confirming it arrives later.
function BattleRoom:shutdown()
  if self.hasShutdown then
    return
  end
  self.hasShutdown = true

  for _, player in ipairs(self.players) do
    player:disconnectSubscriber(self)
    player:reset()
  end
  if self.match then
    self.match:deinit()
    self.match = nil
  end
  if self.online then
    GAME.netClient:disconnectSignal("clientDisconnected", self)
    GAME.netClient:unregisterPlayerUpdates(self)
    -- a room the server already closed is no longer the net client's room and must not leave the current one
    if GAME.netClient.room == self then
      GAME.netClient:leaveRoom()
    end
  end
  if GAME.battleRoom == self then
    GAME.battleRoom = nil
  end
end

-- a callback function that is getting registered to the ClientMatch's matchEnded signal
-- may get unregistered from the match in case of abortion
---@param match ClientMatch
function BattleRoom:onMatchEnded(match)
  if not match.engine.aborted then
    match:playWinSfx()
    -- in online play the win counts get updated by the server sending out the game result instead
    if not self.online then
      for _, winner in ipairs(match:getWinningTeam() or {}) do
        winner:incrementWinCount()
      end
      self:countPlayedMatch()
    end
  else
    -- in the case of a network based abort (== opponent left / disconnected in some way),
    --  the network part of the battleRoom would unregister from the onMatchEnded signal
    --  and initialise the transition to wherever else before calling abort on the match to finalize it
    -- that means whenever we land here, it was a CLIENT SIDE abort that leaves the room intact

    if self.online and match:hasLocalPlayer() then
      -- as the abort is client side we NEED to tell the server we aborted as otherwise the server match stalls
      GAME.netClient:sendMatchAbort()
    end

    -- other aborts come via network and are directly handled in response to the network message (or lack thereof)
  end

  self:endMatch()
end

-- Lets go of the room's match and returns the room to character select
function BattleRoom:endMatch()
  -- nilling the match here doesn't keep the game scene from rendering it as the scene has its own reference
  self.match = nil
  self.state = BattleRoom.states.Setup
end

-- called in the errorhandler and thus has a lot worried checking
function BattleRoom:getInfo()
  local info = {}
  if self.players and type(self.players == "table") then
    info.players = {}
    for i, player in ipairs(self.players) do
      if player.getInfo and type(player.getInfo) == "function" then
        info.players[i] = player:getInfo()
      end
    end
  end
  info.online = tostring(self.online)
  info.spectating = tostring(self.spectating)
  info.allAssetsLoaded = tostring(self.allAssetsLoaded)
  info.state = self.state

  return info
end

function BattleRoom:setSpectatorList(spectatorList)
  self.spectators = spectatorList
  local str = ""
  for k, v in ipairs(spectatorList) do
    str = str .. v
    if k < #spectatorList then
      str = str .. "\n"
    end
  end
  if str ~= "" then
    str = loc("pl_spectators") .. "\n" .. str
  end
  self.spectatorString = str
end

function BattleRoom:onDisconnect()
  self:shutdown()
  GAME.navigationStack:popToLowest(LobbyScene)
end

function BattleRoom:hasLocalPlayer()
  for _, player in ipairs(self.players) do
    if player.isLocal then
      return true
    end
  end

  return false
end

return BattleRoom
