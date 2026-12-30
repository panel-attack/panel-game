local ClientMatch = require("client.src.ClientMatch")
local Player = require("client.src.Player")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")

---@param modeId GameModeID
---@param playerCount integer
---@return ClientMatch
local function createMatch(modeId, playerCount)
  local players = {}
  for i = 1, playerCount do
    local player = Player.createLocalPlayerFromConfig()
    player.playerNumber = i
    players[i] = player
  end
  return ClientMatch.createFromGameMode(players, GameModes.getPreset(modeId), GeneratorSource(1, true), false)
end

local function testEachPlayerHasTheirOwnStackInTheMatch()
  local match = createMatch(GameModes.IDs.TWO_PLAYER_VS, 2)
  match:start()

  for i, player in ipairs(match.players) do
    local stack = match:getStackOfPlayer(player)
    assert(stack == match.stacks[i] and stack.player == player, "player " .. i .. " should get the stack made for them")
  end
  match:deinit()
end

testEachPlayerHasTheirOwnStackInTheMatch()

local function testAPlayersNextMatchLeavesTheStackOfTheLastOne()
  local match = createMatch(GameModes.IDs.ONE_PLAYER_ENDLESS, 1)
  match:start()
  local player = match.players[1]
  local stack = match:getStackOfPlayer(player)

  local nextMatch = ClientMatch.createFromGameMode({player}, match.gameMode, GeneratorSource(2, true), false)
  nextMatch:start()

  assert(match:getStackOfPlayer(player) == stack, "the last match should keep its own stack")
  assert(nextMatch:getStackOfPlayer(player) ~= stack, "the next match should have a stack of its own")
  match:deinit()
  nextMatch:deinit()
end

testAPlayersNextMatchLeavesTheStackOfTheLastOne()

local function testTheTimeGoesOnAfterTheFirstPlayerIsOut()
  local match = createMatch(GameModes.IDs.TWO_PLAYER_VS, 2)
  match:start()
  match.stacks[1].engine.stopWatch = 60
  match.stacks[2].engine.stopWatch = 180
  local expected = frames_to_time_string(180, false)
  assert(match:getTimeText() == expected, "the time should be " .. expected .. ", not " .. match:getTimeText())
  match:deinit()
end

testTheTimeGoesOnAfterTheFirstPlayerIsOut()
