local class = require("common.lib.class")
local LevelData = require("common.data.LevelData")
local StackBehaviours = require("common.data.StackBehaviours")
local logger = require("common.lib.logger")
local MatchRules = require("common.data.MatchRules")
local GameModes = require("common.data.GameModes")
local consts = require("common.engine.consts")
require("common.lib.timezones")
local tableUtils = require("common.lib.tableUtils")
local InputCompression = require("common.data.InputCompression")
local ReplayV2 = require("common.compatibility.ReplayV2")

local REPLAY_VERSION = 3

---@class ReplayPanelSource
---@field sourceType ReplayPanelSourceType
---@field [string] any

---@class ReplayBaseStack
---@field stackType StackType

---@class ReplayStack : ReplayBaseStack
---@field levelData LevelData
---@field stackBehaviours StackBehaviours
---@field inputMethod InputMethod
---@field inputs string

---@class ReplaySimulatedStack : ReplayBaseStack
---@field attackSettings table
---@field healthSettings HealthSettings? nil for a stack that only attacks and can't lose

---@class GarbageFlow
---@field source integer index of the stack whose outgoing garbage queue is used as the source
---@field recipients integer[] stacks that consume the outgoing garbage

---@class StackMetadata
---@field stackIndex integer
---@field renderIndex integer?
---@field panelId string?
---@field characterId string?
---@field wins integer?
---@field publicId integer? nil for a simulated stack
---@field name string? nil for a simulated stack
---@field level integer? nil for a simulated stack or one played on a classic difficulty
---@field difficulty integer? the classic difficulty, nil for a simulated stack or one played on a level
---@field boost Boost? already part of the stack's level data, nil in modes without boosts
---@field analytics AnalyticsData? nil for a simulated stack
---@field challengeModeDifficulty integer? nil unless the stack is a challenge mode stage's
---@field stageIndex integer? nil unless the stack is a challenge mode stage's

---@class ReplayMetadata
---@field timestamp integer The time the replay got created as a system dependent timestamp; this denotes the start time
---@field stacks StackMetadata[]
---@field stageId string? The stage that was picked for the match on the machine saving the replay
---@field winnerIndex integer? index of the stack that won the match, the first of its team in a match with teams; nil if incomplete or the match concluded with a tie
---@field winnerId integer? publicId of the player that won the match; negative if unknown; nil if incomplete or the match concluded with a tie
---@field ranked boolean? If the match counted towards a ladder
---@field incomplete boolean? If the match was finished by an abort
---@field completed boolean? If the match that is represented by the replay has already finished
---@field gameId integer? The identifier for the game on the server it was played on
---@field duration integer? How long the game took in frames
---@field gameModeName ("timeattack" | "endless" | "vsSelf" | "training" | "challenge" | "VS" | "puzzle" | "freeForAll")?

---@class ReplayV3
---@field engineVersion string The engine version the replay was generated with
---@field replayVersion integer Indicates the version of the replay's data format
---@field panelSource ReplayPanelSource
---@field rules MatchRules
---@field stacks (ReplayStack|ReplaySimulatedStack)[]
---@field garbageFlows GarbageFlow[]
---@field metadata ReplayMetadata
---@overload fun(engineVersion: string, rules: MatchRules, panelSource: ReplayPanelSource): ReplayV3
local ReplayV3 = class(
---@param self ReplayV3
---@param engineVersion string
---@param rules MatchRules
---@param panelSource { [ReplayPanelSourceType]: any }
function(self, engineVersion, rules, panelSource)
  self.engineVersion = engineVersion
  self.replayVersion = REPLAY_VERSION
  self.rules = rules
  self.panelSource = panelSource
  self.stacks = {}
  self.garbageFlows = {}
  self.metadata = { stacks = {}, timestamp = to_UTC(os.time()) }
end)

-- so that json.encode always has the same basic structure
ReplayV3.keyOrder = {keyorder = {"engineVersion", "replayVersion", "panelSource", "rules", "stacks", "garbageFlows", "metadata"}}

---@enum ReplayPanelSourceType
ReplayV3.panelSourceTypes = { seedV1 = 1, puzzle = 2, seedV2 = 3 }
---@enum StackType
ReplayV3.stackTypes = { Stack = 1, SimulatedStack = 2 }

