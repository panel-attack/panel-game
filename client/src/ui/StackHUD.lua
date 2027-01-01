local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local DifficultyPanel = require(PATH .. ".DifficultyPanel")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local LevelNumber = require(PATH .. ".LevelNumber")
local MultibarElement = require(PATH .. ".MultibarElement")
local PixelFontLabel = require(PATH .. ".PixelFontLabel")
local StackStatistics = require(PATH .. ".StackStatistics")
local class = require("common.lib.class")
local DebugSettings = require("client.src.debug.DebugSettings")

local STATISTICS_DISTANCE_FROM_SIDE = 16

---@class StackHUDOptions : UiElementOptions
---@field stack PlayerStack|ChallengeModePlayerStack

---@class StackNumber
---@field getNumber fun(): number? what the number is now, nil to show nothing
---@field label ImageContainer
---@field number PixelFontLabel

-- What a match shows around one of its stacks, each part where the theme places it. Every kind of match adds the parts it has.
-- It covers the screen, which a theme can place parts past, and is created once the stack has its place.
---@class StackHUD : UiElement
---@field stack PlayerStack|ChallengeModePlayerStack
---@field numbers StackNumber[]
---@field difficultyPanel DifficultyPanel?
---@field statistics StackStatistics?
---@overload fun(options: StackHUDOptions): StackHUD
local StackHUD = class(
---@param self StackHUD
---@param options StackHUDOptions
function(self, options)
  self.stack = options.stack
  self.numbers = {}
  self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.GROW})
  self:setLayoutRule("floating", Layout.floatAt("leftTop"))
  self:setLayoutRule("clip", {horizontal = true, vertical = true})
end, UiElement)

StackHUD.TYPE = "StackHUD"

-- Adds the theme's picture that names a number
---@param image love.Texture
---@param x number
---@param y number
---@param scale number
---@return ImageContainer
function StackHUD:addLabel(image, x, y, scale)
  local label = ImageContainer({image = image, scale = scale, layoutRules = {floating = Layout.floatAt("leftTop", x, y)}})
  self:addChild(label)
  return label
end

---@class StackNumberOptions
---@field image love.Texture names the number
---@field labelPosition number[] of the theme
---@field labelScale number
---@field isLabelFromScore boolean if old themes place the label from the score
---@field isLabelOffsetScaled boolean? if old themes scale the label's position themselves
---@field position number[] of the theme
---@field scale number
---@field isFromScore boolean if old themes place the number from the score
---@field getNumber fun(): number? what the number is now, nil to show nothing

