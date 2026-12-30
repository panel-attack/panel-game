local ClientStack = require("client.src.ClientStack")
local class = require("common.lib.class")
require("common.lib.util")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local TouchDataEncoding = require("common.data.TouchDataEncoding")
local consts = require("common.engine.consts")
local prof = require("common.lib.zoneProfiler")
require("common.engine.checkMatches")
local ReplayV3 = require("common.data.ReplayV3")
local TouchInputController = require("client.src.TouchInputController")
local TouchInputDetector = require("client.src.TouchInputDetector")
local logger = require("common.lib.logger")
require("client.src.analytics")
local KeyDataEncoding = require("common.data.KeyDataEncoding")
local MatchRules      = require("common.data.MatchRules")
local DebugSettings = require("client.src.debug.DebugSettings")
---@module "common.data.LevelData"

local floor = math.floor

---@class PlayerStack : ClientStack, Signal
---@field engine Stack
---@field garbageTarget PlayerStack
---@field panels_dir string the id of the panel set id used for its shock garbage images
---@field danger boolean if there is any panel in the two top-most visible rows
---@field danger_timer integer Decides the bounce frame while the column is in danger, increments and stops according to certain rules
---@field danger_col boolean[] Tracks for each column if it is considered in danger for the danger animation. Danger means high rows being filled in that column.
---@field analytic table
---@field player Player
---@field swapHint {row: integer, column: integer, swapCount: integer}? the pair a puzzle hint asks a touch player to swap, until their next swap
---@field level integer? the level of a player in the modern style
---@field difficulty integer? the difficulty of a player in the classic style

-- A client side stack that wraps an engine Stack
-- engine functionality is masked by wrapping the relevant functions and fields Match interfaces with
-- not elegant but the primary purpose is to get Stack clean first; Match should eventually follow and then it can get revisited
---@class PlayerStack
---@overload fun(args: table): PlayerStack
local PlayerStack = class(
function(self, args)
  ---@class PlayerStack
  self = self
  assert(args.player)
  self.player = args.player

  assert(self.engine.TYPE == "Stack")
  self.engine.is_local = self.player.isLocal
  self.engine:connectSignal("panelPop", self, self.onPanelPop)
  self.engine:connectSignal("matched", self, self.onEngineMatched)
  self.engine:connectSignal("cursorMoved", self, self.onCursorMoved)
  self.engine:connectSignal("panelsSwapped", self, self.onPanelsSwapped)
  self.engine:connectSignal("swapDenied", self, self.onSwapDenied)
  self.engine:connectSignal("gameOver", self, self.onGameOver)
  self.engine:connectSignal("newRow", self, self.onNewRow)
  self.engine:connectSignal("garbageDropped", self, self.onGarbageDropped)
  self.engine:connectSignal("finishedRun", self, self.onRun)
  self.engine:connectSignal("rollbackPerformed", self, self.onRollback)
  self.engine:connectSignal("rollbackSaved", self, self.onRollbackSaved)
  self.engine:connectSignal("chainEnded", self, self.onChainEnded)

  self.analytic = AnalyticsInstance(self.is_local, self.engine.tally, self.engine.levelData.garbageSent)

  -- level and difficulty only for icon display and score saving, all actual data is in levelData
  self.difficulty = args.difficulty
  self.level = args.level

  self.inputMethod = self.engine.inputMethod
  if self.inputMethod == "touch" then
    self.touchInputController = TouchInputController(self.engine)
    self.touchInputDetector = TouchInputDetector(self)
  end

  self.card_q = Queue()
  self.pop_q = Queue()

  self.danger_col = {false, false, false, false, false, false}
  self.danger_timer = 0
  self.garbageSenders = {}

  self.multiBarFrameCount = self:calculateMultibarFrameCount()

  self.taunt_queue = Queue()
end,
ClientStack)

-------------------------------------------
--- Callbacks from engine subscriptions ---
-------------------------------------------

function PlayerStack:onEngineMatched(engine, attackGfxOrigin, isChainLink, comboSize, metalCount)
  self:enqueueCards(attackGfxOrigin, isChainLink, comboSize)

  self.analytic:register_destroyed_panels(comboSize)

  for _ = 1, engine.getMetalBlockCount(metalCount, engine.levelData.garbageSent) do
    self.analytic:registerShock()
  end
end

function PlayerStack:onGameOver(engine)
  if self.canvas then
    local popsize = "small"
    local panels = engine.panels
    for row = 1, #panels do
      for col = 1, engine.width do
        local panel = panels[row][col]
        panel.state = "dead"
        if row == #panels then
          self:enqueue_popfx(col, row, popsize)
        end
      end
    end
  end
end

---@param panel Panel
function PlayerStack:onPanelPop(panel)
  if panel.isGarbage then
    if config.popfx == true then
      self:enqueue_popfx(panel.column, panel.row, self.popSizeThisFrame)
    end
  else
    if config.popfx == true then
      if (panel.combo_size > 6) or self.engine.chain_counter > 1 then
        self.popSizeThisFrame = "normal"
      end
      if self.engine.chain_counter > 2 then
        self.popSizeThisFrame = "big"
      end
      if self.engine.chain_counter > 3 then
        self.popSizeThisFrame = "giant"
      end
      self:enqueue_popfx(panel.column, panel.row, self.popSizeThisFrame)
    end
  end
end

function PlayerStack:onCursorMoved(previousRow, previousCol)
  local engine = self.engine
  local hasMoved = engine.cur_row ~= previousRow or engine.cur_col ~= previousCol
  if hasMoved and engine.cur_timer == 0 and engine.cur_wait_time ~= 0 then
    self.analytic:register_move()
  end
end

-- Counts the chain in the analytics
---@param chainSize integer
---@param rowsSent integer
function PlayerStack:onChainEnded(chainSize, rowsSent)
  self.analytic:register_chain(chainSize, rowsSent)