-- Creates the part of a replay that a player's stack is played again from
---@param levelData LevelData
---@param stackBehaviours StackBehaviours
---@param inputMethod InputMethod
---@param inputs string
---@return ReplayStack
function ReplayV3.createStack(levelData, stackBehaviours, inputMethod, inputs)
  return {
    stackType = ReplayV3.stackTypes.Stack,
    levelData = levelData,
    stackBehaviours = stackBehaviours,
    inputMethod = inputMethod,
    inputs = inputs,
  }
end

-- Creates what a replay says about how a stack looked
---@param stackIndex integer
---@param characterId string?
---@param panelId string?
---@param wins integer? how many matches its player had won before
---@return StackMetadata
function ReplayV3.createStackMetadata(stackIndex, characterId, panelId, wins)
  return {
    stackIndex = stackIndex,
    characterId = characterId,
    panelId = panelId,
    wins = wins,
  }
end

-- Adds who played the stack and on which level, or on which difficulty if the level data is a classic one
---@param metadata StackMetadata
---@param name string
---@param publicId integer?
---@param levelData LevelData
---@param shownLevel integer? the number of the level or difficulty, nil if the level data is no preset
---@param boost Boost? the one the level data was made with
function ReplayV3.addPlayerToMetadata(metadata, name, publicId, levelData, shownLevel, boost)
  metadata.name = name
  metadata.publicId = publicId
  if levelData.frameConstants.GARBAGE_HOVER then
    metadata.level = shownLevel
  else
    -- TODO: https://github.com/panel-attack/panel-game/issues/602
    metadata.difficulty = shownLevel
  end
  metadata.boost = boost
end

