local GameBaseScene = require("client.src.scenes.GameBaseScene")
local Animator = require("client.src.graphics.Animator")
local Stage = require("client.src.mods.Stage")

local TEST_DATA = "client/tests/StageBackgroundTestData/"

-- Returns a game scene playing on the stage in the given test folder, with an empty match
local function gameOnStage(folderName)
  local path = TEST_DATA .. folderName
  local game = setmetatable({animator = Animator(), match = {view = {update = function() end}}}, {__index = GameBaseScene})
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

testStaticStageDrawsItsImage()
testAnimatedStageDrawsItsAnimationInsteadOfItsImage()
testDrawsTheStageBackground()
testUpdatingTheAnimationsAdvancesTheStageBackground()
