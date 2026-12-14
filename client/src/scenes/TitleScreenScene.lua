local Scene = require("client.src.scenes.Scene")
local consts = require("common.engine.consts")
local input = require("client.src.inputManager")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local SceneAnimation = require("client.src.graphics.SceneAnimation")
local Theme = require("client.src.mods.Theme")

local START_OPACITY = 0.5

-- The title screen scene, drawing the theme's title image and its title scene on top, each only if the theme has it
local TitleScreenScene = class(
  function (self, sceneParams)
    local theme = themes[config.theme]
    self.backgroundImg = theme.images.bg_title
    if theme:hasScene(Theme.TITLE_SCENE_FILE) then
      self.sceneAnimation = SceneAnimation(Theme.TITLE_SCENE_FILE, nil, self.animator)
    end
    self.music = {"title_screen"}
    self.opacity = START_OPACITY
    self.direction = 1
    self:startAnimation()
    self.uiRoot.activate = function()
      self:goToMainMenu()
    end
  end,
  Scene
)

function TitleScreenScene:startAnimation()
  local target = START_OPACITY
  if self.direction == 1 then
    target = 1
  end

  self.animator:to(self, 0.6, { opacity = target })
      :ease("quadinout")
      :oncomplete(function()
          self.direction = -self.direction
          self:startAnimation()
      end)
end

TitleScreenScene.name = "TitleScreenScene"

function TitleScreenScene:titleDrawPressStart()
  local textMaxWidth = consts.CANVAS_WIDTH - 40
  local x = (consts.CANVAS_WIDTH / 2) - (textMaxWidth / 2)
  local y = consts.CANVAS_HEIGHT * 0.75
  GraphicsUtil.printf(loc("continue_button"), x, y, textMaxWidth, "center", {1,1,1,self.opacity}, nil, 16)
end

function TitleScreenScene:update(dt)
  if self.backgroundImg then
    self.backgroundImg:play(self.animator)
  end
end

-- Any key goes on to the main menu, as a click or a tap anywhere does
---@param inputSource InputSource
---@param dt number
---@return boolean
function TitleScreenScene:handlePress(inputSource, dt)
  if inputSource:isAnyPressed() then
    self:goToMainMenu()
    return true
  end
  return false
end

-- Replaces the title screen with the main menu
function TitleScreenScene:goToMainMenu()
  self:playValidationSfx()
  -- a direction held from here would otherwise keep scrolling the main menu
  input:ignoreHeldKeysUntilReleased()
  GAME.navigationStack:replace(MainMenuScene())
end

function TitleScreenScene:draw()
  if self.backgroundImg then
    self.backgroundImg:draw()
  end
  if self.sceneAnimation then
    self.sceneAnimation:draw()
  end
  self:titleDrawPressStart()
end

return TitleScreenScene