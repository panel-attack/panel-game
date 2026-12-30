local class = require("common.lib.class")
local ClientStack = require("client.src.ClientStack")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local DebugSettings = require("client.src.debug.DebugSettings")

---@class ChallengeModePlayerStack : ClientStack
---@field engine SimulatedStack
---@field enableSfx boolean
---@field multiBarFrameCount integer
---@field difficultyQuads love.Quad[]
---@field stackHeightQuad love.Quad
---@field player ChallengeModePlayer

---@class ChallengeModePlayerStack
---@overload fun(args: table): ChallengeModePlayerStack
local ChallengeModePlayerStack = class(
---@param self ChallengeModePlayerStack
---@param args table
function(self, args)
  self.player = args.player
  assert(self.engine.TYPE == "SimulatedStack")
  self.engine.attackEngine:connectSignal("attackSent", self, self.queueAttackSoundEffect)
  self.engine.outgoingGarbage:connectSignal("chainEnded", self, self.onChainEnded)
  self.engine:connectSignal("gameOver", self, self.onGameOver)
  self.engine:connectSignal("finishedRun", self, self.onRun)

  -- queue limit is set for automated attack settings e.g. combo storm that send garbage every frame
  -- that can cause an annoying buzzing sound depending on the delay of the SFX which we don't want
  -- so only play SFX for attack settings from replays or ones that had the queue limit manually disabled
  self.enableSfx = self.engine.attackEngine.disableQueueLimit

  self.multiBarFrameCount = 240

  self.difficultyQuads = {}
end,
ClientStack)

function ChallengeModePlayerStack:onGameOver()
  SoundController:playSfx(themes[config.theme].sounds.game_over)
end

function ChallengeModePlayerStack:onChainEnded(chainGarbage)
  if self:canPlaySfx() then
    local sfxFanfare = #chainGarbage.linkTimes + 1
    if sfxFanfare == 0 then
    elseif sfxFanfare >= 6 then
      SoundController:playSfx(themes[config.theme].sounds.fanfare3)
    elseif sfxFanfare >= 5 then
      SoundController:playSfx(themes[config.theme].sounds.fanfare2)
    elseif sfxFanfare >= 4 then
      SoundController:playSfx(themes[config.theme].sounds.fanfare1)
    end
  end
end

function ChallengeModePlayerStack:onRun()
  if self:canPlaySfx() then
    self:playQueuedAttackSound()
  end

  if self.engine.healthEngine then
    if self.danger_music then
      if self.engine.healthEngine.currentLines < self.engine.healthEngine.height then
        self.danger_music = false
        self:emitSignal("dangerMusicChanged", self)
      end
    else
      if self.engine.healthEngine.currentLines > self.engine.healthEngine.height then
        self.danger_music = true
        self:emitSignal("dangerMusicChanged", self)
      end
    end
  end
end

function ChallengeModePlayerStack:canPlaySfx()
   -- If we are still catching up from rollback don't play sounds again
   if self.engine:behindRollback() then
    return false
  end

  -- this is catchup mode, don't play sfx during this
  if self.engine.play_to_end then
    return false
  end

  if not self.character or not self.enableSfx then
    return false
  end

  return true
end

---@param matchEnded boolean?
---@param xOffset integer? provides an additional x offset e.g. from translation as scissors only operates in screen/canvas coordinates
---@param yOffset integer? provides an additional y offset e.g. from translation as scissors only operates in screen/canvas coordinates
function ChallengeModePlayerStack:render(matchEnded, xOffset, yOffset)
  self:setDrawArea()
  self:drawCharacter()
  if self.engine.healthEngine then
    self:renderStackHeight()
  end
  self:drawFrame()
  self:drawWall(0, 12)
  self:resetDrawArea()

  self:drawDebug()
end

function ChallengeModePlayerStack:renderStackHeight()
  local percentage = self.engine.healthEngine:getTopOutPercentage()
  local xScale = (self:canvasWidth() - 8) / self.assets.multibar.shake:getWidth()
  local yScale = (self:canvasHeight() - 4) / self.assets.multibar.shake:getHeight() * percentage

  GraphicsUtil.setColor(1, 1, 1, 0.6)
  GraphicsUtil.drawQuad(self.assets.multibar.shake, self.stackHeightQuad, 4, self:canvasHeight(), 0, xScale,
                     -yScale)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

---@param garbageTarget GarbageTarget
function ChallengeModePlayerStack:setGarbageTarget(garbageTarget)
  ClientStack.setGarbageTarget(self, garbageTarget)
end

function ChallengeModePlayerStack:getSpeed()
  local healthEngine = self.engine.healthEngine
  return healthEngine and healthEngine.currentRiseSpeed
end

-- rating is substituted for challenge mode difficulty here
function ChallengeModePlayerStack:getRating()
  return self.player.settings.difficulty
end

-- Returns how much health the stack starts with, the seconds it can stay topped out, or 1 if all it does is attack
---@return integer
function ChallengeModePlayerStack:getMaxHealth()
  local healthEngine = self.engine.healthEngine
  if not healthEngine then
    return 1
  end
  return healthEngine.maxSecondsToppedOutToLose
end

function ChallengeModePlayerStack:hasMultibar()
  return self.engine.healthEngine ~= nil
end

function ChallengeModePlayerStack:drawDebug()
  if DebugSettings.showStackDebugInfo() then
    local drawX = self.frameOriginX + self:canvasWidth() / 2
    local drawY = 10
    local padding = 14

    GraphicsUtil.drawRectangle("fill", drawX - 5, drawY - 5, 1000, 100, 0, 0, 0, 0.5)
    GraphicsUtil.printf("Clock " .. self.engine.clock, drawX, drawY)

    drawY = drawY + padding
    GraphicsUtil.printf("P" .. self.renderIndex .. " Ended?: " .. tostring(self.engine:game_ended()), drawX, drawY)
  end
end

---@param stackIndex integer the index of the engine's stack in the replay
---@return StackMetadata
function ChallengeModePlayerStack:toReplayMetadata(stackIndex)
  local metadata = ClientStack.toReplayMetadata(self, stackIndex)
  local player = self.player
  if player then
    metadata.challengeModeDifficulty = player.settings.difficulty
    metadata.stageIndex = player.settings.level
  end
  return metadata
end

-- in the long run we should have all quads organized in a Stack.quads table
-- that way deinit could be implemented generically in StackBase
function ChallengeModePlayerStack:deinit()
  ClientStack.deinit(self)
  GraphicsUtil:releaseQuad(self.stackHeightQuad)
  for _, quad in ipairs(self.difficultyQuads) do
    GraphicsUtil:releaseQuad(quad)
  end
end

function ChallengeModePlayerStack:runGameOver()
end

---@param assetPack IngameAssetPack
function ChallengeModePlayerStack:assignAssets(assetPack)
  ClientStack.assignAssets(self, assetPack)

  local w, h = self.assets.multibar.shake:getDimensions()
  self.stackHeightQuad = GraphicsUtil:newRecycledQuad(0, 0, w, h, w, h)
end

return ChallengeModePlayerStack