end

function PlayerStack:onPanelsSwapped()
  self.analytic:register_swap()
end

function PlayerStack:onSwapDenied()
end

-- Notes who sent a block of garbage that drops. After a rollback the block drops again with the same garbageId.
---@param garbage Garbage
---@param garbageId integer
function PlayerStack:onGarbageDropped(garbage, garbageId)
  if garbage.senderIndex then
    self.garbageSenders[garbageId] = self.garbageSourcesByIndex[garbage.senderIndex]
  end
end

function PlayerStack:onNewRow(engine)
  if engine.inputMethod == "touch" then
    self.touchInputController:stackIsCreatingNewRow()
  end
end

---@param engine Stack
---@param isRewind boolean whether the engine stays on the restored frame instead of running back up
function PlayerStack:onRollback(engine, isRewind)

  -- to fool Match without having to wrap everything into getters
  self.clock = engine.clock

  self.analytic:rollbackRewindToFrame(self.clock, isRewind)
end

function PlayerStack:onRollbackSaved(frame)
  self.analytic:saveForRollback(frame, self.engine.oldestFrameNeeded)
end

--- callback for operations to run after each single run of the engine Stack
function PlayerStack:onRun()
  self:update_popfxs()
  self:update_cards()

  self.popSizeThisFrame = "small"
  self:updateDangerBounce()
  self.danger_music = self:shouldPlayDangerMusic()

  -- we don't want to refresh analytics display every frame to prevent rapid flickering, only once per second
  if self.engine.clock > 0 and self.engine.clock > self.engine.lastRollbackFrame and self.engine.clock % 60 == 0 then
    local actionsPerMinute = (self.analytic.data.swap_count + self.analytic.data.move_count) / (self.engine.clock / 60 / 60)
    self.analytic.lastAPM = string.format("%0.0f", math.round(actionsPerMinute, 0))
    self.analytic.lastGPM = self.analytic:getRoundedGPM(self.engine.clock)
  end
end

------------------------------------------------------------------------
--- Wrappers around the engine Stack to access engine info in scenes ---
------------------------------------------------------------------------

function PlayerStack:rewindToFrame(frame)
  self.engine:rollbackRewindToFrame(frame, true)
end

function PlayerStack:runGameOver()
  self:update_popfxs()
  self:update_cards()
end

function PlayerStack:receiveConfirmedInput(inputs)
  self.engine:receiveConfirmedInput(inputs)
end

function PlayerStack:enableCatchup(enable)
  self.engine:enableCatchup(enable)
end

---------------------------------------------
--- Overwrites for parent class functions ---
---------------------------------------------

---@param stackIndex integer the index of the engine's stack in the replay
---@return StackMetadata
function PlayerStack:toReplayMetadata(stackIndex)
  local metadata = ClientStack.toReplayMetadata(self, stackIndex)
  ReplayV3.addPlayerToMetadata(metadata, self.player.name, self.player.publicId, self.engine.levelData, self.level or self.difficulty)
  local analytics = self.analytic.data
  analytics.score = self.engine.score
  analytics.rating = self.player.rating
  metadata.analytics = analytics
  return metadata
end

-- Should be called prior to clearing the stack.
-- Consider recycling any memory that might leave around a lot of garbage.
-- Note: You can just leave the variables to clear / garbage collect on their own if they aren't large.
function PlayerStack:deinit()
  ClientStack.deinit(self)
  self.engine:deinit()
end

---------------------
------ Graphics -----
---------------------


-- The popping particle animation. First number is how far the particles go, second is which frame to show from the spritesheet
local POPFX_BURST_ANIMATION = {{1, 1}, {4, 1}, {7, 1}, {8, 1}, {9, 1}, {9, 1},
                               {10, 1}, {10, 2}, {10, 2}, {10, 3}, {10, 3}, {10, 4},
                               {10, 4}, {10, 5}, {10, 5}, {10, 6}, {10, 6}, {10, 7},
                               {10, 7}, {10, 8}, {10, 8}, {10, 8}}

local POPFX_FADE_ANIMATION = {1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8}

-- Draws an image at the given spot while scaling all coordinate and scale values with stack.gfxScale
local function drawGfxScaled(stack, img, x, y, rot, xScale, yScale)
  xScale = xScale or 1
  yScale = yScale or 1
  GraphicsUtil.draw(img, x * stack.gfxScale, y * stack.gfxScale, rot, xScale * stack.gfxScale, yScale * stack.gfxScale)
end

-- Draws an image at the given position, using the quad for the viewport, scaling all coordinate values and scales by stack.gfxScale
local function drawQuadGfxScaled(stack, image, quad, x, y, rotation, xScale, yScale, xOffset, yOffset, mirror)
  xScale = xScale or 1
  yScale = yScale or 1

  if mirror and mirror == 1 then
    local qX, qY, qW, qH = quad:getViewport()
    x = x - (qW*xScale)
  end

  GraphicsUtil.drawQuad(image, quad, x * stack.gfxScale, y * stack.gfxScale, rotation, xScale * stack.gfxScale, yScale * stack.gfxScale, xOffset, yOffset)
end

-- there were some experiments for different shake animation
-- their stale code was removed with commit 4104c86b3005f8d8c2931767d3d2df5618f2ac15

