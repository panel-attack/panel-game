local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local GameModes = require("common.data.GameModes")
local BaseStack = require("common.engine.BaseStack")
local SimulatedStack = require("common.engine.SimulatedStack")
local Stack = require("common.engine.Stack")
require("common.engine.checkMatches")
local consts = require("common.engine.consts")
local utf8 = require("common.lib.utf8Additions")
local GeneratorSource = require("common.engine.GeneratorSource")
local PuzzleSource    = require("common.engine.PuzzleSource")
local LegacyPanelSource = require("common.compatibility.LegacyPanelSource")
local InputCompression = require("common.data.InputCompression")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local ReplayV3 = require("common.data.ReplayV3")
local MatchRules = require("common.data.MatchRules")
local GarbageRouter = require("common.engine.GarbageRouter")

-- What the player of a stack did in a match that ended
---@class StackPerformance
---@field framesSurvived integer until the match was decided if they were still in
---@field healthLeft integer
---@field garbageLinesSent number a multiple of 0.5

---@class Match
---@field stacks (Stack | SimulatedStack)[] The stacks to run as part of the match
---@field garbageTargets BaseStack[][] assignments by index where each stack's garbage is directed
---@field garbageSources table<BaseStack, BaseStack[]> assignments by index where each stack's incoming garbage comes from
---@field engineVersion string
---@field rules MatchRules
---@field doCountdown boolean if a countdown is performed at the start of the match; mirror of rules.doCountdown for easier access
---@field panelSource (PanelSource | LegacyPanelSource | PuzzleSource | GeneratorSource)
---@field timeLimit integer? if the game automatically ends after a certain time
---@field puzzle table
---@field startTimestamp integer
---@field createTime number
---@field timeSpentRunning number
---@field maxTimeSpentRunning number
---@field clock integer
---@field ended boolean
---@field gameOverClock integer?
---@field aborted boolean the game stopped in the middle because of crash, desync, game leave, online player left, etc.
---@field stackInteraction StackInteractions? TODO: nothing sets it on a Match, see https://github.com/panel-attack/panel-game/issues/920
---@field stacksByTeam (Stack | SimulatedStack)[][]? the stacks of each team of a match with teams, set once the match started
---@field garbageRouter GarbageRouter moves the garbage between the stacks, set once the match started
---@field slowestClock integer the clock of the stack furthest behind of those still in, math.huge if all are out
---@field hasRunInStep boolean[] by stack index, whether the stack ran in the latest step of Match:run
---@field savedStackCopies table<integer, table> by stack index, the state from before a debug rollback until it is checked
---@field debug MatchDebugConfig internal debug configuration that defaults to non-debug values

---@class MatchDebugConfig
---@field vsFramesBehind integer

-- A match is a particular instance of the game, for example 1 time attack round, or 1 vs match
---@class Match
---@overload fun(panelSource: PanelSource, matchRules: MatchRules): Match
local Match = class(
---@param self Match
---@param matchRules MatchRules
---@param panelSource PanelSource
function(self, panelSource, matchRules)
  self.stacks = {}
  self.savedStackCopies = {}
  self.hasRunInStep = {}
  self.garbageTargets = {}
  self.garbageSources = {}
  self.engineVersion = consts.ENGINE_VERSION

  assert(matchRules)
  assert(panelSource)
  self.panelSource = panelSource
  self.rules = matchRules
  self.doCountdown = self.rules.doCountdown

  if self.rules.matchEndConditions[MatchRules.MatchEndConditions.TIME_LIMIT] then
    self.timeLimit = self.rules.matchEndConditions[MatchRules.MatchEndConditions.TIME_LIMIT]
  end

  self.timeSpentRunning = 0
  self.maxTimeSpentRunning = 0
  self.createTime = love.timer.getTime()
  ---@diagnostic disable-next-line: param-type-mismatch
  self.startTimestamp = os.time(os.date("*t"))
  self.clock = 0
  self.ended = false
  self.aborted = false

  self.debug = {
    vsFramesBehind = 0
  }
end
)

Match.TYPE = "Match"

