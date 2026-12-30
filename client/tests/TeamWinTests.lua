local consts = require("common.engine.consts")
local BattleRoom = require("client.src.BattleRoom")
local ClientMatch = require("client.src.ClientMatch")
local GameBaseScene = require("client.src.scenes.GameBaseScene")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")
local IdleMatchTestingUtils = require("client.tests.IdleMatchTestingUtils")
local Localization = require("client.src.localization")
local MatchDrawingTestingUtils = require("client.tests.MatchDrawingTestingUtils")
local Player = require("client.src.Player")
local ReplayV3 = require("common.data.ReplayV3")

---@param match ClientMatch
---@return integer[] wins of each player after a local room credited the match
local function getWinsAfter(match)
  for _, stack in ipairs(match.stacks) do
    ---@diagnostic disable-next-line: missing-fields
    stack.character = {playWinSfx = function() end}
  end
  local room = BattleRoom(IdleMatchTestingUtils.createTeamMode(#match.players))
  room:onMatchEnded(match)
  local wins = {}
  for i, player in ipairs(match.players) do
    wins[i] = player.wins
  end
  return wins
end

-- The first of the winners went out earlier, which doesn't cost them the win.
local function testEveryPlayerOfTheTeamThatIsLeftWins()
  local match = IdleMatchTestingUtils.createIdleMatch(3, nil, {{1}, {2, 3}})
  assert(not match:getWinningTeam(), "a team won while the match runs")
  IdleMatchTestingUtils.runFrames(match, 5, 2)
  IdleMatchTestingUtils.runFrames(match, 5, 1)

  local winningTeam = match:getWinningTeam()
  assert(winningTeam and #winningTeam == 2)
  assert(winningTeam[1] == match.players[2] and winningTeam[2] == match.players[3])
  assert(match:getResultText() == loc("ss_team_wins", "Player 2 & Player 3"), match:getResultText())
  local wins = getWinsAfter(match)
  assert(wins[1] == 0 and wins[2] == 1 and wins[3] == 1, table.concat(wins, " "))

  local replay = match.engine:createNewReplay()
  ReplayV3.finalizeReplay(match.engine, replay)
  assert(not ReplayV3.isStackWinner(replay, 1) and ReplayV3.isStackWinner(replay, 2) and ReplayV3.isStackWinner(replay, 3))
  match:deinit()
end

testEveryPlayerOfTheTeamThatIsLeftWins()

local function testNobodyWinsWhenTheLastTeamsGoOutTogether()
  local match = IdleMatchTestingUtils.createIdleMatch(3, nil, {{1}, {2, 3}})
  IdleMatchTestingUtils.runFrames(match, 5, 2)
  for i = 1, 3 do
    match.stacks[i].engine:setGameOver()
  end
  IdleMatchTestingUtils.runFrames(match, 1)
  assert(match.engine:hasEnded())
  assert(not match:getWinningTeam())
  assert(match:getResultText() == loc("ss_draw"), match:getResultText())
  local wins = getWinsAfter(match)
  assert(wins[1] == 0 and wins[2] == 0 and wins[3] == 0, table.concat(wins, " "))
  match:deinit()
end

testNobodyWinsWhenTheLastTeamsGoOutTogether()

local function testALargeTeamIsNamedByItsFirstPlayers()
  local match = IdleMatchTestingUtils.createIdleMatch(7, nil, {{1}, {2, 3, 4, 5, 6, 7}})
  IdleMatchTestingUtils.runFrames(match, 5, 1)
  assert(match:getResultText() == loc("ss_team_wins", "Player 2 & Player 3 & Player 4 & Player 5 +2"), match:getResultText())
  match:deinit()
end

testALargeTeamIsNamedByItsFirstPlayers()

local function testNobodyWinsWhenTheTrainingAttacksAreLeft()
  local player = Player.createLocalPlayerFromConfig()
  player:setAttackEngineSettings({delayBeforeStart = 150, delayBeforeRepeat = 900,
                                  attackPatterns = {{width = 6, height = 4, startTime = 1, metal = false, chain = false, endsChain = false}}})
  local match = ClientMatch.createFromGameMode({player}, GameModes.getPreset(GameModes.IDs.ONE_PLAYER_TRAINING),
                                               GeneratorSource(1, true), false)
  match:start()
  IdleMatchTestingUtils.runFrames(match, 5)
  IdleMatchTestingUtils.runFrames(match, 5, 1)
  assert(match.engine:hasEnded())
  assert(not match:getWinningTeam())
  assert(match:getResultText() == loc("ss_draw"), match:getResultText())
  assert(getWinsAfter(match)[1] == 0)
  match:deinit()
end

testNobodyWinsWhenTheTrainingAttacksAreLeft()

local function testTheLongestResultFitsItsBoxAndTheCanvasInEveryLanguage()
  local language = Localization:getCurrentLanguageCode()
  local longestName = string.rep("W", 16)
  local match = IdleMatchTestingUtils.createIdleMatch(2)
  match.ended = true
  for _, code in ipairs(Localization.codes) do
    GAME:setLanguage(code)
    local scene = GameBaseScene({match = match})
    scene.holdToContinue = true
    scene.text = loc("ss_team_wins", table.concat({longestName, longestName, longestName, longestName .. " +2"}, " & "))
    scene:showResult()
    IdleMatchTestingUtils.updateView(match.view)
    local box = MatchDrawingTestingUtils.findElements(match.view.rootElement, "MatchResultBox")[1]
    MatchDrawingTestingUtils.checkTextsFit(box, "in " .. code)
    local area = MatchDrawingTestingUtils.getScreenArea(box)
    MatchDrawingTestingUtils.checkNoneOverlapOrLeaveTheCanvas({area}, consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT, code)
    match.view.screen:draw()
    box:detach()
  end
  match:deinit()
  GAME:setLanguage(language)
end

testTheLongestResultFitsItsBoxAndTheCanvasInEveryLanguage()
