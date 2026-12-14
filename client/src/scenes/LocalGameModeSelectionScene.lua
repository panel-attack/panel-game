local Scene = require("client.src.scenes.Scene")
local class = require("common.lib.class")
local ui = require("client.src.ui")
local GameModes = require("common.data.GameModes")
local CharacterSelect2pScene = require("client.src.scenes.CharacterSelect2pScene")
local TimeAttackGameScene = require("client.src.scenes.TimeAttackGameScene")
local GameBaseScene = require("client.src.scenes.GameBaseScene")
local InputSource = require("client.src.input.InputSource")

local LocalGameModeSelectionScene = class(
  function (self, sceneParams)
    self.backgroundImg = themes[config.theme].images.bg_main
    self.music = "inherit"
    self:load(sceneParams)
  end,
  Scene
)

LocalGameModeSelectionScene.name = "LocalGameModeSelectionScene"

function LocalGameModeSelectionScene:load(sceneParams)
  local menuItems = {
    ui.ButtonMenuItem({title = "rp_browser_info_time_trial", onClick = function ()
      GAME.battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_TIME_ATTACK), TimeAttackGameScene)
      if GAME.battleRoom then
        self:playValidationSfx()
        GAME.navigationStack:push(CharacterSelect2pScene({battleRoom = GAME.battleRoom}))
      end
    end}),
    ui.ButtonMenuItem({title = "vs", onClick = function ()
      GAME.battleRoom = BattleRoom.createLocalFromGameMode(GameModes.getPreset(GameModes.IDs.TWO_PLAYER_VS), GameBaseScene)
      if GAME.battleRoom then
        self:playValidationSfx()
        GAME.navigationStack:push(CharacterSelect2pScene({battleRoom = GAME.battleRoom}))
      end
    end}),
    ui.ButtonMenuItem({title = "back", onClick = function()
      self:pop()
    end})
  }

  self.menu = ui.Menu.createCenteredMenu(menuItems)
  self.uiRoot:addChild(self.menu)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)
end

function LocalGameModeSelectionScene:updateSelf(dt)
  self.backgroundImg:play(self.animator)
end

function LocalGameModeSelectionScene:draw()
  self.backgroundImg:draw()
  self.uiRoot:draw()
end

return LocalGameModeSelectionScene