-- returns the players that won the match in a table
-- returns a single winner if there was a clear winner
-- returns multiple winners if there was a tie (or the game mode had no win conditions)
-- returns an empty table if there was no winner due to the game not finishing / getting aborted
-- the function caches the result of the first call so it should only be called when the match has ended
---@return BaseStack[]
function Match:getWinners()
  if self.winners then
    return self.winners
  end

  -- game over is handled on the stack level and results in stack:game_ended() = true
  -- win conditions are in ORDER, meaning if stack A met win condition 1 and stack B met win condition 2, stack A wins
  -- while if both stacks meet win condition 1 and stack B meets win condition 2, stack B wins

  local teams = self:getStacksByTeam()
  local bestTeams = tableUtils.filter(teams, function(stacks)
    return not tableUtils.trueForAny(teams, function(otherStacks) return self:isTeamBetterThanOther(otherStacks, stacks) end)
  end)

  self.winners = {}
  for _, stacks in ipairs(bestTeams) do
    tableUtils.appendToList(self.winners, stacks)
  end

  return self.winners
end

-- Returns the stacks of the team that won, nil if several tied or none won.
---@return (Stack | SimulatedStack)[]?
function Match:getWinningTeam()
  local winners = self:getWinners()
  local team = tableUtils.first(self:getStacksByTeam(), function(stacks) return tableUtils.indexOf(stacks, winners[1]) end)
  if team and #team == #winners then
    return team
  end
end

-- Returns the stacks of each team, each stack being its own team in a match without teams.
---@return (Stack | SimulatedStack)[][]
function Match:getStacksByTeam()
  if self.stacksByTeam then
    return self.stacksByTeam
  end
  if not self.rules.teams then
    return tableUtils.map(self.stacks, function(stack) return {stack} end)
  end
  return tableUtils.map(self.rules.teams, function(team)
    return tableUtils.map(team, function(stackIndex) return self.stacks[stackIndex] end)
  end)
end

-- Returns if a team finished ahead of another, which the first criteria of the rules' matchWinRuleset that differs between them decides
---@param stacks (Stack | SimulatedStack)[] the stacks of the team
---@param otherStacks (Stack | SimulatedStack)[] the stacks of the other team
---@return boolean
function Match:isTeamBetterThanOther(stacks, otherStacks)
  for _, winCondition in ipairs(self.rules.matchWinRuleset) do
    for criteria, order in pairs(winCondition) do
      local result, otherResult = self:getTeamResult(stacks, criteria), self:getTeamResult(otherStacks, criteria)
      if result ~= otherResult then
        return (result > otherResult) == (order == MatchRules.orders.HIGHEST)
      end
    end
  end
  return false
end

-- Returns a team's result by criteria: the frame its last stack went out on, its scores added up, or how long its last stack played.
-- A stack that ran ahead and went out after the match with teams was decided counts as still running.
---@param stacks (Stack | SimulatedStack)[]
---@param criteria MatchWinCriteria
---@return number
function Match:getTeamResult(stacks, criteria)
  if criteria == MatchRules.MatchWinCriterias.GAME_OVER_CLOCK then
    local teamGameOverClock = self:getTeamGameOverClock(stacks) or math.huge
    if self.rules.teams and self.gameOverClock and teamGameOverClock > self.gameOverClock then
      return math.huge
    end
    return teamGameOverClock
  end

  local result = 0
  for _, stack in ipairs(stacks) do
    if criteria == MatchRules.MatchWinCriterias.SCORE then
      result = result + stack.score
    elseif criteria == MatchRules.MatchWinCriterias.TIME then
      result = math.max(result, stack:getConfirmedInputCount())
    else
      error("Unknown win criteria " .. tostring(criteria))
    end
  end
  return result
end

-- Rolls back every stack that ran past clockGoal, for debugCheckDivergence to compare it once it is back where it was.
---@param clockGoal integer
function Match:debugRollbackAndCaptureState(clockGoal)
  for i, stack in ipairs(self.stacks) do
    self.savedStackCopies[i] = nil
    if stack.clock > clockGoal then
      self.savedStackCopies[i] = {}
      stack:saveIntoRollbackCopy(self.savedStackCopies[i])
      assert(self:rollbackToFrame(stack, clockGoal))
    end
  end
