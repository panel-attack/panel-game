local BattleRoom = require("client.src.BattleRoom")
local GameModes = require("common.data.GameModes")
local EndlessMenuScene = require("client.src.scenes.EndlessMenuScene")
local EndlessGameScene = require("client.src.scenes.EndlessGameScene")
local TimeAttackMenuScene = require("client.src.scenes.TimeAttackMenuScene")
local TimeAttackGameScene = require("client.src.scenes.TimeAttackGameScene")
local CharacterSelect2pScene = require("client.src.scenes.CharacterSelect2pScene")
local GameBaseScene = require("client.src.scenes.GameBaseScene")
local logger = require("common.lib.logger")

-- Runs the test with the character select scene set up on a local battle room of the game mode, laid out
---@param gameModeId string
---@param gameScene table
---@param sceneClass table
---@param test fun(scene: CharacterSelectScene)
local function withScene(gameModeId, gameScene, sceneClass, test)
  local battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(gameModeId), gameScene)
  assert(battleRoom, "the battle room is set up")
  local ok, err = pcall(function()
    local scene = sceneClass({battleRoom = battleRoom})
    scene.uiRoot:layOut()
    test(scene)
  end)
  battleRoom:shutdown()
  assert(ok, err)
end

-- Returns the element's top and bottom on screen
---@param element UiElement
---@return number top
---@return number bottom
local function verticalSpan(element)
  local _, y = element:getScreenPos()
  return y, y + element.layoutRect.height
end

-- Returns what the selection holds for the player: its selector, or what the selector is a part of
---@param selection MultiPlayerSelectionWrapper
---@param player Player
---@return UiElement
local function playerElement(selection, player)
  local element = selection.selectors[player]
  while element.parent ~= selection do
    element = element.parent
  end
  return element
end

-- Asserts the player's style toggle is centered down the style box, under its title
---@param scene CharacterSelectScene
local function assertStyleToggleIsCenteredInItsBox(scene)
  local selection = scene.ui.styleSelection
  local container = playerElement(selection, scene.players[1])
  local boxTop, boxBottom = verticalSpan(selection)
  local top, bottom = verticalSpan(container.styleSelector)
  local _, titleBottom = verticalSpan(selection.title)
  assert(top - boxTop == boxBottom - bottom, "the toggle is centered down its box: " .. top - boxTop .. " above, "
         .. boxBottom - bottom .. " below")
  assert(top >= titleBottom, "the toggle is under the title")
end

local function testEndlessCentersTheStyleToggleInItsBox()
  withScene(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGameScene, EndlessMenuScene, assertStyleToggleIsCenteredInItsBox)
  logger.trace("passed test testEndlessCentersTheStyleToggleInItsBox")
end

local function testTimeAttackCentersTheStyleToggleInItsBox()
  withScene(GameModes.IDs.ONE_PLAYER_TIME_ATTACK, TimeAttackGameScene, TimeAttackMenuScene, assertStyleToggleIsCenteredInItsBox)
  logger.trace("passed test testTimeAttackCentersTheStyleToggleInItsBox")
end

local function testTwoPlayersShareTheRoomUnderThePanelsAndLevelTitles()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    local grid = scene.ui.grid
    for _, selection in ipairs({scene.ui.panelSelection, scene.ui.levelSelection}) do
      local _, titleHeight = selection.title:getEffectiveDimensions()
      local expected = (grid.unitSize - grid.unitMargin * 2) / #scene.players - titleHeight
      local _, titleBottom = verticalSpan(selection.title)
      local rowTop = titleBottom
      for _, player in ipairs(scene.players) do
        local element = playerElement(selection, player)
        local top, bottom = verticalSpan(element)
        assert(element.layoutRect.height == expected, "a player's row is " .. element.layoutRect.height .. " tall, not " .. expected)
        assert(top == rowTop, "the rows stack straight under the title")
        rowTop = bottom
      end
    end
  end)
  logger.trace("passed test testTwoPlayersShareTheRoomUnderThePanelsAndLevelTitles")
end

local function testEndlessGivesThePanelsTheRoomUnderTheirTitle()
  withScene(GameModes.IDs.ONE_PLAYER_ENDLESS, EndlessGameScene, EndlessMenuScene, function(scene)
    local grid = scene.ui.grid
    local selection = scene.ui.panelSelection
    local _, titleHeight = selection.title:getEffectiveDimensions()
    local expected = grid.unitSize - grid.unitMargin * 2 - titleHeight
    assert(scene:getHeightUnderTitle(selection) == expected, "the cell leaves " .. expected .. " under the title")
    local height = playerElement(selection, scene.players[1]).layoutRect.height
    assert(height == expected, "the panels are " .. height .. " tall, not " .. expected)
  end)
  logger.trace("passed test testEndlessGivesThePanelsTheRoomUnderTheirTitle")
end

-- an online player's rating comes from the server as a number
local function testAPlayersInfoWritesTheirRating()
  withScene(GameModes.IDs.TWO_PLAYER_VS, GameBaseScene, CharacterSelect2pScene, function(scene)
    local player = scene.players[1]
    player.rating = 1532
    local playerInfo = scene:createPlayerInfo(player)
    assert(playerInfo.ratingLabel.text == "1532", "the rating label writes " .. tostring(playerInfo.ratingLabel.text))
  end)
  logger.trace("passed test testAPlayersInfoWritesTheirRating")
end

logger.info("running CharacterSelectLayoutTests")
testEndlessCentersTheStyleToggleInItsBox()
testTimeAttackCentersTheStyleToggleInItsBox()
testTwoPlayersShareTheRoomUnderThePanelsAndLevelTitles()
testEndlessGivesThePanelsTheRoomUnderTheirTitle()
testAPlayersInfoWritesTheirRating()
