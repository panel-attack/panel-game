local Scene = require("client.src.scenes.Scene")
local input = require("client.src.inputManager")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local MainMenuScene = require("client.src.scenes.MainMenuScene")
local SceneAnimation = require("client.src.graphics.SceneAnimation")
local Theme = require("client.src.mods.Theme")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")

local START_OPACITY = 0.5
local PRESS_START_FONT_SIZE_ABOVE_TEXT = 16
local CONTENT_PADDING = {left = 24, right = 24, top = 0, bottom = 160}
local GROWING_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}

-- The theme's title logo, drawn from its sized UI style file as large as fits the space it grows into
---@class TitleLogo : UiElement
---@overload fun(options: table): TitleLogo
local TitleLogo = class(
---@param self TitleLogo
function(self, options)
  self:setLayoutRule("sizing", GROWING_SIZING)
end, ui.UiElement)
TitleLogo.TYPE = "TitleLogo"
TitleLogo.uiStyle = "TitleLogo"

-- The title screen scene, drawing the theme's title image and its title scene on top, each only if the theme has it, covering the
-- screen, and with a title scene the logo as large as fits over a pulsing "press start"
---@class TitleScreenScene : Scene
---@field backgroundImg UpdatingImage? the theme's title image
---@field sceneAnimation SceneAnimation? the theme's title scene
---@field logo TitleLogo? the logo, laid out over press start, for a theme with a title scene
---@field pressStartLabel Label
---@field direction integer 1 while press start fades in, -1 while it fades out
local TitleScreenScene = class(
  function (self, sceneParams)
    local theme = themes[config.theme]
    self.backgroundImg = theme.images.bg_title
    local content = ui.UiElement({layoutRules = {sizing = GROWING_SIZING, layoutDirection = "topToBottom", padding = CONTENT_PADDING,
                                                 childAlignment = Layout.CENTER_HORIZONTALLY}})
    if theme:hasScene(Theme.TITLE_SCENE_FILE) then
      self.sceneAnimation = SceneAnimation(Theme.TITLE_SCENE_FILE, nil, self.animator)
      self.logo = TitleLogo({})
      content:addChild(self.logo)
    end
    self.pressStartLabel = ui.Label.createBody({text = "continue_button", fontSize = GraphicsUtil.fontSize + PRESS_START_FONT_SIZE_ABOVE_TEXT})
    self.pressStartLabel.opacity = START_OPACITY
    content:addChild(self.pressStartLabel)
    self.uiRoot:addChild(content)
    self.music = {"title_screen"}
    self.direction = 1
    self:startAnimation()
    self.uiRoot.activate = function()
      self:goToMainMenu()
    end
  end,
  Scene
)

-- Fades press start in and out, over and over
function TitleScreenScene:startAnimation()
  local target = START_OPACITY
  if self.direction == 1 then
    target = 1
  end

  self.animator:to(self.pressStartLabel, 0.6, { opacity = target })
      :ease("quadinout")
      :oncomplete(function()
          self.direction = -self.direction
          self:startAnimation()
      end)
end

TitleScreenScene.name = "TitleScreenScene"

function TitleScreenScene:update(dt)
  local backgroundImg = self.backgroundImg
  if backgroundImg then
    backgroundImg:play(self.animator)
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

-- Draws the title image and the title scene, covering the screen, under the logo and press start
function TitleScreenScene:drawSelf()
  if self.backgroundImg then
    GraphicsUtil.drawBackgroundCovering(self.backgroundImg)
  end
  if self.sceneAnimation then
    GraphicsUtil.drawBackgroundCovering(self.sceneAnimation)
  end
end

return TitleScreenScene
