local Player = require("client.src.Player")
local GameModes = require("common.data.GameModes")
local BattleRoom = require("client.src.BattleRoom")
local InputSource = require("client.src.input.InputSource")
local CharacterSelect2pScene = require("client.src.scenes.CharacterSelect2pScene")
local tableUtils = require("common.lib.tableUtils")
local logger = require("common.lib.logger")

-- Returns a two player room holding the players, none of whom need be the game's own local player
---@param players Player[]
---@return BattleRoom
local function createRoomOf(players)
  local room = BattleRoom(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS))
  for _, player in ipairs(players) do
    room:addPlayer(player)
  end
  return room
end

local function testAPressActsForThePlayerItsSourceBelongsTo()
  local players = {Player("Player1", -1, true), Player("Player2", -2, true)}
  local room = createRoomOf(players)
  assert(room:getActingPlayer(players[2].inputSource) == players[2], "player 2's press acts for player 2")
  room:shutdown()
  logger.trace("passed test testAPressActsForThePlayerItsSourceBelongsTo")
end

local function testAClickActsForTheOnlyLocalPlayer()
  local localPlayer = Player("Player2", -2, true)
  local room = createRoomOf({Player("Player1", -1, false), localPlayer})
  assert(room:getActingPlayer(InputSource.anyPlayer) == localPlayer, "a click acts for the room's only local player")
  room:shutdown()
  logger.trace("passed test testAClickActsForTheOnlyLocalPlayer")
end

-- Clicks ready and a character in character select and asserts neither changes the game's own local player, who is not in
-- the room, or a player in it
---@param players Player[]
local function assertClicksActForNoOne(players)
  local room = createRoomOf(players)
  local characterSelect = CharacterSelect2pScene({battleRoom = room})
  GAME.localPlayer:setWantsReady(false)
  local characterId = GAME.localPlayer.settings.selectedCharacterId
  local characterButton = tableUtils.first(characterSelect:getCharacterButtons(), function(button)
    return button.characterId ~= characterId
  end)

  characterSelect.ui.readyButton:activate(InputSource.anyPlayer, 0)
  assert(characterButton):activate(InputSource.anyPlayer, 0)

  local isLocalPlayerReadied = GAME.localPlayer.settings.wantsReady
  local isLocalPlayersCharacterKept = GAME.localPlayer.settings.selectedCharacterId == characterId
  local isPlayerReadied = players[1].settings.wantsReady or players[2].settings.wantsReady
  GAME.localPlayer:setWantsReady(false)
  room:shutdown()
  assert(not isLocalPlayerReadied, "the click readied the game's local player, who is not in the room")
  assert(isLocalPlayersCharacterKept, "the click changed the character of the game's local player, who is not in the room")
  assert(not isPlayerReadied, "the click readied a player it can't be known to be from")
end

local function testAClickActsForNoOneInALocalTwoPlayerRoom()
  assertClicksActForNoOne({Player("Player1", -1, true), Player("Player2", -2, true)})
  logger.trace("passed test testAClickActsForNoOneInALocalTwoPlayerRoom")
end

local function testAClickActsForNoOneInASpectatedRoom()
  assertClicksActForNoOne({Player("Player1", -1, false), Player("Player2", -2, false)})
  logger.trace("passed test testAClickActsForNoOneInASpectatedRoom")
end

testAClickActsForNoOneInALocalTwoPlayerRoom()
testAClickActsForNoOneInASpectatedRoom()
testAPressActsForThePlayerItsSourceBelongsTo()
testAClickActsForTheOnlyLocalPlayer()