end

-- errors if the stack caught back up to the clock of its saved copy but ended up with a different state
---@param stack BaseStack
---@param savedCopy table? the copy captured before the debug rollback
---@param label string
---@return table? savedCopy nil once the stack has been checked
local function checkDivergence(stack, savedCopy, label)
  if savedCopy and savedCopy.stackData.clock == stack.clock then
    local currentStackCopy = {}
    stack:saveIntoRollbackCopy(currentStackCopy)
    if not tableUtils.deep_content_equal(currentStackCopy, savedCopy) then
      error("Stack " .. label .. " has diverged after rollback")
    end
    return nil
  end

  return savedCopy
end

function Match:debugCheckDivergence()
  for i, stack in ipairs(self.stacks) do
    self.savedStackCopies[i] = checkDivergence(stack, self.savedStackCopies[i], "P" .. i)
  end
end

---@return integer[] runsPerStack
function Match:run()
  local startTime = love.timer.getTime()

  local runs = {}

  for i, _ in ipairs(self.stacks) do
    runs[i] = 0
  end

  local hasRunInStep = self.hasRunInStep
  local runsSoFar = 0
  repeat
    local hasAStackRun = false
    self.slowestClock = self:findSlowestClock()
    for i, stack in ipairs(self.stacks) do
      hasRunInStep[i] = self:shouldRun(stack, runsSoFar)
      if hasRunInStep[i] then
        self:pushGarbageToStack(stack)
        stack.oldestFrameNeeded = self:findOldestFrameNeeded(stack)
        stack:run()
        self.garbageRouter:readAttacksOfStack(stack)

        runs[i] = runs[i] + 1
        hasAStackRun = true
      end
    end

    self:updateClock()

    -- Since the stacks can affect each other, don't save rollback until after all have run
    for i, stack in ipairs(self.stacks) do
      if hasRunInStep[i] then
        stack:updateFramesBehind(self.clock)
        if self.alwaysSaveRollbacks or stack.oldestFrameNeeded <= stack.clock then
          stack:saveForRollback()
        end
      end
    end

    self.garbageRouter:aimAttacksAndRollBackStacks()

    self:debugCheckDivergence()

    runsSoFar = runsSoFar + 1
  until not hasAStackRun

  local endTime = love.timer.getTime()
  local timeDifference = endTime - startTime
  self.timeSpentRunning = self.timeSpentRunning + timeDifference
  self.maxTimeSpentRunning = math.max(self.maxTimeSpentRunning, timeDifference)

  return runs
end

-- Returns the clock of the stack furthest behind of those still in, math.huge if all are out. What happened before it is final.
---@return number
function Match:findSlowestClock()
  local slowestClock = math.huge
  for _, stack in ipairs(self.stacks) do
    if not stack:hasEndedForGood() then
      slowestClock = math.min(slowestClock, stack:getFinalClock())
    end
  end
  return slowestClock
end

-- Hands the stack the garbage that lands on it on the frame it runs next.
---@param stack BaseStack
function Match:pushGarbageToStack(stack)
  local garbageDelivery = self.garbageRouter:takeGarbageLandingOnStack(stack)
  if garbageDelivery then
    stack:receiveGarbage(garbageDelivery)
  end
end

-- Returns the oldest frame the stack may still have to go back to, for a late attack or for inputs of its own that aren't final,
-- math.huge if there is none.
---@param stack BaseStack
---@return number
function Match:findOldestFrameNeeded(stack)
  local firstReplaceableInput = stack.acknowledgedInputCount or math.huge
  return math.min(firstReplaceableInput, self.slowestClock + GARBAGE_DELAY_LAND_TIME)
end

