local GameBaseScene = require("client.src.scenes.GameBaseScene")
local Animator = require("client.src.graphics.Animator")
local Stage = require("client.src.mods.Stage")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local ImageContainer = require("client.src.ui.ImageContainer")
local Layout = require("client.src.ui.Layout")
local consts = require("common.engine.consts")

local TEST_DATA = "client/tests/StageBackgroundTestData/"

-- Returns a game scene playing on the stage in the given test folder, without the match the scene would load it for
local function gameOnStage(folderName)
  local path = TEST_DATA .. folderName
  local game = setmetatable({animator = Animator()}, {__index = GameBaseScene})
  game.stage = Stage(path, folderName)
  game.stage.images.background = love.graphics.newImage(path .. "/background.png")
  game:loadStageBackground()
  return game
end

-- Returns whether drawing the stage background draws the stage's background image
local function drawsTheStageImage(game)
  local drawn = false
  game.stageBackground.fallbackImage.draw = function()
    drawn = true
  end
  game:drawStageBackground()
  return drawn
end

local function testStaticStageDrawsItsImage()
  assert(drawsTheStageImage(gameOnStage("StaticStage")), "The stage's background should be its image")
end

local function testAnimatedStageDrawsItsAnimationInsteadOfItsImage()
  local game = gameOnStage("AnimatedStage")

  assert(#game.stageBackground.drawables > 0, "The stage's background should be its animation")
  assert(not drawsTheStageImage(game), "The stage's image should not be drawn under its animation")
end

local function testDrawsTheStageBackground()
  local game = gameOnStage("AnimatedStage")
  local drawn = false
  game.stageBackground.draw = function()
    drawn = true
  end

  game:drawStageBackground()

  assert(drawn, "The stage background should be drawn")
end

-- The navigation stack advances the active scene's animations, the stage background's included
local function testUpdatingTheAnimationsAdvancesTheStageBackground()
  local game = gameOnStage("AnimatedStage")

  game:updateAnimations(0.5)

  local alpha = game.stageBackground.drawables[1].children[1].alpha
  assert(math.abs(alpha - 0.5) < 0.001, "The stage animation's track should be half way, got " .. alpha)
end

-- The theme's background overlay sits over the stage background, drawn at the 1280x720 size backgrounds are made for
local function testDrawsTheThemesBackgroundOverlayAtTheDesignSize()
  local images = themes[config.theme].images
  local themeOverlay = images.bg_overlay
  local overlay = ImageContainer({
    image = love.graphics.newImage(love.image.newImageData(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)),
    layoutRules = {sizing = Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)}
  })
  images.bg_overlay = overlay
  local game = gameOnStage("StaticStage")
  game.stageBackground.draw = function() end
  local drawnWidth, drawnHeight
  local draw = GraphicsUtil.draw
  GraphicsUtil.draw = function(image, x, y, rotation, xScale, yScale)
    if image == overlay.image then
      drawnWidth, drawnHeight = image:getWidth() * xScale, image:getHeight() * yScale
    end
  end
  local ok, err = pcall(game.drawBackground, game)
  GraphicsUtil.draw = draw
  images.bg_overlay = themeOverlay
  assert(ok, err)

  assert(drawnWidth == consts.CANVAS_WIDTH and drawnHeight == consts.CANVAS_HEIGHT,
         "The overlay should be drawn 1280x720, got " .. tostring(drawnWidth) .. "x" .. tostring(drawnHeight))
end

-- On a canvas twice 1280x720, the theme's foreground overlay is drawn at twice its size, covering the canvas the way the
-- backgrounds do
local function testTheForegroundOverlayCoversACanvasOfAnotherSize()
  local images = themes[config.theme].images
  local themeOverlay = images.fg_overlay
  local overlayScale = 1
  local scale = love.graphics.scale
  local drawn = false
  love.graphics.scale = function(sx, sy)
    overlayScale = overlayScale * sx
  end
  images.fg_overlay = {draw = function()
    drawn = true
  end}
  local getCanvasSize = GAME.getCanvasSize
  GAME.getCanvasSize = function()
    return 2 * consts.CANVAS_WIDTH, 2 * consts.CANVAS_HEIGHT
  end
  local ok, err = pcall(GameBaseScene.drawForegroundOverlay, gameOnStage("StaticStage"))
  GAME.getCanvasSize = getCanvasSize
  love.graphics.scale = scale
  images.fg_overlay = themeOverlay
  assert(ok, err)

  assert(drawn, "The overlay should be drawn")
  assert(overlayScale == 2, "The overlay should be drawn at scale 2, got " .. overlayScale)
end

testStaticStageDrawsItsImage()
testAnimatedStageDrawsItsAnimationInsteadOfItsImage()
testDrawsTheStageBackground()
testUpdatingTheAnimationsAdvancesTheStageBackground()
testDrawsTheThemesBackgroundOverlayAtTheDesignSize()
testTheForegroundOverlayCoversACanvasOfAnotherSize()
