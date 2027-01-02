local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local input = require("client.src.inputManager")
local InputSource = require("client.src.input.InputSource")
local MatchParticipant = require("client.src.MatchParticipant")
local consts = require("common.engine.consts")
local CharacterLoader = require("client.src.mods.CharacterLoader")
local PlayerStack = require("client.src.PlayerStack")
require("client.src.network.PlayerStack")
local logger = require("common.lib.logger")
local StackBehaviours = require("common.data.StackBehaviours")
---@module "common.data.LevelData"


---@class PlayerSettings : ParticipantSettings
---@field puzzleSet PuzzleSet?
---@field puzzleIndex integer?
---@field level integer
---@field difficulty integer
---@field speed integer
---@field levelData LevelData
---@field style Styles the style of the mode the player is in
---@field endlessStyle Styles the style the player picked for Endless and Time Attack
---@field wantsRanked boolean
---@field team integer the one the player picked in a local match
---@field hasHealthBoost boolean if a local match gives them health when they go out early in others
---@field hasAttackBoost boolean if a local match multiplies their attacks when they send little in others
---@field inputMethod InputMethod


-- A player is mostly a data representation of a Panel Attack player
-- It holds data pertaining to their online status (like name, public id)
-- It holds data pertaining to their client status (like character, stage, panels, level etc)
-- Player implements a lot of setters that emit signals on changes, allowing other components to be notified about the changes by connecting a function to it
-- Due to this, unless for a good reason, all properties on Player should be set using the setters
---@class Player : MatchParticipant
---@field settings PlayerSettings
---@field publicId integer
---@field playerNumber integer?
---@field inputConfiguration InputConfiguration?
---@field lastUsedInputConfiguration InputConfiguration?
---@field inputSource InputSource the source this player navigates the UI with, stable across device changes
---@field league League? nil while the player has no rating or is in placement
---@overload fun(name: string, publicId: integer, isLocal: boolean?): Player
local Player = class(
---@param self Player
---@param name string
---@param publicId integer?
---@param isLocal boolean?
function(self, name, publicId, isLocal)
  ---@class Player
  self = self
  self.name = name
  local settings = self.settings
  -- these need to all be initialized so subscription works
  -- the gist is that all settings inside here are modifiable clientside for local players as part of match setup
  -- while everything outside settings is static or dictated server side
  settings.level = 1
  settings.difficulty = 1
  settings.speed = 1
  ---@type LevelData
  settings.levelData = LevelPresets.getModern(1)
  settings.style = GameModes.Styles.MODERN
  settings.endlessStyle = GameModes.Styles.MODERN
  settings.characterId = ""
  settings.stageId = ""
  settings.panelId = ""
  settings.wantsReady = false
  settings.wantsRanked = true
  settings.team = 1
  settings.hasHealthBoost = false
  settings.hasAttackBoost = false
  settings.inputMethod = "controller"
  settings.attackEngineSettings = nil

  self.publicId = publicId or -1
  self.league = nil
  self.rating = nil
  self.ratingHistory = {}
  self.playerNumber = nil
  self.isLocal = isLocal or false
  -- a player may have only one configuration at a time
  self.inputConfiguration = nil
  self.inputSource = InputSource(self)
  self.human = true

  -- the player emits signals when its properties change that other components may be interested in
  -- they can register a callback with each signal via Signal.connectSignal
  -- there are a few more signals in MatchParticipant (which is why we don't have to explicitly declare us as emitting Signals again)
  self:createSignal("styleChanged")
  self:createSignal("endlessStyleChanged")
  self:createSignal("difficultyChanged")
  self:createSignal("startingSpeedChanged")
  self:createSignal("levelChanged")
  self:createSignal("levelDataChanged")
  self:createSignal("inputMethodChanged")
  self:createSignal("inputConfigurationChanged")
  self:createSignal("puzzleSetChanged")
  self:createSignal("ratingChanged")
  self:createSignal("leagueChanged")
  self:createSignal("wantsRankedChanged")
  self:createSignal("teamChanged")
  self:createSignal("healthBoostChanged")
  self:createSignal("attackBoostChanged")
end,
MatchParticipant)

Player.TYPE = "Player"

function Player:reset()
  MatchParticipant.reset(self)
  self:unrestrictInputs()
end

---@return StackSettings
function Player:getStackSettings()
  return {
    style = self.settings.style,
    level = self.settings.level,
    levelData = self.settings.levelData,
    inputMethod = self.settings.inputMethod,
  }
end

---@param match Match
---@param stackSettings StackSettings
---@return Stack
function Player:createEngineStack(match, stackSettings)
  return match:createStackWithSettings(stackSettings.levelData, self.isLocal, stackSettings.inputMethod)
end

---@param engineStack Stack
---@param stackSettings StackSettings
---@return PlayerStack
function Player:createClientStack(engineStack, stackSettings)
  local args = {
    engine = engineStack,
    player_number = self.playerNumber,
    panels_dir = self.settings.panelId,
    characterId = self.settings.characterId,
    player = self,
  }

  local presetInfo = LevelPresets.getStyleAndPreset(stackSettings.unadjustedLevelData or stackSettings.levelData)
  if presetInfo then
    if presetInfo.style == GameModes.Styles.MODERN then
      if presetInfo.level then
        args.level = stackSettings.level
      end
    else
      if presetInfo.difficulty then
        args.difficulty = self.settings.difficulty
      end
    end
  end
  
  return PlayerStack(args)
end

function Player:getRatingDiff()
  if self.rating and tonumber(self.rating) and #self.ratingHistory > 0 then
    return self.rating - self.ratingHistory[#self.ratingHistory]
  else
    return 0
  end
end

function Player:setWantsRanked(wantsRanked)
  if wantsRanked ~= self.settings.wantsRanked then
    self.settings.wantsRanked = wantsRanked
    self:emitSignal("wantsRankedChanged", wantsRanked)
  end
end

---@param team integer
function Player:setTeam(team)
  if team ~= self.settings.team then
    self.settings.team = team
    self:emitSignal("teamChanged", team)
  end
end

---@param hasHealthBoost boolean
function Player:setHasHealthBoost(hasHealthBoost)
  if hasHealthBoost ~= self.settings.hasHealthBoost then
    self.settings.hasHealthBoost = hasHealthBoost
    self:emitSignal("healthBoostChanged", hasHealthBoost)
  end
end

---@param hasAttackBoost boolean
function Player:setHasAttackBoost(hasAttackBoost)
  if hasAttackBoost ~= self.settings.hasAttackBoost then
    self.settings.hasAttackBoost = hasAttackBoost
    self:emitSignal("attackBoostChanged", hasAttackBoost)
  end
end

function Player:setDifficulty(difficulty)
  if difficulty ~= self.settings.difficulty then
    self.settings.difficulty = difficulty
    self:emitSignal("difficultyChanged", difficulty)
  end
end

---@param levelData LevelData
function Player:setLevelData(levelData)
  self.settings.levelData = levelData
  self:setSpeed(levelData.startingSpeed)
  self:emitSignal("levelDataChanged", levelData, self)
end

function Player:setSpeed(speed)
  if speed ~= self.settings.speed or speed ~= self.settings.levelData.startingSpeed then
    self.settings.levelData.startingSpeed = speed
    self.settings.speed = speed
    self:emitSignal("startingSpeedChanged", speed)
  end
end

function Player:setLevel(level)
  if level ~= self.settings.level then
    self.settings.level = level
    self:emitSignal("levelChanged", level)
  end
end

function Player:setInputMethod(inputMethod)
  if inputMethod ~= self.settings.inputMethod then
    self.settings.inputMethod = inputMethod
    self:emitSignal("inputMethodChanged", inputMethod)
  end
end

-- sets the style of "level" presets the player selects from
-- 1 = classic
-- 2 = modern
-- style is a menu-only concept for UI display
-- derived settings (levelData) should be updated by calling gameMode.updateLocalPlayersDerivedSettings
function Player:setStyle(style)
  if style ~= self.settings.style then
    self.settings.style = style
    self:emitSignal("styleChanged", style)
  end
end

-- Sets the style the player picked for Endless and Time Attack, which the other modes leave alone
---@param style Styles
function Player:setEndlessStyle(style)
  if style ~= self.settings.endlessStyle then
    self.settings.endlessStyle = style
    self:emitSignal("endlessStyleChanged", style)
  end
end

---@return boolean # whether the player's rating is their placement progress, as the server sends it while they play their
--- placement matches
function Player:isInPlacement()
  return self.rating ~= nil and tonumber(self.rating) == nil
end

function Player:setRating(rating)
  if self.rating and not self:isInPlacement() then
    self.ratingHistory[#self.ratingHistory + 1] = self.rating
  end

  if rating then
    local ratingNumber = tonumber(rating)
    if ratingNumber then
      rating = math.round(ratingNumber)
    end
  end

  self.rating = rating
  self:emitSignal("ratingChanged", rating, self:getRatingDiff())
end

---@param league League?
function Player:setLeague(league)
  if self.league ~= league then
    self.league = league
    self:emitSignal("leagueChanged", league)
  end
end

-- Sets the rating the server sent, or the placement progress while the player is in placement, and the league of the rating
---@param ratingInfo {new: number, placement_match_progress: string?}
---@param leagueLadder LeagueLadder? nil for a server that sent no ladder, which leaves the league unknown
function Player:setRatingInfo(ratingInfo, leagueLadder)
  local league
  if leagueLadder and not ratingInfo.placement_match_progress then
    league = leagueLadder:getLeagueForRating(ratingInfo.new)
  end
  self:setRating(ratingInfo.placement_match_progress or ratingInfo.new)
  self:setLeague(league)
end

---@param inputConfiguration InputConfiguration
function Player:restrictInputs(inputConfiguration)
  if self.inputConfiguration and self.inputConfiguration ~= inputConfiguration then
    error("Player " .. self.playerNumber .. " is trying to claim a second input configuration")
  end
  if inputConfiguration.deviceType == "touch" then
    self:setInputMethod("touch")
  else
    self:setInputMethod("controller")
  end

  self.inputConfiguration = input:claimConfiguration(self, inputConfiguration)
  self:emitSignal("inputConfigurationChanged", self.inputConfiguration)
end

function Player:unrestrictInputs()
  if self.inputConfiguration then
    -- in the case of online play, it is possible that we ready up, causing the server to send out a match start message
    -- and then before that arrives we unready, thus losing the input configuration which crashes the match
    -- for this case, the last used input configuration is stored here
    -- if a match start arrives while no input configuration is set, the player gets restricted to the last used one again
    logger.debug("Unrestricting inputs for player " .. self.playerNumber)
    self.lastUsedInputConfiguration = self.inputConfiguration
    input:releaseConfiguration(self, self.inputConfiguration)
    self.inputConfiguration = nil
    self:emitSignal("inputConfigurationChanged", nil)
  end
end

function Player:hasInputConfiguration()
  local assigned = (self.inputConfiguration ~= nil)
  return assigned
end

---@return Player
function Player.createLocalPlayerFromConfig()
  local player = Player(config.name, -1, true)

  player:setDifficulty(config.endless_difficulty)
  player:setLevel(config.level)
  player:setCharacter(config.character)
  player:setStage(config.stage)
  player:setPanels(config.panels)
  player:setWantsReady(false)
  player:setWantsRanked(config.ranked)
  player:setInputMethod(config.inputMethod)
  if config.endless_level then
    player:setEndlessStyle(GameModes.Styles.MODERN)
  else
    player:setEndlessStyle(GameModes.Styles.CLASSIC)
    player:setSpeed(config.endless_speed)
  end
  player:setStyle(player.settings.endlessStyle)

  return player
end

---@param stackMetadata StackMetadata
---@return Player
function Player.createFromReplayMetadata(stackMetadata)
  local player = Player(stackMetadata.name, stackMetadata.publicId, false)
  player.playerNumber = stackMetadata.stackIndex
  player:setWinCount(stackMetadata.wins)
  player:setPanels(stackMetadata.panelId)
  player:setCharacter(stackMetadata.characterId)
  player.boost = stackMetadata.boost
  if stackMetadata.level then
    player:setStyle(GameModes.Styles.MODERN)
    player:setLevel(stackMetadata.level)
    player:setLevelData(LevelPresets.getModern(stackMetadata.level))
  else
    player:setStyle(GameModes.Styles.CLASSIC)
    player:setDifficulty(stackMetadata.difficulty)
    if stackMetadata.difficulty then
      player:setLevelData(LevelPresets.getClassic(stackMetadata.difficulty))
    end
  end

  return player
end

function Player:updateSettings(settings)
  if settings.characterId ~= nil then
    if characters[settings.characterId] then
      self:setCharacter(settings.characterId)
      if characters[settings.selectedCharacterId] then
        -- picking their bundle for display is a bonus
        self.settings.selectedCharacterId = settings.selectedCharacterId
        self:emitSignal("selectedCharacterIdChanged", self.settings.selectedCharacterId)
      end
    elseif settings.selectedCharacterId and characters[settings.selectedCharacterId] then
      self:setCharacter(settings.selectedCharacterId)
    elseif self.settings.characterId == "" then
      -- we don't have their character and we didn't roll them a random character yet
      self:setCharacter(consts.RANDOM_CHARACTER_SPECIAL_VALUE)
    end
  end

  if settings.stageId ~= nil then
    if stages[settings.stageId] then
      self:setStage(settings.stageId)
      if stages[settings.selectedStageId] then
        -- picking their bundle for display is a bonus
        self.settings.selectedStageId = settings.selectedStageId
        self:emitSignal("selectedStageIdChanged", self.settings.selectedStageId)
      end
    elseif settings.selectedStageId and stages[settings.selectedStageId] then
      self:setStage(settings.selectedStageId)
    elseif self.settings.stageId == "" then
      -- we don't have their stage and we didn't roll them a random stage yet
      self:setStage(consts.RANDOM_STAGE_SPECIAL_VALUE)
    end
  end

  if settings.wantsRanked ~= nil then
    self:setWantsRanked(settings.wantsRanked)
  end

  if settings.panelId ~= nil then
    self:setPanels(settings.panelId)
  end

  if settings.levelData ~= nil then
    self:setLevelData(settings.levelData)
  end

  if settings.inputMethod ~= nil then
    self:setInputMethod(settings.inputMethod)
  end

  -- these are both simply not sent by the server for some messages so make sure they are there
  if settings.wantsReady ~= nil then
    self:setWantsReady(settings.wantsReady)
  end
  if settings.hasLoaded ~= nil then
    self:setLoaded(settings.hasLoaded)
  end
end

function Player:getInfo()
  local info = {}
  info.name = self.name
  info.level = self.settings.level
  info.difficulty = self.settings.difficulty
  info.speed = self.settings.speed
  info.characterId = self.settings.characterId
  info.selectedCharacterId = self.settings.selectedCharacterId
  info.stageId = self.settings.stageId
  info.selectedStageId = self.settings.selectedStageId
  info.panelId = self.settings.panelId
  info.wantsReady = tostring(self.settings.wantsReady)
  info.wantsRanked = tostring(self.settings.wantsRanked)
  info.inputMethod = self.settings.inputMethod
  info.publicId = self.publicId
  info.playerNumber = self.playerNumber
  info.isLocal = tostring(self.isLocal)
  info.human = tostring(self.human)
  info.wins = self.wins
  info.modifiedWins = self.modifiedWins

  return info
end

return Player