-- Takes the inputs of a stack played here as the server passed them on, which it can't replace anymore. They are what was played
-- unless the server gave up for the player, which takes the stack back to that frame and drops all it played from there on.
---@param stack Stack
---@param inputs string
---@return boolean hasServerGivenUp if the server gave up for the player
function Match:acknowledgeInputs(stack, inputs)
  local frame = stack.acknowledgedInputCount + utf8.len(inputs)
  local hasServerGivenUp = inputs:sub(-1) == KeyDataEncoding.giveUp and stack.confirmedInput[frame] ~= KeyDataEncoding.giveUp
  if hasServerGivenUp then
    self:dropInputsFromFrame(stack, frame)
    stack:receiveConfirmedInput(KeyDataEncoding.giveUp)
  end
  stack.acknowledgedInputCount = frame
  return hasServerGivenUp
end

-- Takes back a stack's inputs from a frame on, rolling the stack back if it already played them
---@param stack Stack
---@param frame integer the first frame whose input is dropped
function Match:dropInputsFromFrame(stack, frame)
  if stack.clock >= frame then
    assert(self:rollbackToFrame(stack, frame - 1), "can't roll back from frame " .. stack.clock .. " to " .. frame - 1)
  end
  for i = #stack.confirmedInput, frame, -1 do
    stack.confirmedInput[i] = nil
  end
end

-- attempt to rollback the specified stack to the specified stopWatch
---@param stack BaseStack
---@param stopWatch integer
---@return boolean success
function Match:rollbackToStopWatch(stack, stopWatch)
  return self:rollbackToFrame(stack, stopWatch + (stack.clock - stack.stopWatch))
end

-- attempt to rollback the specified stack to the specified frame
---@param stack BaseStack
---@param clock integer
---@return boolean success
function Match:rollbackToFrame(stack, clock)
  if stack:rollbackRewindToFrame(clock, false) then
    self.garbageRouter:onStackRolledBack(stack)
    return true
  end

  return false
end

-- rewind is ONLY to be used for replay playback as it relies on all stacks being at the same clock time
-- and also uses slightly different data required only in a both-sides rollback scenario that would never occur for online rollback
-- A stack that went out before clock stays as it is.
---@param clock integer
function Match:rewindToFrame(clock)
  if clock < 0 then
    return
  end
  local failed = false
  for i, stack in ipairs(self.stacks) do
    local hasStackReachedClock = stack.clock >= clock
    if hasStackReachedClock then
      if not stack:rollbackRewindToFrame(clock, true) then
        failed = true
        break
      end
      self.garbageRouter:onStackRolledBack(stack)
    end
  end
  if not failed then
    self.clock = clock
    self.ended = false
    self.winners = nil
  end
end

-- updates the match clock to the clock time of the player furthest into the game
-- also triggers the danger music from time running out if a timeLimit was set
function Match:updateClock()
  for i, stack in ipairs(self.stacks) do
    if stack.clock > self.clock then
      self.clock = stack.clock
    end
  end
end

function Match:start()
  if self.rules.teams then
    self:validateTeams()
    self.stacksByTeam = self:getStacksByTeam()
  end

  for _, stack in ipairs(self.stacks) do
    stack:setCountdown(self.doCountdown)
    stack:starting_state()
    -- always need clock 0 as a base for rollback
    stack:saveForRollback()
  end

  self.garbageRouter = GarbageRouter(self)
end