-- Setup the shake data used for rendering the stack shake animation
local function calculateShakeData(maxShakeFrames, maxAmplitude)

  local shakeData = {}

  local shakeIndex = -6
  for i = 14, 6, -1 do
    local x = -math.pi
    local step = math.pi * 2 / i
    for j = 1, i do
      shakeData[shakeIndex] = (1 + math.cos(x)) / 2
      x = x + step
      shakeIndex = shakeIndex + 1
    end
  end

  -- 1 -> 1
  -- #shake -> 0
  local shakeStep = 1 / (#shakeData - 1)
  local shakeMultiplier = 1
  for i = 1, #shakeData do
    shakeData[i] = shakeData[i] * shakeMultiplier * 13
    shakeMultiplier = shakeMultiplier - shakeStep
  end

  return shakeData
end

local shakeOffsetData = calculateShakeData()

function PlayerStack:currentShakeOffset()
  return self:shakeOffsetForShakeFrames(self.engine.shake_time, self.engine.prev_shake_time)
end

local function privateShakeOffsetForShakeFrames(frames, shakeIntensity, gfxScale)
  if frames <= 0 then
    return 0
  end

  local lookupIndex = #shakeOffsetData - frames
  local result = shakeOffsetData[lookupIndex] or 0
  if result ~= 0 then
    result = math.integerAwayFromZero(result * shakeIntensity * gfxScale)
  end
  return result
end

function PlayerStack:shakeOffsetForShakeFrames(frames, previousShakeTime, shakeIntensity)

  if shakeIntensity == nil then
    shakeIntensity = config.shakeIntensity
  end

  local result = privateShakeOffsetForShakeFrames(frames, shakeIntensity, self.gfxScale)
  -- If we increased shake time we don't want to hard jump to the new value as its jarring.
  -- Interpolate on the first frame to smooth it out a little bit.
  if previousShakeTime > 0 and previousShakeTime < frames then
    local previousOffset = privateShakeOffsetForShakeFrames(previousShakeTime, shakeIntensity, self.gfxScale)
    result = math.integerAwayFromZero((result + previousOffset) / 2)
  end
  return result
end

function PlayerStack:enqueueCards(attackGfxOrigin, isChainLink, comboSize)
  if comboSize > 3 and isChainLink then
    -- we did a combo AND a chain; cards should not overlap so offset the chain card to one row above the combo card
    self:enqueue_card(false, attackGfxOrigin.column, attackGfxOrigin.row, comboSize)
    self:enqueue_card(true, attackGfxOrigin.column, attackGfxOrigin.row + 1, self.engine.chain_counter)
  elseif comboSize > 3 then
    self:enqueue_card(false, attackGfxOrigin.column, attackGfxOrigin.row, comboSize)
  elseif isChainLink then
    self:enqueue_card(true, attackGfxOrigin.column, attackGfxOrigin.row, self.engine.chain_counter)
  end
end

-- Enqueue a card animation
function PlayerStack.enqueue_card(self, chain, x, y, n)
  if self.canvas == nil or self.engine.play_to_end then
    return
  end

  local card_burstAtlas = nil
  local card_burstParticle = nil
  if config.popfx == true then
    if self.character.popfx_style == "burst" or self.character.popfx_style == "fadeburst" then
      card_burstAtlas = self.character.images["burst"]
      local card_burstFrameDimension = card_burstAtlas:getWidth() / 9
      card_burstParticle = GraphicsUtil:newRecycledQuad(card_burstFrameDimension, 0, card_burstFrameDimension, card_burstFrameDimension, card_burstAtlas:getDimensions())
    end
  end
  self.card_q:push({frame = 1, chain = chain, x = x, y = y, n = n, burstAtlas = card_burstAtlas, burstParticle = card_burstParticle})
end


-- frames to use for the card animation
local CARD_ANIMATION = {false,
   -1, 0, 1, 2, 3, 4, 4, 5, 5, 6,
   6, 7, 7, 8, 8, 8, 9, 9, 9, 9,
   9, 10, 10, 10, 10, 10, 10, 10, 10, 10,
   10, 10, 10, 10, 10, 10, 11, 11, 11, 11,
   11}

-- Update all the card frames used for doing the card animation
function PlayerStack.update_cards(self)
  if self.canvas == nil then
    return
  end

  for i = self.card_q.first, self.card_q.last do
    local card = self.card_q[i]
    if CARD_ANIMATION[card.frame] then
      card.frame = card.frame + 1
      if (CARD_ANIMATION[card.frame] == nil) then
        if config.popfx == true then
          GraphicsUtil:releaseQuad(card.burstParticle)
        end
        self.card_q:pop()
      end
    else
      card.frame = card.frame + 1
    end
  end
end

-- Render the card animations used to show "bursts" when a combo or chain happens
function PlayerStack.drawCards(self)
  for i = self.card_q.first, self.card_q.last do
    local card = self.card_q[i]
    if CARD_ANIMATION[card.frame] then
      local draw_x = (self.panelOriginX) + (card.x - 1) * 16
      local draw_y = (self.panelOriginY) + (11 - card.y) * 16 + self.engine.displacement - CARD_ANIMATION[card.frame]
      if card.burstAtlas and card.frame then
        GraphicsUtil.setColor(1, 1, 1, self:opacityForFrame(card.frame, 1, 22))
        self:drawRotatingCardBurstEffectGroup(card, draw_x, draw_y)
        GraphicsUtil.setColor(1, 1, 1, 1)
      end
      local iconSize = 16
      local cardImage = nil
      if card.chain then
        cardImage = self.theme:chainImage(card.n)
      else
        cardImage = self.theme:comboImage(card.n)
      end
      if cardImage then
        local icon_width, icon_height = cardImage:getDimensions()
        GraphicsUtil.setColor(1, 1, 1, self:opacityForFrame(card.frame, 1, 22))
        drawGfxScaled(self, cardImage, draw_x, draw_y, 0, iconSize / icon_width, iconSize / icon_height)
        GraphicsUtil.setColor(1, 1, 1, 1)
      end
    end
  end
end

function PlayerStack:opacityForFrame(frame, startFadeFrame, maxFadeFrame)
  local opacity = 1
  if frame >= startFadeFrame then
    local currentFrame = frame - startFadeFrame
    local maxFrame = maxFadeFrame - startFadeFrame
    local minOpacity = 0.5
    local maxOpacitySubtract = 1 - minOpacity
    opacity = 1 - math.min(maxOpacitySubtract * (currentFrame / maxFrame), maxOpacitySubtract)
  end
  return opacity
end

-- Enqueue a pop animation
function PlayerStack.enqueue_popfx(self, x, y, popsize)
  if self.canvas == nil or self.engine.play_to_end then
    return
  end

  local burstAtlas = nil
  local burstFrameDimension = nil
  local burstParticle = nil
  local bigParticle = nil
  local fadeAtlas = nil
  local fadeFrameDimension = nil
  local fadeParticle = nil
  if self.character.images["burst"] then
    burstAtlas = self.character.images["burst"]
    burstFrameDimension = burstAtlas:getWidth() / 9
    burstParticle = GraphicsUtil:newRecycledQuad(burstFrameDimension, 0, burstFrameDimension, burstFrameDimension, burstAtlas:getDimensions())
    bigParticle = GraphicsUtil:newRecycledQuad(0, 0, burstFrameDimension, burstFrameDimension, burstAtlas:getDimensions())
  end
  if self.character.images["fade"] then
    fadeAtlas = self.character.images["fade"]
    fadeFrameDimension = fadeAtlas:getWidth() / 9
    fadeParticle = GraphicsUtil:newRecycledQuad(fadeFrameDimension, 0, fadeFrameDimension, fadeFrameDimension, fadeAtlas:getDimensions())
  end
  self.pop_q:push(
    {
      frame = 1,
      burstAtlas = burstAtlas,
      burstFrameDimension = burstFrameDimension,
      burstParticle = burstParticle,
      fadeAtlas = fadeAtlas,
      fadeFrameDimension = fadeFrameDimension,
      fadeParticle = fadeParticle,
      bigParticle = bigParticle,
      popsize = popsize,
      x = x,
      y = y
    }
  )
end

-- Update all the pop animations
function PlayerStack.update_popfxs(self)
  if self.canvas == nil then
    return
  end

  for i = self.pop_q.first, self.pop_q.last do
    local popfx = self.pop_q[i]
    if self.character.popfx_style == "burst" or self.character.popfx_style == "fadeburst" then
      popfx_animation = POPFX_BURST_ANIMATION
    end
    if self.character.popfx_style == "fade" then
      popfx_animation = POPFX_FADE_ANIMATION
    end
    if POPFX_BURST_ANIMATION[popfx.frame] then
      popfx.frame = popfx.frame + 1
      if (POPFX_BURST_ANIMATION[popfx.frame] == nil) then
        if self.character.images["burst"] then
          GraphicsUtil:releaseQuad(popfx.burstParticle)
        end
        if self.character.images["fade"] then
          GraphicsUtil:releaseQuad(popfx.fadeParticle)
        end
        if self.character.images["burst"] then
          GraphicsUtil:releaseQuad(popfx.bigParticle)
        end
        self.pop_q:pop()
      end
    else
      popfx.frame = popfx.frame + 1
    end
  end
end

-- Draw the pop animations that happen when matches are made
function PlayerStack.drawPopEffects(self)
  local panelSize = 16
  for i = self.pop_q.first, self.pop_q.last do
    local popfx = self.pop_q[i]
    local drawX = (self.panelOriginX) + (popfx.x - 1) * panelSize
    local drawY = (self.panelOriginY) + (self.engine.height - 1 - popfx.y) * panelSize + self.engine.displacement

    GraphicsUtil.setColor(1, 1, 1, self:opacityForFrame(popfx.frame, 1, 8))

    if self.character.popfx_style == "burst" or self.character.popfx_style == "fadeburst" then
      if self.character.images["burst"] then
        if POPFX_BURST_ANIMATION[popfx.frame] then
          self:drawPopEffectsBurstGroup(popfx, drawX, drawY, panelSize)
        end
      end
    end

    if self.character.popfx_style == "fade" or self.character.popfx_style == "fadeburst" then
      if self.character.images["fade"] then
        local fadeFrame = POPFX_FADE_ANIMATION[popfx.frame]
        if (fadeFrame ~= nil) then
          local fadeSize = 32
          local fadeScale = self.character.popfx_fadeScale
          local fadeParticle_atlas = popfx.fadeAtlas
          local fadeParticle = popfx.fadeParticle
          local fadeFrameDimension = popfx.fadeFrameDimension
          fadeParticle:setViewport(fadeFrame * fadeFrameDimension, 0, fadeFrameDimension, fadeFrameDimension, fadeParticle_atlas:getDimensions())
          drawQuadGfxScaled(self, fadeParticle_atlas, fadeParticle, drawX + panelSize / 2, drawY + panelSize / 2, 0, (fadeSize / fadeFrameDimension) * fadeScale, (fadeSize / fadeFrameDimension) * fadeScale, fadeFrameDimension / 2, fadeFrameDimension / 2)
        end
      end
    end

    GraphicsUtil.setColor(1, 1, 1, 1)
  end
end

-- Draws the group of bursts effects that come out of the panel after it matches
function PlayerStack:drawPopEffectsBurstGroup(popfx, drawX, drawY, panelSize)
  self:drawPopEffectsBurstPiece("TopLeft", popfx, drawX, drawY, panelSize)
  self:drawPopEffectsBurstPiece("TopRight", popfx, drawX, drawY, panelSize)
  self:drawPopEffectsBurstPiece("BottomLeft", popfx, drawX, drawY, panelSize)
  self:drawPopEffectsBurstPiece("BottomRight", popfx, drawX, drawY, panelSize)

  if popfx.popsize == "big" or popfx.popsize == "giant" then
    self:drawPopEffectsBurstPiece("Top", popfx, drawX, drawY, panelSize)
    self:drawPopEffectsBurstPiece("Bottom", popfx, drawX, drawY, panelSize)
  end

  if popfx.popsize == "giant" then
    self:drawPopEffectsBurstPiece("Left", popfx, drawX, drawY, panelSize)
    self:drawPopEffectsBurstPiece("Right", popfx, drawX, drawY, panelSize)
  end
end

-- Draws a particular instance of the bursts effects that come out of the panel after it matches
function PlayerStack:drawPopEffectsBurstPiece(direction, popfx, drawX, drawY, panelSize)

  local burstDistance = POPFX_BURST_ANIMATION[popfx.frame][1]
  local shouldRotate = self.character.popfx_burstRotate
  local x = drawX
  local y = drawY
  local rotation = 0

  if direction == "TopLeft" then
    x = x - burstDistance
    y = y - burstDistance
    if shouldRotate then
      rotation = math.rad(0)
    end
  elseif direction == "TopRight" then
    x = x + panelSize + burstDistance
    y = y - burstDistance
    if shouldRotate then
      rotation = math.rad(90)
    end
  elseif direction == "BottomLeft" then
    x = x - burstDistance
    y = y + panelSize + burstDistance
    if shouldRotate then
      rotation = math.rad(-90)
    end
  elseif direction == "BottomRight" then
    x = x + panelSize + burstDistance
    y = y + panelSize + burstDistance
    if shouldRotate then
      rotation = math.rad(180)
    end
  elseif direction == "Top" then
    x = x + panelSize / 2
    y = y - (burstDistance * 2)
    if shouldRotate then
      rotation = math.rad(45)
    end
  elseif direction == "Bottom" then
    x = x + panelSize / 2
    y = y + panelSize + (burstDistance * 2)
    if shouldRotate then
      rotation = math.rad(-135)
    end
  elseif direction == "Left" then
    x = x - (burstDistance * 2)
    y = y + panelSize / 2
    if shouldRotate then
      rotation = math.rad(-45)
    end
  elseif direction == "Right" then
    x = x + panelSize + (burstDistance * 2)
    y = y + panelSize / 2
    if shouldRotate then
      rotation = math.rad(135)
    end
  else 
    assert(false, "Unhandled popfx direction")
  end

  local atlasDimension = popfx.burstFrameDimension
  local burstFrame = POPFX_BURST_ANIMATION[popfx.frame][2]
  self:drawPopBurstParticle(popfx.burstAtlas, popfx.burstParticle, burstFrame, atlasDimension, x, y, panelSize, rotation)
end

-- Draws the group of burst effects that rotate a combo or chain card
function PlayerStack:drawRotatingCardBurstEffectGroup(card, drawX, drawY)
  local burstFrameDimension = card.burstAtlas:getWidth() / 9

  local radius = -37.6 * math.log(card.frame) + 132.81
  local maxRadius = 8
  if radius < maxRadius then
    radius = maxRadius
  end

  local panelSize = 16
  for i = 0, 5, 1 do
    local degrees = (i * 60)
    local bonusDegrees = (card.frame * 5)
    local totalRadians = math.rad(degrees + bonusDegrees)
    local xOffset = math.cos(totalRadians) * radius
    local yOffset = math.sin(totalRadians) * radius
    local x = drawX + panelSize / 2 + xOffset
    local y = drawY + panelSize / 2 + yOffset
    local rotation = 0
    if self.character.popfx_burstRotate then
      rotation = totalRadians
    end
    
    self:drawPopBurstParticle(card.burstAtlas, card.burstParticle, 0, burstFrameDimension, x, y, panelSize, rotation)
  end
end

-- Draws a burst partical with the given parameters
function PlayerStack:drawPopBurstParticle(atlas, quad, frameIndex, atlasDimension, drawX, drawY, panelSize, rotation)
  
  local burstScale = self.character.popfx_burstScale
  local burstFrameScale = (panelSize / atlasDimension) * burstScale
  local burstOrigin = (atlasDimension * burstScale) / 2

  quad:setViewport(frameIndex * atlasDimension, 0, atlasDimension, atlasDimension, atlas:getDimensions())

  drawQuadGfxScaled(self, atlas, quad, drawX, drawY, rotation, burstFrameScale, burstFrameScale, burstOrigin, burstOrigin)
end

function PlayerStack:drawDebug()
  if DebugSettings.showStackDebugInfo() then
    local engine = self.engine

    local x = self.origin_x + 480
    local y = self.frameOriginY + 160

    if self.danger then
      GraphicsUtil.print("danger", x, y + 135)
    end
    if self.danger_music then
      GraphicsUtil.print("danger music", x, y + 150)
    end

    GraphicsUtil.print(loc("pl_cleared", (engine.panels_cleared or 0)), x, y + 165)
    GraphicsUtil.print(loc("pl_metal", (engine.metalPanelsQueued or 0)), x, y + 180)

    local input = engine.input_state

    if input then
      local iraise, iswap, iup, idown, ileft, iright
      if engine.inputMethod == "touch" then
        iraise, _, _ = TouchDataEncoding.latinStringToTouchData(input, engine.width)
      else
        iraise, iswap, iup, idown, ileft, iright = unpack(KeyDataEncoding.base64decode[input])
      end
      local inputs_to_print = "inputs:"
      if iraise then
        inputs_to_print = inputs_to_print .. "\nraise"
      end
      if iswap then
        inputs_to_print = inputs_to_print .. "\nswap"
      end
      if iup then
        inputs_to_print = inputs_to_print .. "\nup"
      end
      if idown then
        inputs_to_print = inputs_to_print .. "\ndown"
      end
      if ileft then
        inputs_to_print = inputs_to_print .. "\nleft"
      end
      if iright then
        inputs_to_print = inputs_to_print .. "\nright"
      end
      if engine.inputMethod == "touch" then
        inputs_to_print = inputs_to_print .. self.touchInputDetector:debugString()
      end
      GraphicsUtil.print(inputs_to_print, x, y + 195)
    end

    local drawX = self.frameOriginX + self:canvasWidth() / 2
    local drawY = 10
    local padding = 14

    GraphicsUtil.drawRectangle("fill", drawX - 5, drawY - 5, 1000, 100, 0, 0, 0, 0.5)
    GraphicsUtil.printf("Clock " .. engine.clock, drawX, drawY)

    drawY = drawY + padding
    GraphicsUtil.printf("Confirmed " .. #engine.confirmedInput, drawX, drawY)

    drawY = drawY + padding
    GraphicsUtil.printf("rollbackCount " .. engine.rollbackCount, drawX, drawY)

    drawY = drawY + padding
    GraphicsUtil.printf("game_over_clock " .. (engine.game_over_clock or 0), drawX, drawY)

    drawY = drawY + padding
      GraphicsUtil.printf("has chain panels " .. tostring(engine:hasChainingPanels()), drawX, drawY)

    drawY = drawY + padding
      GraphicsUtil.printf("has active panels " .. tostring(engine:hasActivePanels()), drawX, drawY)

    drawY = drawY + padding
    GraphicsUtil.printf("riselock " .. tostring(engine.rise_lock), drawX, drawY)

    drawY = drawY + padding
    GraphicsUtil.printf("P" .. engine.which .." Ended?: " .. tostring(engine:game_ended()), drawX, drawY)

  end
end

function PlayerStack:drawDebugPanels(shakeOffset)
  if not DebugSettings.showStackDebugInfo() then
    return
  end

  local engine = self.engine
  local mouseX, mouseY = GAME:transform_coordinates(love.mouse.getPosition())

  for row = 0, math.min(engine.height + 1, #engine.panels) do
    for col = 1, engine.width do
      local panel = engine.panels[row][col]
      local draw_x = (self.panelOriginX + (col - 1) * 16) * self.gfxScale
      local draw_y = (self.panelOriginY + (11 - (row)) * 16 + engine.displacement - shakeOffset) * self.gfxScale

      -- Require hovering over a stack to show details
      if mouseX >= self.panelOriginX * self.gfxScale and mouseX <= (self.panelOriginX + engine.width * 16) * self.gfxScale then
        if not (panel.color == 0 and panel.state == "normal") then
          GraphicsUtil.print(panel.state, draw_x, draw_y)
          if panel.matchAnyway then
            GraphicsUtil.print(tostring(panel.matchAnyway), draw_x, draw_y + 10)
            if panel.debug_tag then
              GraphicsUtil.print(tostring(panel.debug_tag), draw_x, draw_y + 20)
            end
          end
          if panel.chaining then
            GraphicsUtil.print("chaining", draw_x, draw_y + 30)
          end
        end
      end

      if mouseX >= draw_x and mouseX < draw_x + 16 * self.gfxScale and mouseY >= draw_y and mouseY < draw_y + 16 * self.gfxScale then
        local str = loc("pl_panel_info", row, col)
        for k, v in pairsSortedByKeys(panel) do
          str = str .. "\n" .. k .. ": " .. tostring(v)
        end

        local drawX = 30
        local drawY = 10

        GraphicsUtil.drawRectangle("fill", drawX - 5, drawY - 5, 100, 100, 0, 0, 0, 0.5)
        GraphicsUtil.printf(str, drawX, drawY)
      end
    end
  end
end

-- Renders the player's stack on screen
---@param matchEnded boolean?
---@param xOffset integer? provides an additional x offset e.g. from translation as scissors only operates in screen/canvas coordinates
---@param yOffset integer? provides an additional y offset e.g. from translation as scissors only operates in screen/canvas coordinates
function PlayerStack:render(matchEnded, xOffset, yOffset)
  prof.push("Stack:render")
  if self.canvas == nil then
    return
  end

  self:setDrawArea(xOffset, yOffset)
  self:drawCharacter()
  local shakeOffset = self:currentShakeOffset() / self.gfxScale

  self:drawPanels(shakeOffset)
  self:drawFrame()
  self:drawWall(shakeOffset, self.engine.height)
  self:render_cursor(shakeOffset, matchEnded)
  self:drawSwapHint(shakeOffset)
  self:drawCountdown()
  self:resetDrawArea()
  prof.pop("Stack:render")
end

-- Draws the pop effects and cards over the stack and over any attack sprite flying across it,
-- and the debug overlay over all of that so it stays readable
function PlayerStack:renderEffects()
  if self.canvas == nil then
    return
  end

  self:drawPopEffects()
  self:drawCards()
  self:drawDebugPanels(self:currentShakeOffset() / self.gfxScale)
  self:drawDebug()
end

function PlayerStack:getRating()
  local rating = tonumber(self.player.rating)
  if not rating and DebugSettings.showStackDebugInfo() then
    return 1544 + self.player.playerNumber
  end
  return rating
end

-- Draw the stacks cursor
function PlayerStack:render_cursor(shake, matchEnded)
  local engine = self.engine
  if engine.inputMethod == "touch" then
    if engine.cur_row == 0 and engine.cur_col == 0 then
      --no panel is touched, let's not draw the cursor
      return
    end
  end

  if engine.countdown_timer then
    if engine.clock % 2 ~= 0 then
      return
    end
  end

  local cursor = self.theme.images.cursor[(floor(self.engine.clock / 16) % 2) + 1]
  local desiredCursorWidth = 40
  local panelWidth = 16
  local scale_x = desiredCursorWidth / cursor.image:getWidth()
  local scale_y = 24 / cursor.image:getHeight()
  local xPosition = (engine.cur_col - 1) * panelWidth

  if self:game_ended() or matchEnded then
    GraphicsUtil.setColor(1, 1, 1, 0.3)
  end

  if self.inputMethod == "touch" then
    self:drawTouchCursor(engine.cur_row, engine.cur_col, shake)
  else
    drawGfxScaled(self, cursor.image, xPosition, (11 - (engine.cur_row)) * panelWidth + engine.displacement - shake, 0, scale_x, scale_y)
  end

  GraphicsUtil.setColor(1, 1, 1, 1)
end

-- Draw the one panel wide touch cursor on the panel at row and column
---@param row integer
---@param column integer
---@param shake number
function PlayerStack:drawTouchCursor(row, column, shake)
  local cursor = self.theme.images.cursor[(floor(self.engine.clock / 16) % 2) + 1]
  local panelWidth = 16
  local scale_x = 40 / cursor.image:getWidth()
  local scale_y = 24 / cursor.image:getHeight()
  local xPosition = (column - 1) * panelWidth
  local yPosition = (11 - row) * panelWidth + self.engine.displacement - shake
  drawQuadGfxScaled(self, cursor.image, cursor.touchQuads[1], xPosition, yPosition, 0, scale_x, scale_y)
  drawQuadGfxScaled(self, cursor.image, cursor.touchQuads[2], xPosition + 12, yPosition, 0, scale_x, scale_y)
end

---Mark the pair of panels starting at row and column for the player to swap, for touch players who have no cursor a hint can move
---@param row integer
---@param column integer the left panel's column
function PlayerStack:showSwapHint(row, column)
  self.swapHint = {row = row, column = column, swapCount = self.engine.swapCount}
end

---@return {row: integer, column: integer}? swapHint the pair to swap, nil once the player swapped after the hint was given
function PlayerStack:currentSwapHint()
  local swapHint = self.swapHint
  if swapHint and swapHint.swapCount ~= self.engine.swapCount then
    self.swapHint = nil
  end
  return self.swapHint
end

-- Draw the touch cursor on both panels of the pair a puzzle hint asks to swap
---@param shake number
function PlayerStack:drawSwapHint(shake)
  local swapHint = self:currentSwapHint()
  if swapHint then
    self:drawTouchCursor(swapHint.row, swapHint.column, shake)
    self:drawTouchCursor(swapHint.row, swapHint.column + 1, shake)
  end
end

-- Returns how much health the stack starts with, as its level sets it
---@return integer
function PlayerStack:getMaxHealth()
  return self.engine.levelData.maxHealth
end

function PlayerStack:getSurvivalTimes()
  local engine = self.engine
  return engine.stop_time, engine.shake_time, engine.pre_stop_time
end

function PlayerStack:getScore()
  return self.engine.score
end

function PlayerStack:getSpeed()
  return self.engine.speed
end

function PlayerStack:getSwapsLeft()
  local swapLimit = self.engine.stackOverConditions[MatchRules.StackOverConditions.SWAPS]
  if swapLimit then
    return swapLimit - self.engine.swapCount
  end
end

local function shouldFlashForFrame(frame)
  local flashFrames = 1
  flashFrames = 2
  return frame % (flashFrames * 2) < flashFrames
end

-- Returns the stack whose art the garbage a panel is part of is drawn with: its sender, or the stack itself if nobody sent it.
---@param panel Panel
---@return ClientStack
function PlayerStack:getGarbageArtSource(panel)
  return self.garbageSenders[panel.garbageId] or self
end

-- Draws every panel and garbage of the stack
---@param shakeOffset number how far up garbage that landed shakes the stack
function PlayerStack:drawPanels(shakeOffset)
  prof.push("Stack:drawPanels")
  local panelSet = panels[self.panels_dir]
  panelSet:prepareDraw()

  for row = 0, self.engine.height do
    for col = self.engine.width, 1, -1 do
      local panel = self.engine.panels[row][col]
      local draw_x = 4 + (col - 1) * 16
      local draw_y = 4 + (11 - (row)) * 16 + self.engine.displacement - shakeOffset
      if panel.color ~= 0 and panel.state ~= "popped" then
        if panel.isGarbage then
          self:drawGarbagePanel(panel, draw_x, draw_y, panelSet)
        else
          panelSet:addToDraw(panel, draw_x, draw_y, self.gfxScale, self.danger_col, self.danger_timer, self.engine.stop_time)
        end
      end
    end
  end

  panelSet:drawBatch()
  prof.pop("Stack:drawPanels")
end

-- Draws one panel's part of a garbage. The panel at the garbage's bottom right corner draws all of it.
---@param panel Panel
---@param x number
---@param y number
---@param panelSet Panels the set to draw the panel hidden in the garbage with
function PlayerStack:drawGarbagePanel(panel, x, y, panelSet)
  local artSource = self:getGarbageArtSource(panel)

  local isBottomRightCorner = panel.x_offset == panel.width - 1 and panel.y_offset == 0
  if isBottomRightCorner then
    if panel.state ~= "matched" or panel.timer <= panel.pop_time then
      if panel.metal then
        panels[artSource.panels_dir]:drawMetalGarbage(x, y, panel.width, self.gfxScale)
      else
        -- any chain where the face is situated above row 12 is going to look the same so there is no need to render it accurately
        -- filler sprites at the bottom of the garbage alternate in a sequence of 4 so we can use a block with the same pattern
        local drawHeight = math.min(panel.height, 28 + panel.height % 4)
        local garbageX = x - (panel.width - 1) * 16
        local garbageY = y - (drawHeight - 1) * 16

---@diagnostic disable-next-line: param-type-mismatch
        artSource.character:drawGarbage(garbageX, garbageY, panel.width, drawHeight, self.gfxScale)
      end
    end
  end

  if panel.state == "matched" then
    local flash_time = panel.initial_time - panel.timer
    if flash_time >= self.engine.levelData.frameConstants.FLASH then
      if panel.timer > panel.pop_time then
        self:drawMatchedGarbagePanel(panel, x, y, artSource)
      elseif panel.y_offset == -1 then
        panelSet:addToDraw(panel, x, y, self.gfxScale, self.danger_col, self.danger_timer, self.engine.stop_time)
      end
    elseif shouldFlashForFrame(flash_time) == false then
      self:drawMatchedGarbagePanel(panel, x, y, artSource)
    else
      local flashImage
      if panel.metal then
        flashImage = panels[artSource.panels_dir].images.metals.flash
      else
        flashImage = artSource.character.images.flash
      end
      local flashed_w, flashed_h = flashImage:getDimensions()
      drawGfxScaled(self, flashImage, x, y, 0, 16 / flashed_w, 16 / flashed_h)
    end
  end
end

-- Draws a panel of matched garbage that hasn't popped yet.
---@param panel Panel
---@param x number
---@param y number
---@param artSource ClientStack
function PlayerStack:drawMatchedGarbagePanel(panel, x, y, artSource)
  if panel.metal then
    local metals = panels[artSource.panels_dir].images.metals
    local metall_w, metall_h = metals.left:getDimensions()
    local metalr_w, metalr_h = metals.right:getDimensions()
    drawGfxScaled(self, metals.left, x, y, 0, 8 / metall_w, 16 / metall_h)
    drawGfxScaled(self, metals.right, x + 8, y, 0, 8 / metalr_w, 16 / metalr_h)
  else
    local popImage = artSource.character.images.pop
    local popped_w, popped_h = popImage:getDimensions()
    drawGfxScaled(self, popImage, x, y, 0, 16 / popped_w, 16 / popped_h)
  end
end


----------------------------------------------------------------
--- Functions to be converted to PlayerStack use over engine ---
---   this will primarily consist of SFX related functions   ---
----------------------------------------------------------------


local MAX_TAUNT_PER_10_SEC = 4

function PlayerStack:can_taunt()
  local battleRoom = GAME.battleRoom
  if battleRoom and battleRoom.gameScene and battleRoom.gameScene.shouldDisableTauntSounds and battleRoom.gameScene:shouldDisableTauntSounds() then
    return false
  end
  return self.taunt_queue:len() < MAX_TAUNT_PER_10_SEC or self.taunt_queue:peek() + 10 < love.timer.getTime()
end

-- Plays a random one of the character's taunts here and for the other players
---@param direction "up"|"down"
---@param taunts SfxGroup
function PlayerStack:taunt(direction, taunts)
  while self.taunt_queue:len() >= MAX_TAUNT_PER_10_SEC do
    self.taunt_queue:pop()
  end
  self.taunt_queue:push(love.timer.getTime())

  local index = math.random(#taunts.sources)
  self:emitSignal("taunted", self, direction, index)
  GAME.netClient:sendTaunt(direction, index)
end

-- calculates at how many frames the stack's multibar tops out
function PlayerStack:calculateMultibarFrameCount()
  -- for a realistic max stop, let's only compare obtainable stop while topped out - while not topped out, stop doesn't matter after all
  -- x5 chain while topped out (bonus stop from extra chain links is capped at x5)
  local maxStop = self.engine:calculateStopTime(3, true, true, 5)

  -- while topped out, stop from combos is capped at 10 combo
  maxStop = math.max(maxStop, self.engine:calculateStopTime(10, true, false))

  local framesBySize = self.engine.levelData.stop.framesBySize
  if framesBySize then
    for _, frames in ipairs(framesBySize.dangerCombo or {}) do
      maxStop = math.max(maxStop, frames)
    end
    for _, frames in ipairs(framesBySize.dangerChain or {}) do
      maxStop = math.max(maxStop, frames)
    end
  end

  return math.max(240, maxStop)
end

-- determine whether to play danger music
-- Changed this to play danger when something in top 3 rows
-- and to play normal music when nothing in top 3 or 4 rows
function PlayerStack:shouldPlayDangerMusic()
  if not self.danger_music then
    -- currently playing normal music
    for row = self.engine.height - 2, self.engine.height do
      local panelRow = self.engine.panels[row]
      for column = 1, self.engine.width do
        if panelRow[column].color ~= 0 and panelRow[column].state ~= "falling" or panelRow[column]:dangerous() then
          if self.engine.shake_time > 0 then
            return false
          else
            return true
          end
        end
      end
    end
  else
    --currently playing danger
    local minRowForDangerMusic = self.engine.height - 2
    if config.danger_music_changeback_delay then
      minRowForDangerMusic = self.engine.height - 3
    end
    for row = minRowForDangerMusic, self.engine.height do
      local panelRow = self.engine.panels[row]
      for column = 1, self.engine.width do
        if panelRow[column].color ~= 0 then
          return true
        end
      end
    end
  end

  return false
end

function PlayerStack:getAttackPatternData()
  local data, state = self.engine:getAttackPatternData()
  if data then
    data.disableQueueLimit = self.player.human
    data.extraInfo.playerName = self.player.name
    data.extraInfo.gpm = self.analytic:getRoundedGPM(self.engine.clock) or 0
  end

  return data, state
end

-- calculate which columns should bounce
function PlayerStack.updateDangerBounce(self)
  if not self.engine.behaviours.passiveRaise then
    -- no passive raise, no danger
    return
  end

  self.danger = false
  for column = 1, self.engine.width do
    self.danger_col[column] = false
  end

  for row = self.engine.height - 1, self.engine.height do
    local panelRow = self.engine.panels[row]
    if panelRow then
      for idx = 1, self.engine.width do
        if panelRow[idx]:dangerous() then
          self.danger = true
          self.danger_col[idx] = true
        end
      end
    end
  end

  if self.danger then
    if self.engine.wasToppedOut and self.engine.speed ~= 0 then
      -- Player has topped out, panels hold the "flattened" frame
      self.danger_timer = 0
    elseif self.engine.stop_time == 0 then
      self.danger_timer = self.danger_timer + 1
    end
  else
    self.danger_timer = 0
  end
end

return PlayerStack