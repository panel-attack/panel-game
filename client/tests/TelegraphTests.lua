local ClientMatch = require("client.src.ClientMatch")
local GameModes = require("common.data.GameModes")
local Player = require("client.src.Player")
local GeneratorSource = require("common.engine.GeneratorSource")
local LevelPresets = require("common.data.LevelPresets")
local Telegraph = require("client.src.graphics.Telegraph")

local function test(func)
  func()
end

---@return ClientMatch
---@return PlayerStack[] stacks the players' stacks
local function createVersusClientMatch()
  local versus = GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS)
  local players = {}
  for i = 1, 2 do
    local player = Player.createLocalPlayerFromConfig()
    player.isLocal = false
    player:setLevel(10)
    player:setLevelData(LevelPresets.getModern(10))
    player:setStyle(GameModes.Styles.MODERN)
    player.playerNumber = i
    players[#players+1] = player
  end

  local clientMatch = ClientMatch.createFromGameMode(players, versus, GeneratorSource(1, true), false)
  clientMatch:start()
  return clientMatch, clientMatch.stacks
end

-- garbage records the stopWatch it was earned at; in a match with a countdown that lags far behind the clock
-- the attack animation has to be measured against the same timer or it is over before it starts
local function testAttackFrameUsesStopWatch()
  local _, stacks = createVersusClientMatch()
  local sender = stacks[1]
  local engine = sender.engine
  engine:receiveConfirmedInput(string.rep(engine:idleInput(), 400))

  while engine.stopWatch < 10 do
    engine:run()
  end
  assert(engine.clock > engine.stopWatch + Telegraph:attackAnimationEndFrame(), "match needs a countdown for this test to mean anything")

  engine:pushGarbage({row = 3, column = 2}, false, 4, 0)
  local garbage = engine.outgoingGarbage.stagedGarbage[1]
  assert(garbage.frameEarned == engine.stopWatch)

  assert(Telegraph:attackFrame(sender, garbage.frameEarned) == 0)
  engine:run()
  assert(Telegraph:attackFrame(sender, garbage.frameEarned) == 1)
end

test(testAttackFrameUsesStopWatch)

-- Records the order in which the match draws its stacks, attacks and effects
---@param match ClientMatch
---@return string[] order
local function recordDrawOrder(match)
  local order = {}
  for i, stack in ipairs(match.stacks) do
    stack.render = function()
      order[#order + 1] = "stack" .. i
    end
    stack.renderEffects = function()
      order[#order + 1] = "effects" .. i
    end
  end
  match.view.renderAttacks = function()
    order[#order + 1] = "attacks"
  end
  return order
end

---@return ClientMatch
local function createRunningVersusClientMatch()
  local match, stacks = createVersusClientMatch()
  for _, stack in ipairs(stacks) do
    stack.engine:receiveConfirmedInput(string.rep(stack.engine:idleInput(), 10))
  end
  match:run()
  return match
end

-- attack sprites fly over the receiver's stack but under the cards, so the match draws every stack, then every attack,
-- then every stack's effects
local function testAttacksDrawBetweenStacksAndEffects()
  local match = createRunningVersusClientMatch()
  local order = recordDrawOrder(match)
  match:render()

  assert(table.concat(order, " ") == "stack1 stack2 attacks effects1 effects2", table.concat(order, " "))
end

test(testAttacksDrawBetweenStacksAndEffects)

-- scenes that draw the stacks themselves share the attacks and effects with the match
local function testRenderAttacksAndEffectsDrawsAttacksBeforeEffects()
  local match = createRunningVersusClientMatch()
  local order = recordDrawOrder(match)
  match.view:renderAttacksAndEffects()

  assert(table.concat(order, " ") == "attacks effects1 effects2", table.concat(order, " "))
end

test(testRenderAttacksAndEffectsDrawsAttacksBeforeEffects)