-- Errors unless every stack is in exactly one team and the match has more teams than it ends with.
function Match:validateTeams()
  local isInATeam = {}
  for _, team in ipairs(self.rules.teams) do
    for _, stackIndex in ipairs(team) do
      assert(self.stacks[stackIndex], "a team has stack " .. stackIndex .. " but the match has " .. #self.stacks)
      assert(not isInATeam[stackIndex], "stack " .. stackIndex .. " is in two teams")
      isInATeam[stackIndex] = true
    end
  end
  for stackIndex = 1, #self.stacks do
    assert(isInATeam[stackIndex], "stack " .. stackIndex .. " is in no team")
  end

  local teamsActive = self.rules.matchEndConditions[MatchRules.MatchEndConditions.TEAMS_ACTIVE]
  assert(not teamsActive or teamsActive < #self.rules.teams, "the match would end before it starts")
end

---@return ReplayV3
function Match:createNewReplay()
  local replay = ReplayV3(self.engineVersion, self.rules, self.panelSource:toReplaySource())

  for i, stack in ipairs(self.stacks) do
    replay.stacks[i] = stack:toReplayStack()
  end

  if not self.rules.teams then
    for senderIndex, targets in ipairs(self.garbageTargets) do
      local recipients = {}
      for _, recipient in ipairs(targets) do
        recipients[#recipients+1] = tableUtils.indexOf(self.stacks, recipient)
      end

      replay.garbageFlows[#replay.garbageFlows+1] = {
        source = senderIndex,
        recipients = recipients
      }
    end
  end

  return replay
end

---@param replay ReplayV3
---@return Match
function Match.createFromReplay(replay)
  local panelSource
  local rps = replay.panelSource

  if rps.sourceType == ReplayV3.panelSourceTypes.seedV1 then
    panelSource = LegacyPanelSource(rps.seed, rps.shockEnabled)
    panelSource:setAllowAdjacentColorsOnStartingBoard(rps.allowAdjacentColorsOnStartingBoard)
    -- allowAdjacentColor is respectively modified on each cloned panelSource as the field can be unique per stack
  elseif rps.sourceType == ReplayV3.panelSourceTypes.puzzle then
    panelSource = PuzzleSource(rps.puzzleString, rps.panelBuffer, rps.garbagePanelBuffer)
  elseif rps.sourceType == ReplayV3.panelSourceTypes.seedV2 then
    panelSource = GeneratorSource(rps.seed, rps.shockEnabled)
  else
    error("Unknown panel source " .. tostring(rps.sourceType))
  end

  local match = Match(panelSource, replay.rules)

  for i, replayStack in ipairs(replay.stacks) do
    local stack
    if replayStack.stackType == 1 then
      ---@cast replayStack ReplayStack
      stack = match:createStackWithSettings(replayStack.levelData, false, replayStack.inputMethod, replayStack.inputs)
    elseif replayStack.stackType == 2 then
      ---@cast replayStack ReplaySimulatedStack
      stack = match:createSimulatedStackWithSettings(replayStack.attackSettings, replayStack.healthSettings)
    else
      error("Unknown stack type " .. replayStack.stackType)
    end
    match.garbageTargets[i] = {}
    match.garbageSources[stack] = {}
  end

  if replay.rules.teams then
    match:addVersusTargets()
  end
  match:addGarbageFlows(replay.garbageFlows)

  match:setEngineVersion(replay.engineVersion)
  match:setAlwaysSaveRollbacks(replay.metadata.completed)

  return match
end

function Match:abort()
  self.ended = true
  self.aborted = true
  self:handleMatchEnd()
end

---@return boolean
function Match:hasEnded()
  if self.ended then
    return true
  end

  if self.aborted then
    self.ended = true
    return true
  end

  local aliveCount = 0
  -- dead is more like done as the stack could also have ended by fulfilling a win condition
  local deadCount = 0
  for i = 1, #self.stacks do
    if self.stacks[i]:game_ended() then
      deadCount = deadCount + 1
    else
      aliveCount = aliveCount + 1
    end
  end

  if self.rules.matchEndConditions[MatchRules.MatchEndConditions.STACKS_ACTIVE] then
    if aliveCount <= self.rules.matchEndConditions[MatchRules.MatchEndConditions.STACKS_ACTIVE] then
      local gameOverClock = math.huge
      for _, stack in ipairs(self.stacks) do
        if stack.game_over_clock > 0 then
          gameOverClock = math.min(stack.game_over_clock, gameOverClock)
        end
      end
      self.gameOverClock = gameOverClock
      -- make sure everyone has run to the currently known game over clock
      -- because if they haven't they might still go gameover before that time
      -- > instead of >= because game over clock is set to the frame it was running when it died but increments only at the end of the frame
      -- so a stack running to gameOverClock won't have found out it's dying on the next frame
      if tableUtils.trueForAll(self.stacks, function(stack) return stack:getFinalClock() > gameOverClock end) then
        self.ended = true
        return true
      end
    else
      self.gameOverClock = nil
    end
  end

  local teamsActive = self.rules.matchEndConditions[MatchRules.MatchEndConditions.TEAMS_ACTIVE]
  if teamsActive then
    self.gameOverClock = self:findGameOverClockOfTeams(teamsActive)
    if self.gameOverClock and self:hasEveryStackPassedFrame(self.gameOverClock) then
      self.ended = true
      return true
    end
  end

  if deadCount == #self.stacks and tableUtils.trueForAll(self.stacks, BaseStack.hasEndedForGood) then
    self.ended = true
    return true
  end

  if self.timeLimit then
    if tableUtils.trueForAll(self.stacks, function(stack)
      if stack:getFinalClock() ~= stack.clock then
        return false
      end
      return stack:game_ended() or stack.stopWatch >= self.timeLimit
    end) then
      self.ended = true
      return true
    end
  end

  return false
end

-- Returns the frame the last of stacks went game over on, nil while one of them hasn't.
---@param stacks BaseStack[]
---@return integer?
function Match:getTeamGameOverClock(stacks)
  local teamGameOverClock = 0
  for _, stack in ipairs(stacks) do
    if stack.game_over_clock <= 0 then
      return nil
    end
    teamGameOverClock = math.max(teamGameOverClock, stack.game_over_clock)
  end
  return teamGameOverClock
end

-- Returns the place the team of a stack finished in by the rules' matchWinRuleset, nil while the team is still in and nobody won.
-- Teams the rules can't tell apart share a place.
---@param stackIndex integer
---@return integer?
function Match:getPlaceOfStack(stackIndex)
  local teams = self:getStacksByTeam()
  local ownTeam = assert(tableUtils.first(teams, function(stacks) return tableUtils.indexOf(stacks, self.stacks[stackIndex]) end),
                         "stack " .. stackIndex .. " is in no team")
  if not self:getTeamGameOverClock(ownTeam) and not self.ended then
    return nil
  end
  return 1 + tableUtils.count(teams, function(stacks) return self:isTeamBetterThanOther(stacks, ownTeam) end)
end

-- Returns what the player of a stack did in a match that ended
---@param stackIndex integer
---@return StackPerformance
function Match:getPerformance(stackIndex)
  local stack = self.stacks[stackIndex]
  local lastFrame = self.gameOverClock or stack.clock
  if stack.game_over_clock > 0 then
    lastFrame = math.min(stack.game_over_clock, lastFrame)
  end
  return {
    framesSurvived = lastFrame,
    healthLeft = stack.health,
    garbageLinesSent = stack.outgoingGarbage:countLinesPushed(),
  }
end

-- Returns the frame that got the match down to at most teamsActive teams, nil while more are left
---@param teamsActive integer
---@return integer?
function Match:findGameOverClockOfTeams(teamsActive)
  local teamGameOverClocks = {}
  for _, stacks in ipairs(self:getStacksByTeam()) do
    teamGameOverClocks[#teamGameOverClocks + 1] = self:getTeamGameOverClock(stacks)
  end
  table.sort(teamGameOverClocks)
  return teamGameOverClocks[#self.rules.teams - teamsActive]
end

-- Returns if none of the stacks can go out on the frame anymore, as those still running have passed it
---@param frame integer
---@return boolean
function Match:hasEveryStackPassedFrame(frame)
  return tableUtils.trueForAll(self.stacks, function(stack) return stack:hasEndedForGood() or stack:getFinalClock() > frame end)
end

function Match:handleMatchEnd()
  if self.aborted then
    self.winners = {}
  else
    self.winners = self:getWinners()
  end
end

-- returns true if the stack should run once more during the current match:run
-- returns false otherwise
---@param stack BaseStack
---@param runsSoFar integer
---@return boolean
function Match:shouldRun(stack, runsSoFar)
  if not stack:game_ended() then
    if self.timeLimit then
      -- timeLimit will malfunction with SimulatedStack
      if stack.stopWatch and stack.stopWatch >= self.timeLimit then
        -- the stack should only run 1 frame beyond the time limit (excluding countdown)
        return false
      end
    else
      -- gameOverClock is set in Match:hasEnded when there is only 1 alive in LAST_ALIVE modes
      if self.gameOverClock and self.gameOverClock < stack.clock then
        return false
      end
    end
  end

  if not stack.is_local and self.debug.vsFramesBehind > 0 and tableUtils.indexOf(self.stacks, stack) == 2 then
    -- Only stay behind if the game isn't over for the local player (=garbageTarget) yet
    if self.garbageTargets[2][1] and self.garbageTargets[2][1]:game_ended() == false then
      if stack.clock + self.debug.vsFramesBehind >= self.garbageTargets[2][1].clock then
        return false
      end
    end
  end

  return stack:shouldRun(runsSoFar)
end

function Match:setCountdown(doCountdown)
  self.doCountdown = doCountdown
  self.rules.doCountdown = doCountdown
end

function Match:setAlwaysSaveRollbacks(save)
  self.alwaysSaveRollbacks = save
end

---@param engineVersion string
function Match:setEngineVersion(engineVersion)
  self.engineVersion = engineVersion
  for i, stack in ipairs(self.stacks) do
    stack.engineVersion = engineVersion
  end
end


---@param levelData LevelData
---@param isLocal boolean
---@param inputMethod InputMethod
---@param inputs string?
---@return Stack
function Match:createStackWithSettings(levelData, isLocal, inputMethod, inputs)
  local args = {
    which = #self.stacks + 1,
    levelData = levelData,
    is_local = isLocal,
    stackOverConditions = self.rules.stackOverConditions,
    stackWinConditions = self.rules.stackWinConditions,
    panelSource = self.panelSource,
    inputMethod = inputMethod,
    stackSetupModifications = self.rules.stackSetupModifications or {},
    engineVersion = self.engineVersion,
  }

  local stack = Stack(args)
  self.stacks[#self.stacks+1] = stack
  self.garbageTargets[#self.stacks] = {}
  self.garbageSources[stack] = {}
  if inputs then
    stack:receiveConfirmedInput(InputCompression.decompressInputString2(inputs))
  end

  return stack
end

---@param attackSettings table
---@param healthSettings table?
---@return SimulatedStack
function Match:createSimulatedStackWithSettings(attackSettings, healthSettings)
  local args = {
    which = #self.stacks + 1,
    is_local = true,
    stackOverConditions = self.rules.stackOverConditions,
    stackWinConditions = self.rules.stackWinConditions,
    attackSettings = attackSettings,
    healthSettings = healthSettings,
    engineVersion = self.engineVersion,
  }

  local simulatedStack = SimulatedStack(args)
  self.stacks[#self.stacks+1] = simulatedStack
  self.garbageTargets[#self.stacks] = {}
  self.garbageSources[simulatedStack] = {}

  return simulatedStack
end

-- Makes each stack send its garbage to every stack of the other teams, or to every other stack in a match without teams.
function Match:addVersusTargets()
  self:addGarbageFlows(ReplayV3.createGarbageFlows(GameModes.StackInteractions.VERSUS, #self.stacks, self.rules.teams))
end

-- Makes stacks send their garbage to others
---@param garbageFlows GarbageFlow[]
function Match:addGarbageFlows(garbageFlows)
  for _, garbageFlow in ipairs(garbageFlows) do
    for _, recipientIndex in ipairs(garbageFlow.recipients) do
      self:addTarget(self.stacks[garbageFlow.source], self.stacks[recipientIndex])
    end
  end
end

---@param source BaseStack
---@param target BaseStack
function Match:addTarget(source, target)
  target.incomingGarbage.illegalStuffIsAllowed = target.incomingGarbage.illegalStuffIsAllowed or source.outgoingGarbage.illegalStuffIsAllowed
  target.incomingGarbage.treatMetalAsCombo = target.incomingGarbage.treatMetalAsCombo or source.outgoingGarbage.treatMetalAsCombo

  local targets = self.garbageTargets[tableUtils.indexOf(self.stacks, source)]
  if not tableUtils.indexOf(targets, target) then
    assert(self.rules.teams or #targets == 0, "a stack can only have several targets in a match with teams")
    targets[#targets + 1] = target
  end

  if not tableUtils.indexOf(self.garbageSources[target], source) then
    table.insert(self.garbageSources[target], source)
  end
end

return Match