-- Adds a number and the picture that names it
---@param options StackNumberOptions
function StackHUD:addNumber(options)
  local stack, scale = self.stack, options.scale
  local labelX, labelY = stack:getLabelPosition(options.image, options.labelPosition, options.labelScale, options.isLabelFromScore,
                                                options.isLabelOffsetScaled)
  local label = self:addLabel(options.image, labelX, labelY, options.labelScale)
  local centerX = stack:elementOriginXWithOffset(options.position, options.isFromScore)
  local y = stack:elementOriginYWithOffset(options.position, options.isFromScore)
  local number = PixelFontLabel({
    fontMap = stack.assets.numberPixelFont,
    charSpacing = 0,
    xScale = scale,
    yScale = scale,
    layoutRules = {floating = Layout.floatAt("centerTop", centerX, y, "leftTop")}
  })
  self:addChild(number)
  self.numbers[#self.numbers + 1] = {getNumber = options.getNumber, label = label, number = number}
end

-- Adds the score and the speed, or in a match that limits the swaps how many are left
function StackHUD:addProgress()
  local stack, theme = self.stack, self.stack.theme
  if stack:getSwapsLeft() then
    self:addNumber({
      image = stack.assets.moves, labelPosition = theme.moveLabel_Pos, labelScale = theme.moveLabel_Scale, isLabelFromScore = false,
      isLabelOffsetScaled = true, position = theme.move_Pos, scale = theme.move_Scale, isFromScore = true,
      getNumber = function() return stack:getSwapsLeft() end
    })
  elseif config.show_ingame_infos then
    self:addNumber({
      image = stack.assets.score, labelPosition = theme.scoreLabel_Pos, labelScale = theme.scoreLabel_Scale, isLabelFromScore = false,
      position = theme.score_Pos, scale = theme.score_Scale, isFromScore = false,
      getNumber = function() return stack:getScore() end
    })
    self:addNumber({
      image = stack.assets.speed, labelPosition = theme.speedLabel_Pos, labelScale = theme.speedLabel_Scale, isLabelFromScore = false,
      position = theme.speed_Pos, scale = theme.speed_Scale, isFromScore = false,
      getNumber = function() return stack:getSpeed() end
    })
  end
end

function StackHUD:addMultibar()
  if self.stack:hasMultibar() then
    self:addChild(MultibarElement({stack = self.stack}))
  end
end

function StackHUD:addRating()
  local stack, theme = self.stack, self.stack.theme
  self:addNumber({
    image = stack.assets.rating, labelPosition = theme.ratingLabel_Pos, labelScale = theme.ratingLabel_Scale, isLabelFromScore = true,
    position = theme.rating_Pos, scale = theme.rating_Scale, isFromScore = true,
    getNumber = function() return stack:getRating() end
  })
end

-- Adds the level, or the name of the difficulty in its place for a stack played at a classic difficulty
function StackHUD:addLevel()
  local stack, theme = self.stack, self.stack.theme
  local innerX = stack:elementOriginXWithOffset(theme.level_Pos, false)
  local numberY = stack:elementOriginYWithOffset(theme.level_Pos, false)
  local centerX = innerX + stack.mirror_x * LevelNumber.WIDTH / 2 * theme.level_Scale
  if stack.level then
    local labelX, labelY = stack:getLabelPosition(stack.assets.level, theme.levelLabel_Pos, theme.levelLabel_Scale, false)
    self:addLabel(stack.assets.level, labelX, labelY, theme.levelLabel_Scale)
    self:addChild(LevelNumber({stack = stack, layoutRules = {floating = Layout.floatAt("centerTop", centerX, numberY, "leftTop")}}))
  elseif stack.difficulty then
    local top = stack:elementOriginYWithOffset(theme.levelLabel_Pos, false)
    local bottom = numberY + LevelNumber.HEIGHT * theme.level_Scale
    self.difficultyPanel = DifficultyPanel({
      difficulty = stack.difficulty,
      layoutRules = {floating = Layout.floatAt("centerCenter", centerX, (top + bottom) / 2, "leftTop")}
    })
    self:addChild(self.difficultyPanel)
  end
end

-- Adds the statistics at the side of the canvas that the stack is on, if the player wants them
function StackHUD:addStatistics()
  local stack = self.stack
  local analytic = stack.analytic
  if analytic and config.enable_analytics then
    local side, x = "leftTop", STATISTICS_DISTANCE_FROM_SIDE
    if stack.mirror_x == -1 then
      side, x = "rightTop", -STATISTICS_DISTANCE_FROM_SIDE
    end
    self.statistics = StackStatistics({
      stack = stack,
      analytic = analytic,
      layoutRules = {floating = Layout.floatAt(side, x, stack.frameOriginY * stack.gfxScale)}
    })
    self:addChild(self.statistics)
  end
end

-- Writes the numbers as they are now, and hides the statistics where the debug info is
function StackHUD:updateSelf()
  for _, stackNumber in ipairs(self.numbers) do
    local number = stackNumber.getNumber()
    stackNumber.label:setVisibility(number ~= nil)
    stackNumber.number:setVisibility(number ~= nil)
    if number then
      stackNumber.number:setText(tostring(number))
    end
  end
  local statistics = self.statistics
  if statistics then
    statistics:setVisibility(not DebugSettings.showStackDebugInfo())
  end
end

return StackHUD
