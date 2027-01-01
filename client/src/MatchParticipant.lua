local class = require("common.lib.class")
local consts = require("common.engine.consts")
local Signal = require("common.lib.signal")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local CharacterLoader = require("client.src.mods.CharacterLoader")
local StageLoader = require("client.src.mods.StageLoader")
local ModController = require("client.src.mods.ModController")

---A set of settings that are modifiable by participants prior to starting a match
---@class ParticipantSettings
---@field selectedCharacterId string id of the selected (bundle) character
---@field characterId string id of the actually used character
---@field selectedStageId string id of the selected (bundle) stage
---@field stageId string id of the actually used stage
---@field panelId string id of the panelSet used to source shock garbage images
---@field wantsReady boolean
---@field attackEngineSettings table
---@field inputMethod InputMethod? how a player plays, nil for a participant that isn't one
---@field lockCharacterAndStage boolean? if true, prevents character and stage from being refreshed between matches

---@class MatchParticipant
---@field name string the name of the participant for display
---@field wins integer number of wins gained within the room
---@field modifiedWins integer number of wins to be added to wins for display
---@field winrate number percentage of wins relative to matches played in the room (without ties I think)
---@field settings ParticipantSettings
---@field hasLoaded boolean if all assets needed for this participant have been loaded
---@field ready boolean if the participant is ready to start the game (wants to and actually is)
---@field human boolean if the participant is a human
---@field isLocal boolean if the participant is controlled by a local player
---@field playerNumber integer the (external) id for the player within the room; used to assign server messages to the correct player when spectating

-- a match participant represents the minimum spec for a what constitutes a "player" in a battleRoom / match
---@class MatchParticipant : Signal
---@overload fun(): MatchParticipant
local MatchParticipant = class(
function(self)
  self.name = "participant"
  self.settings = {
    selectedCharacterId = consts.RANDOM_CHARACTER_SPECIAL_VALUE,
    selectedStageId = consts.RANDOM_STAGE_SPECIAL_VALUE,
    panelId = config.panels,
  }
  self.human = false

  self:reset()

  Signal.turnIntoEmitter(self)
  self:createSignal("winsChanged")
  self:createSignal("winrateChanged")
  self:createSignal("panelIdChanged")
  self:createSignal("stageIdChanged")
  self:createSignal("selectedStageIdChanged")
  self:createSignal("characterIdChanged")
  self:createSignal("selectedCharacterIdChanged")
  self:createSignal("wantsReadyChanged")
  self:createSignal("readyChanged")
  self:createSignal("hasLoadedChanged")
  self:createSignal("attackEngineSettingsChanged")
end)

function MatchParticipant:reset()
  self.wins = 0
  self.modifiedWins = 0
  self.winrate = 0
  self.settings.wantsReady = false
  self.ready = false
  self.hasLoaded = false
end

-- returns the count of wins modified by the `modifiedWins` property
function MatchParticipant:getWinCountForDisplay()
  return self.wins + self.modifiedWins
end

function MatchParticipant:setWinCount(count)
  self.wins = count
  self:emitSignal("winsChanged", self:getWinCountForDisplay())
end

-- Sets the number of wins added to the player's wins for display, no lower than 0.
---@param count integer
function MatchParticipant:setModifiedWins(count)
  self.modifiedWins = math.max(0, count)
  self:emitSignal("winsChanged", self:getWinCountForDisplay())
end

function MatchParticipant:incrementWinCount()
  self:setWinCount(self.wins + 1)
end

function MatchParticipant:setWinrate(winrate)
  self.winrate = winrate
  self:emitSignal("winrateChanged", winrate)
end

function MatchParticipant:setStage(stageId)
  if stageId ~= self.settings.selectedStageId then
    self.settings.selectedStageId = StageLoader.resolveStageSelection(stageId)
    self:emitSignal("selectedStageIdChanged", self.settings.selectedStageId)
  end
  -- even if it's the same stage as before, refresh the pick, cause it could be bundle or random
  self:refreshStage()
end

function MatchParticipant:refreshStage()
  local currentId = self.settings.stageId
  self.settings.stageId = StageLoader.resolveBundle(self.settings.selectedStageId)
  if currentId ~= self.settings.stageId then
    self:emitSignal("stageIdChanged", self.settings.stageId)
    if not stages[self.settings.stageId].fullyLoaded then
      logger.debug("Loading stage " .. self.settings.stageId .. " as part of refreshStage for player " .. self.name)
      ModController:loadModFor(stages[self.settings.stageId], self)
      if self.isLocal then
        self:setLoaded(false)
      end
    end
  end
end

function MatchParticipant:setCharacter(characterId)
  if characterId ~= self.settings.selectedCharacterId or not self.settings.selectedCharacterId then
    if characters[characterId] then
      self.settings.selectedCharacterId = characterId
    else
      self.settings.selectedCharacterId = consts.RANDOM_CHARACTER_SPECIAL_VALUE
    end
    self:emitSignal("selectedCharacterIdChanged", self.settings.selectedCharacterId)
  end
  -- even if it's the same character as before, refresh the pick, cause it could be bundle or random
  self:refreshCharacter()
end