-- Returns who sends garbage to whom among the players. Attack engines aren't players, so theirs isn't included.
---@param stackInteraction StackInteractions
---@param stackCount integer
---@param teams integer[][]? the stacks of each team, which don't attack each other
---@return GarbageFlow[]
function ReplayV3.createGarbageFlows(stackInteraction, stackCount, teams)
  teams = teams or {}
  local garbageFlows = {}
  for source = 1, stackCount do
    local recipients = {}
    if stackInteraction == GameModes.StackInteractions.SELF then
      recipients[1] = source
    elseif stackInteraction == GameModes.StackInteractions.VERSUS then
      local team = tableUtils.first(teams, function(stackIndices) return tableUtils.contains(stackIndices, source) end)
      local allies = team or {source}
      for recipient = 1, stackCount do
        if not tableUtils.contains(allies, recipient) then
          recipients[#recipients + 1] = recipient
        end
      end
    end
    if #recipients > 0 then
      garbageFlows[#garbageFlows + 1] = {source = source, recipients = recipients}
    end
  end
  return garbageFlows
end

---@param ranked boolean
function ReplayV3:setRanked(ranked)
  self.metadata.ranked = ranked
end

---@param stageId string
function ReplayV3:setStage(stageId)
  self.metadata.stageId = stageId
end

-- set the duration in frames
---@param duration integer
function ReplayV3:setDuration(duration)
  self.metadata.duration = duration
end

---@param timestamp integer
function ReplayV3:setTimestamp(timestamp)
  self.metadata.timestamp = timestamp
end

function ReplayV3:generateFileName()
  local time = os.date("*t", self.metadata.timestamp)
  local filename = "v" .. self.engineVersion .. "-"
  filename = filename .. string.format("%04d-%02d-%02d-%02d-%02d-%02d", time.year, time.month, time.day, time.hour, time.min, time.sec)

  local namedPlayers = self.metadata.stacks
  if self.metadata.gameModeName == "freeForAll" then
    filename = filename .. "-" .. #self.stacks .. "-players"
    namedPlayers = {}
  end

  for i, player in ipairs(namedPlayers) do
    local stack = self.stacks[player.stackIndex]
    if stack.stackType == ReplayV3.stackTypes.Stack then
      ---@cast stack ReplayStack
      filename = filename .. "-" .. player.name
      if player.level then
        filename = filename .. "-L" .. player.level
      elseif player.difficulty then
        filename = filename .. "-Spd" .. stack.levelData.startingSpeed
        filename = filename .. "-Dif" .. player.difficulty
      end
    else
      ---@cast stack ReplaySimulatedStack
      if player.challengeModeDifficulty then
        filename = filename .. "-stage-" .. player.challengeModeDifficulty .. "-" .. (player.stageIndex or 0)
      end
    end
  end

  filename = filename .. "-" .. self.metadata.gameModeName

  if self.metadata.gameModeName == "VS" then
    if tableUtils.trueForAll(self.stacks, function(p) return p.stackType == ReplayV3.stackTypes.Stack end) then
      filename = filename .. (self.metadata.ranked and "ranked" or "casual")
    end

    if not self.metadata.incomplete then
      if self.metadata.winnerIndex then
        filename = filename .. "-P" .. self.metadata.winnerIndex .. "wins"
      else
        filename = filename .. "-draw"
      end
    end
  end

  if self.metadata.incomplete then
    filename = filename .. "-INCOMPLETE"
  end

  return filename
end

---@param outcome integer? index of the stack that won, the first of its team in a match with teams, 0 for a tie, nil for an aborted game
function ReplayV3:setOutcome(outcome)
  if outcome == nil then
    self.metadata.incomplete = true
    self.metadata.winnerIndex = nil
    self.metadata.winnerId = nil
  else
    self.metadata.incomplete = nil
    if outcome == 0 then
      -- it's a tie!
      self.metadata.winnerIndex = nil
      self.metadata.winnerId = nil
    else
      self.metadata.winnerIndex = outcome
      for i, player in ipairs(self.metadata.stacks) do
        if player.stackIndex == outcome and self.stacks[i].stackType == ReplayV3.stackTypes.Stack then
          self.metadata.winnerId = player.publicId
        end
      end
    end
  end
  self.metadata.completed = true
end

-- Returns whether the stack won the replay's match, alone or with its team
---@param replay ReplayV3
---@param stackIndex integer
---@return boolean
function ReplayV3.isStackWinner(replay, stackIndex)
  local winnerIndex = tonumber(replay.metadata.winnerIndex)
  if not winnerIndex then
    return false
  elseif not replay.rules.teams then
    return winnerIndex == stackIndex
  end
  local winningTeam = tableUtils.first(replay.rules.teams, function(team) return tableUtils.indexOf(team, winnerIndex) end)
  return winningTeam ~= nil and tableUtils.indexOf(winningTeam, stackIndex) ~= nil
end

-- Returns whether any players of the match play together, which nobody does in a free for all
---@return boolean
function ReplayV3:hasTeammates()
  local teams = self.rules.teams
  return teams ~= nil and tableUtils.trueForAny(teams, function(team) return #team > 1 end)
end

---@param pathSeparator ("/" | "\\")
function ReplayV3:generatePath(pathSeparator)
  local now = os.date("*t", self.metadata.timestamp)
  local sep = pathSeparator
  local path = "replays" .. sep .. "v" .. self.engineVersion .. sep .. string.format("%04d" .. sep .. "%02d" .. sep .. "%02d", now.year, now.month, now.day)

  if self:hasTeammates() then
    path = path .. sep .. "Teams"
  elseif self.metadata.gameModeName == "timeattack" then
    path = path .. sep .. "Time Attack"
  elseif self.metadata.gameModeName == "endless" then
    path = path .. sep .. "Endless"
  elseif self.metadata.gameModeName == "puzzle" then
    path = path .. sep .. "Puzzle"
  elseif self.metadata.gameModeName == "vsSelf" then
    path = path .. sep .. "Vs Self"
  elseif self.metadata.gameModeName == "training" then
    path = path .. sep .. "Training"
  elseif self.metadata.gameModeName == "challenge" then
    path = path .. sep .. "Challenge Mode"
  elseif self.metadata.gameModeName == "freeForAll" then
    path = path .. sep .. "Free For All"
  elseif self.metadata.gameModeName == "VS" then
    local names = {}
    for i, player in ipairs(self.metadata.stacks) do
      names[i] = player.name
    end
    -- sort player names alphabetically for folder name so we don't have a folder "a-vs-b" and also "b-vs-a"
    table.sort(names)
    path = path .. sep .. table.concat(names, "-vs-")
  else
    path = path .. sep .. "Unknown"
  end

  return path
end

---@param match Match
---@param replay ReplayV3
function ReplayV3.finalizeReplay(match, replay)
  if not replay.metadata.completed then
    for i, stack in ipairs(match.stacks) do
      if stack.TYPE == "Stack" then
        ---@cast stack Stack
        local replayCurrentStack = replay.stacks[i]
        ---@cast replayCurrentStack ReplayStack
        replayCurrentStack.inputs = InputCompression.compressInputTable(stack.confirmedInput)
      end
    end

    -- abort is functionally equivalent to #match.winners == 0
    if match.aborted then
      replay:setOutcome()
    else
      local winningTeam = match:getWinningTeam()
      if winningTeam then
        replay:setOutcome(tableUtils.indexOf(match.stacks, winningTeam[1]))
      elseif #match:getWinners() > 1 then
        replay:setOutcome(0)
      end
    end
  end
end

-- Returns whether the replay is one v048 recorded with garbage blocks over a row high touching sideways, which that version
-- matched wrongly, so it plays differently now
---@param replay ReplayV3
---@return boolean
function ReplayV3.hasBrokenGarbage(replay)
  if replay.engineVersion ~= consts.ENGINE_VERSIONS.LEVELDATA then
    return false
  end
  local stack = replay.stacks[2]
  ---@cast stack ReplaySimulatedStack
  if not (stack and stack.stackType == 2 and not stack.healthSettings) then
    return false
  end
  for _, attackPattern in ipairs(stack.attackSettings.attackPatterns) do
    if attackPattern.height > 1 and attackPattern.width <= 3 then
      return true
    end
  end
  return false
end

-- Returns whether a replay of the engine version can be watched on this version of the game
---@param engineVersion string
---@param hasBrokenGarbage boolean what ReplayV3.hasBrokenGarbage says of the replay
---@return boolean
function ReplayV3.canEngineVersionBeViewed(engineVersion, hasBrokenGarbage)
  return engineVersion <= consts.ENGINE_VERSION and engineVersion >= consts.VERSION_MIN_VIEW and not hasBrokenGarbage
end

---@param replay ReplayV3
function ReplayV3.replayCanBeViewed(replay)
  return ReplayV3.canEngineVersionBeViewed(replay.engineVersion, ReplayV3.hasBrokenGarbage(replay))
end

---@param replayData table
---@return ReplayV3
function ReplayV3.createFromV3Data(replayData)
  ---@diagnostic disable-next-line: param-type-mismatch
  replayData = setmetatable(replayData, ReplayV3)

  ---@cast replayData ReplayV3

  for i, stack in ipairs(replayData.stacks) do
    if stack.stackType == 1 then
      ---@cast stack ReplayStack
      if LevelData.validate(stack.levelData) then
        stack.levelData = setmetatable(stack.levelData, LevelData)
      end
      -- the startTimersWithSwapCount got retired in favor of delaySimulationUntil
      -- as there were no use cases in which it was set to a different value than 1, there should be no problems with a straight up replacement
---@diagnostic disable-next-line: undefined-field
      if stack.stackBehaviours.startTimersWithSwapCount and stack.stackBehaviours.startTimersWithSwapCount > 0 then
        stack.stackBehaviours.delaySimulationUntil = "firstSwap"
      end
    end
  end

  local winConditions = replayData.rules and replayData.rules.stackWinConditions
  if winConditions then
    for _, bySize in ipairs({MatchRules.StackWinConditions.CHAINS, MatchRules.StackWinConditions.COMBOS}) do
      if winConditions[bySize] then
        winConditions[bySize] = tableUtils.reassignIntegerKeysAfterJsonification(winConditions[bySize])
      end
    end
  end
  return replayData
end

-- creates a Replay from the table t which contains the deserialized data representation of a replay from network or file
-- use the completed flag to indicate whether the replay is done (functionally equivalent to being loaded from file at this time)
--   or whether it is in progress (functionally equivalent to getting the replay sent on joining a match as a spectator)
function ReplayV3.createFromTable(t, completed)
  local replay
  if not t then
    -- there was a problem reading the file
    return replay
  else
    if t.replayVersion == 3 then
      replay = ReplayV3.createFromV3Data(t)
      t.metadata.completed = completed
    else
      if not t.replayVersion then
        replay = ReplayV2.createFromLegacyReplay(t)
      elseif tonumber(t.replayVersion) == 2 then
        replay = ReplayV2.createFromV2Data(t)
      end

      if completed ~= nil then
        replay.completed = completed
      end
      replay = ReplayV3.loadFromV2Replay(replay)
    end
  end

  return replay
end

--- Checks that a replay has the fields the replay details and playback read, so a file saved incompletely or by an
--- older version is refused before changing scenes instead of crashing them. Raises an error naming the missing field.
---@param replay ReplayV3
---@return boolean valid
function ReplayV3.validate(replay)
  assert(replay.engineVersion, "Missing engine version")
  assert(replay.metadata.stacks, "Missing stack metadata")
  for _, metadata in ipairs(replay.metadata.stacks) do
    assert(replay.stacks[metadata.stackIndex], "Missing stack index")
  end

  if ReplayV3.replayCanBeViewed(replay) then
    assert(replay.rules, "Missing match rules")
    assert(replay.panelSource, "Missing panel source")
    assert(replay.garbageFlows, "Missing garbage flows")
    for _, stack in ipairs(replay.stacks) do
      if stack.stackType == ReplayV3.stackTypes.Stack then
        ---@cast stack ReplayStack
        assert(LevelData.validate(stack.levelData), "Missing level settings")
      elseif stack.stackType == ReplayV3.stackTypes.SimulatedStack then
        ---@cast stack ReplaySimulatedStack
        assert(stack.attackSettings and stack.attackSettings.attackPatterns, "Missing attack settings")
      end
    end
  end
  return true
end

---@param v2Replay ReplayV2
---@return ReplayV3
function ReplayV3.loadFromV2Replay(v2Replay)
  local stacksActive

  if v2Replay.gameMode.stackInteraction == GameModes.StackInteractions.ATTACK_ENGINE then
    stacksActive = 1
  else
    stacksActive = #v2Replay.players - 1
  end

  local timeLimit
  if v2Replay.gameMode.timeLimit then
    timeLimit = v2Replay.gameMode.timeLimit * 60
  end
  ---@type MatchRules
  local rules = {
    doCountdown = v2Replay.gameMode.doCountdown,
    matchEndConditions = { STACKS_ACTIVE = stacksActive, TIME_LIMIT = timeLimit },
    matchWinRuleset = { { GAME_OVER_CLOCK = "HIGHEST" } },
    -- other conditions were not part of replays in v2
    stackOverConditions = { HEALTH = 0 },
    -- StackWinConditions were always empty in v2 replays
    stackWinConditions = {},
    stackSetupModifications = {}
  }

  local panelSource = {
    sourceType = ReplayV3.panelSourceTypes.seedV1,
    seed = v2Replay.seed,
    allowAdjacentColorsOnStartingBoard = tableUtils.trueForAll(v2Replay.players, function(p) return (not p.human) or p.settings.allowAdjacentColors end),
    shockEnabled = (v2Replay.gameMode.stackInteraction ~= GameModes.StackInteractions.NONE)
  }

  local replay = ReplayV3(v2Replay.engineVersion, rules, panelSource)

  replay.metadata.stageId = v2Replay.stageId
  replay.metadata.timestamp = v2Replay.timestamp
  replay.metadata.winnerIndex = v2Replay.winnerIndex
  replay.metadata.winnerId = v2Replay.winnerId
  replay.metadata.ranked = v2Replay.ranked
  replay.metadata.completed = v2Replay.completed
  replay.metadata.gameId = v2Replay.gameId
  replay.metadata.duration = v2Replay.duration

  if v2Replay.gameMode.stackInteraction == GameModes.StackInteractions.ATTACK_ENGINE then
    local v2Player = v2Replay.players[1]
    local behaviours = {
      passiveRaise = true,
      allowManualRaise = true,
      swapStallingMode = 0,
      swapStallingPunish = 0,
    }
    replay.stacks[1] = {
      stackType = ReplayV3.stackTypes.Stack,
      levelData = v2Player.settings.levelData,
      stackBehaviours = behaviours,
      inputMethod = v2Player.settings.inputMethod,
      inputs = v2Player.settings.inputs,
    }

    replay.stacks[2] = {
      stackType = ReplayV3.stackTypes.SimulatedStack,
      attackSettings = v2Player.settings.attackEngineSettings
    }

    local metadata = {
      publicId = v2Player.publicId,
      name = v2Player.name,
      stackIndex = 1,
      wins = v2Player.wins,
      characterId = v2Player.settings.characterId,
      panelId = v2Player.settings.panelId,
      level = v2Player.settings.level,
      difficulty = v2Player.settings.difficulty,
      analytics = v2Player.analytics
    }
    replay.metadata.stacks[1] = metadata
    replay.metadata.stacks[2] = {
      panelId = v2Player.settings.panelId,
      stackIndex = 2,
    }

    replay.garbageFlows[#replay.garbageFlows+1] = {
      source = 2,
      recipients = { 1 },
    }
  else
    for i, v2Player in ipairs(v2Replay.players) do
      if v2Player.human then
        ---@type StackBehaviours
        local behaviours = {
          passiveRaise = true,
          allowManualRaise = true,
          swapStallingMode = 0,
          swapStallingPunish = 0,
        }
        ---@type ReplayStack
        local replayStack = {
          stackType = ReplayV3.stackTypes.Stack,
          levelData = v2Player.settings.levelData,
          stackBehaviours = behaviours,
          inputMethod = v2Player.settings.inputMethod,
          inputs = v2Player.settings.inputs,
        }
        replay.stacks[i] = replayStack

        if v2Player.settings.allowAdjacentColors then
          replayStack.levelData.adjacentDenialFrequency = 0
        else
          replayStack.levelData.adjacentDenialFrequency = 1
        end

        ---@type StackMetadata
        local metadata = {
          publicId = v2Player.publicId,
          name = v2Player.name,
          stackIndex = i,
          wins = v2Player.wins,
          characterId = v2Player.settings.characterId,
          panelId = v2Player.settings.panelId,
          level = v2Player.settings.level,
          difficulty = v2Player.settings.difficulty,
          analytics = v2Player.analytics
        }
        replay.metadata.stacks[i] = metadata
      else
        ---@type ReplaySimulatedStack
        local replayStack = {
          stackType = ReplayV3.stackTypes.SimulatedStack,
          attackSettings = v2Player.settings.attackEngineSettings,
          healthSettings = v2Player.settings.healthSettings
        }

        replay.stacks[i] = replayStack

        ---@type StackMetadata
        local metadata = {
          stackIndex = i,
          wins = v2Player.wins,
          characterId = v2Player.settings.characterId,
          panelId = v2Player.settings.panelId,
          stageIndex = v2Player.settings.level,
          challengeModeDifficulty = v2Player.settings.difficulty
        }
        replay.metadata.stacks[i] = metadata
      end
    end

    replay.garbageFlows = ReplayV3.createGarbageFlows(v2Replay.gameMode.stackInteraction, #v2Replay.players)
  end

  if v2Replay.gameMode.stackInteraction == GameModes.StackInteractions.NONE then
    if v2Replay.gameMode.timeLimit then
      replay.metadata.gameModeName = "timeattack"
    else
      replay.metadata.gameModeName = "endless"
    end
  elseif v2Replay.gameMode.stackInteraction == GameModes.StackInteractions.SELF then
    replay.metadata.gameModeName = "vsSelf"
  elseif v2Replay.gameMode.stackInteraction == GameModes.StackInteractions.ATTACK_ENGINE then
    replay.metadata.gameModeName = "training"
  elseif v2Replay.gameMode.stackInteraction == GameModes.StackInteractions.VERSUS then
    if tableUtils.trueForAny(v2Replay.players, function(p) return not p.human end) then
      replay.metadata.gameModeName = "challenge"
    else
      replay.metadata.gameModeName = "VS"
    end
  end

  return replay
end


return ReplayV3