-- Picks the character along with the stage and the panels it names, where they are installed
---@param characterId string
function MatchParticipant:setCharacterWithStageAndPanels(characterId)
  local character = characters[characterId]
  if character.panels and panels[character.panels] then
    self:setPanels(character.panels)
  end
  if character.stage and stages[character.stage] then
    self:setStage(character.stage)
  end
  self:setCharacter(characterId)
end

function MatchParticipant:refreshCharacter()
  local currentId = self.settings.characterId
  self.settings.characterId = CharacterLoader.resolveBundle(self.settings.selectedCharacterId)
  if currentId ~= self.settings.characterId then
    self:emitSignal("characterIdChanged", self.settings.characterId)
    if not characters[self.settings.characterId].fullyLoaded then
      logger.debug("Loading character " .. self.settings.characterId .. " as part of refreshCharacter for player " .. self.name)
      ModController:loadModFor(characters[self.settings.characterId], self)
      if self.isLocal then
        self:setLoaded(false)
      end
    end
  end
end

-- Returns whether character select offers the character selection: random or a shown character
---@param characterId string
---@return boolean
local function isOfferedCharacter(characterId)
  return characterId == consts.RANDOM_CHARACTER_SPECIAL_VALUE or tableUtils.contains(visibleCharacters, characterId)
end

-- Returns whether the stage carousel offers the stage selection: random or a shown stage
---@param stageId string
---@return boolean
local function isOfferedStage(stageId)
  return stageId == consts.RANDOM_STAGE_SPECIAL_VALUE or tableUtils.contains(visibleStages, stageId)
end

-- Mods can be disabled while a participant still references them, either as the selection itself
-- or as the concrete mod a random/bundle selection resolved to; re-resolve so no disabled mod stays in use.
-- A character or stage selection that is hidden goes to random too, and a panel set that is hidden or off to the carousel's
-- first entry, since they are no longer offered.
function MatchParticipant:refreshDisabledSelections()
  if not characters[self.settings.selectedCharacterId] or not isOfferedCharacter(self.settings.selectedCharacterId) then
    self:setCharacter(consts.RANDOM_CHARACTER_SPECIAL_VALUE)
  elseif not characters[self.settings.characterId] then
    self:refreshCharacter()
  end

  if not stages[self.settings.selectedStageId] or not isOfferedStage(self.settings.selectedStageId) then
    self:setStage(consts.RANDOM_STAGE_SPECIAL_VALUE)
  elseif not stages[self.settings.stageId] then
    self:refreshStage()
  end

  if not tableUtils.contains(visiblePanels, self.settings.panelId) then
    self:setPanels(visiblePanels[1])
  end
end

function MatchParticipant:setPanels(panelId)
  if panelId ~= self.settings.panelId then
    if panels[panelId] then
      self.settings.panelId = panelId
    else
      self.settings.panelId = config.panels
    end
    -- panels are always loaded so no loading is necessary

    self:emitSignal("panelIdChanged", self.settings.panelId)
  end
end

function MatchParticipant:setWantsReady(wantsReady)
  if wantsReady ~= self.settings.wantsReady then
    self.settings.wantsReady = wantsReady
    self:emitSignal("wantsReadyChanged", wantsReady)
  end
end

function MatchParticipant:setReady(ready)
  if ready ~= self.ready then
    self.ready = ready
    self:emitSignal("readyChanged", ready)
  end
end

function MatchParticipant:setLoaded(hasLoaded)
  if hasLoaded ~= self.hasLoaded then
    self.hasLoaded = hasLoaded
    self:emitSignal("hasLoadedChanged", hasLoaded)
  end
end

-- duality of attackEngineSettings:
-- In local play / replays the player sending the attacks should be setup as a separate player because it is its own stack
-- In online play it could be important for each player to have their own settings so that on Match:start a fitting player/stack can get generated
function MatchParticipant:setAttackEngineSettings(attackEngineSettings)
  if attackEngineSettings ~= self.settings.attackEngineSettings then
    self.settings.attackEngineSettings = attackEngineSettings
    self:emitSignal("attackEngineSettingsChanged", attackEngineSettings)
  end
end

-- a callback that runs whenever a match ended
---@param match ClientMatch
function MatchParticipant:onMatchEnded(match)
   -- to prevent the game from instantly restarting, unready all players
   if self.human then
    self:setWantsReady(false)
   end
  if not self.settings.lockCharacterAndStage then
    self:refreshCharacter()
    self:refreshStage()
  end
end

function MatchParticipant:isHuman()
  return self.human
end

-- Returns whether the participant is a person playing on this device by touch
---@return boolean
function MatchParticipant:isLocalTouchPlayer()
  return self.isLocal and self.human and self.settings.inputMethod == "touch"
end

-- Returns the participant's own settings for its stack, none for a participant that isn't human
---@return StackSettings
function MatchParticipant:getStackSettings()
  return {}
end

-- Gives up the input device the participant plays with, for one that plays with a device
function MatchParticipant:unrestrictInputs()
end

-- Adds the engine stack the participant plays to the match
---@param match Match
---@param stackSettings StackSettings
---@return BaseStack
function MatchParticipant:createEngineStack(match, stackSettings)
  error("Did not implement createEngineStack")
end

---@param engineStack BaseStack
---@param stackSettings StackSettings
---@return PlayerStack | ChallengeModePlayerStack
function MatchParticipant:createClientStack(engineStack, stackSettings)
  error("Did not implement createClientStack")
end

return MatchParticipant