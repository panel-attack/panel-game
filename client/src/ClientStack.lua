local class = require("common.lib.class")
local consts = require("common.engine.consts")
local ReplayV3 = require("common.data.ReplayV3")
local Signal = require("common.lib.signal")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local StackLayout = require("client.src.graphics.StackLayout")
local ModController = require("client.src.mods.ModController")

local STACK_Y_THEMES_PLACE_LABELS_FOR = 108

-- Draws an image at the given spot while scaling all coordinate and scale values with stack.gfxScale
local function drawGfxScaled(stack, img, x, y, rot, xScale, yScale)
  xScale = xScale or 1
  yScale = yScale or 1
  GraphicsUtil.draw(img, x * stack.gfxScale, y * stack.gfxScale, rot, xScale * stack.gfxScale, yScale * stack.gfxScale)
end

---The base class for a client side wrapper around an engine stack
---Supports general properties for positioning and drawing
---@class ClientStack : Signal
---@field is_local boolean if the Stack gets its inputs live from the local client or not
---@field character Character the character to use for drawing and sounds
---@field theme table the theme to determine offsets via theme for multibar and other properties
---@field panels_dir string id of the panel set to use for metal garbage assets and panels
---@field baseWidth integer
---@field baseHeight integer
---@field gfxScale number scale factor for the entire Stack, default: 3
---@field panelOriginXOffset integer how far the panel origin is offset relative to frame at scale 1
---@field panelOriginYOffset integer how far the panel origin is offset relative to frame at scale 1
---@field canvas boolean if the stack is supposed to be drawn
---@field portraitFade number inverse opacity of the character portrait
---@field engine BaseStack the engine actually running the physics
---@field multiBarFrameCount integer at how many frames the BaseStack's multibar tops out
---@field player MatchParticipant
---@field danger_music boolean
---@field garbageSource ClientStack The stack the garbage assets are used from
---@field labelOriginY number what the theme's positions beside the stack count from
---@field assets IngameAssetPack
---@field renderIndex integer determines the position of the stack and how some elements are rendered
---@field player_number integer used for display ordering
---@field combo_chain_play {type: integer, size: integer}? the attack whose character sound plays with the frame's other sounds

---@class ClientStack
local ClientStack = class(
---@param self ClientStack
---@param args table
function(self, args)
  self = self

  assert(args.engine)
  assert(args.characterId)

  self.engine = args.engine
  -- player number according to the multiplayer server, for game outcome reporting 
  self.player_number = args.player_number or args.engine.which
  self.is_local = args.player and args.player.isLocal or args.engine.is_local
  self.character = characters[args.characterId]
  ModController:loadModFor(self.character, self)
  self.theme = args.theme or themes[config.theme]

  self.panels_dir = args.panels_dir
  if not self.panels_dir or not panels[self.panels_dir] then
    self.panels_dir = config.panels
  end

  -- graphics
  -- also relevant for the touch input controller method besides general drawing
  self.baseWidth = 104
  self.baseHeight = 204
  self.panelOriginXOffset = 4
  self.panelOriginYOffset = 4
  self.gfxScale = StackLayout.USUAL_SCALE
  -- stacks no longer have a canvas but some functions bool check it to determine whether they should run or not
  -- mostly for tests / not running extra in some scenarios; should be removed once they have been adjusted
  self.canvas = true
  self.portraitFade = 0

  self.danger_music = false
  self.combo_chain_play = nil

  Signal.turnIntoEmitter(self)
  self:createSignal("dangerMusicChanged")
end)

-- Provides the X origin to draw an element of the stack
-- cameFromLegacyScoreOffset - set to true if this used to use the "score" position in legacy themes
function ClientStack:elementOriginX(cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled)
  assert(cameFromLegacyScoreOffset ~= nil)
  assert(legacyOffsetIsAlreadyScaled ~= nil)
  local x = 546
  if self.renderIndex == 2 then
    x = 642
  end
  if cameFromLegacyScoreOffset == false or themes[config.theme]:offsetsAreFixed() then
    x = self.origin_x
    if legacyOffsetIsAlreadyScaled == false or themes[config.theme]:offsetsAreFixed() then
      x = x * self.gfxScale
    end
  end
  return x
end

-- Provides the Y origin to draw an element of the stack
-- cameFromLegacyScoreOffset - set to true if this used to use the "score" position in legacy themes
function ClientStack:elementOriginY(cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled)
  assert(cameFromLegacyScoreOffset ~= nil)
  assert(legacyOffsetIsAlreadyScaled ~= nil)
  local y = 208
  if cameFromLegacyScoreOffset == false or themes[config.theme]:offsetsAreFixed() then
    y = self.labelOriginY
    if legacyOffsetIsAlreadyScaled == false or themes[config.theme]:offsetsAreFixed() then
      y = y * self.gfxScale
    end
  end
  return y
end

-- Provides the X position to draw an element of the stack, shifted by the given offset and mirroring
-- themePositionOffset - the theme offset array
-- cameFromLegacyScoreOffset - set to true if this used to use the "score" position in legacy themes
-- legacyOffsetIsAlreadyScaled - set to true if the offset used to be already scaled in legacy themes
function ClientStack:elementOriginXWithOffset(themePositionOffset, cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled)
  if legacyOffsetIsAlreadyScaled == nil then
    legacyOffsetIsAlreadyScaled = false
  end
  local xOffset = themePositionOffset[1]
  if cameFromLegacyScoreOffset == false or themes[config.theme]:offsetsAreFixed() then
    xOffset = xOffset * self.mirror_x
  end
  if cameFromLegacyScoreOffset == false and themes[config.theme]:offsetsAreFixed() == false and legacyOffsetIsAlreadyScaled == false then
    xOffset = xOffset * self.gfxScale
  end
  local x = self:elementOriginX(cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled) + xOffset
  return x
end

-- Provides the Y position to draw an element of the stack, shifted by the given offset and mirroring
-- themePositionOffset - the theme offset array
-- cameFromLegacyScoreOffset - set to true if this used to use the "score" position in legacy themes
function ClientStack:elementOriginYWithOffset(themePositionOffset, cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled)
  if legacyOffsetIsAlreadyScaled == nil then
    legacyOffsetIsAlreadyScaled = false
  end
  local yOffset = themePositionOffset[2]
  if cameFromLegacyScoreOffset == false and themes[config.theme]:offsetsAreFixed() == false and legacyOffsetIsAlreadyScaled == false then
    yOffset = yOffset * self.gfxScale
  end
  local y = self:elementOriginY(cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled) + yOffset
  return y
end

-- Provides the X position to draw a label of the stack, shifted by the given offset, mirroring and label width
-- themePositionOffset - the theme offset array
-- cameFromLegacyScoreOffset - set to true if this used to use the "score" position in legacy themes
-- width - width of the drawable
-- percentWidthShift - the percent of the width you want shifted left
function ClientStack:labelOriginXWithOffset(themePositionOffset, scale, cameFromLegacyScoreOffset, width, percentWidthShift, legacyOffsetIsAlreadyScaled)
  local x = self:elementOriginXWithOffset(themePositionOffset, cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled)

  if percentWidthShift > 0 then
    x = x - math.floor((percentWidthShift * width * scale))
  end

  return x
end

-- Returns where a theme's label for the stack is drawn
---@param image love.Texture
---@param themePositionOffset number[]
---@param scale number
---@param cameFromLegacyScoreOffset boolean if old themes place it from the score
---@param legacyOffsetIsAlreadyScaled boolean? if old themes scale its position themselves
---@return number x
---@return number y
function ClientStack:getLabelPosition(image, themePositionOffset, scale, cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled)
  local percentWidthShift = 0
  -- If we are mirroring from the right, move the full width left
  if cameFromLegacyScoreOffset == false or themes[config.theme]:offsetsAreFixed() then
    percentWidthShift = self.multiplication
  end

  local x = self:labelOriginXWithOffset(themePositionOffset, scale, cameFromLegacyScoreOffset, image:getWidth(), percentWidthShift,
                                        legacyOffsetIsAlreadyScaled)
  local y = self:elementOriginYWithOffset(themePositionOffset, cameFromLegacyScoreOffset, legacyOffsetIsAlreadyScaled)
  return x, y
end

-- Sets up renderIndex-specific properties and assets
-- Configures stack positioning parameters for a specific render index (1 for left, 2 for right)
function ClientStack:setupForRenderIndex(renderIndex)
  self.renderIndex = renderIndex

  if renderIndex == 1 then
    self.mirror_x = 1
    self.multiplication = 0
  elseif renderIndex == 2 then
    self.mirror_x = -1
    self.multiplication = 1
  else
    error("Invalid renderIndex: " .. tostring(renderIndex) .. ". Expected 1 or 2.")
  end
  self:assignAssets(GAME.theme:getIngameAssetPack(renderIndex))
end

-- Positions the stack draw position for the given player
function ClientStack:moveForRenderIndex(renderIndex)
  self:setupForRenderIndex(renderIndex)
  
  local centerX = (GAME.globalCanvas:getWidth() / 2)
  local stackWidth = self:canvasWidth()
  local innerStackXMovement = 100
  local outerStackXMovement = stackWidth + innerStackXMovement
  local outerNonScaled = centerX - (outerStackXMovement * self.mirror_x)

  local frameOriginNonScaled = outerNonScaled
  if self.mirror_x == -1 then
    frameOriginNonScaled = outerNonScaled - stackWidth
  end
  
  self:moveToUsualHeight(frameOriginNonScaled)
end

-- Moves the stack where its health fits below it, and leaves its labels where themes place them.
---@param x integer in screen coordinates
function ClientStack:moveToUsualHeight(x)
  self:moveToPosition(x, StackLayout.USUAL_Y)
  self.labelOriginY = STACK_Y_THEMES_PLACE_LABELS_FOR / self.gfxScale + self.panelOriginYOffset
end

-- Positions the stack centered on screen (for puzzle mode)
function ClientStack:moveToCenterPosition()
  local stackWidthUnscaled = self.baseWidth + self.panelOriginXOffset
  local centeredX = (consts.CANVAS_WIDTH - stackWidthUnscaled * self.gfxScale) / 2

  self:moveToUsualHeight(centeredX)
end

---@param x integer in screen coordinates
---@param y integer in screen coordinates
function ClientStack:moveToPosition(x, y)
  self.frameOriginX = x / self.gfxScale
  self.frameOriginY = y / self.gfxScale
  self.panelOriginX = self.frameOriginX + self.panelOriginXOffset
  self.panelOriginY = self.frameOriginY + self.panelOriginYOffset
  self.labelOriginY = self.panelOriginY
  local stackWidth = self.mirror_x == -1 and self:canvasWidth() or 0
  local outerNonScaled = x + stackWidth
  self.origin_x = (self.panelOriginXOffset * self.mirror_x) + (outerNonScaled / self.gfxScale)
end

-- Returns if the stack starts with more than 1 health. A stack with only 1 is out as soon as it stays topped out.
---@return boolean
function ClientStack:hasHealthToSpare()
  return self:getMaxHealth() > 1
end

-- to be used in conjunction with resetDrawArea
-- sets the draw area for the Stack by defining an area outside of which all draws are cut off
--   and translating following draws to be relative to the top left origin of the area
---@param xOffset integer? provides an additional x offset e.g. from translation as scissors only operates in screen/canvas coordinates
---@param yOffset integer? provides an additional y offset e.g. from translation as scissors only operates in screen/canvas coordinates
function ClientStack:setDrawArea(xOffset, yOffset)
  xOffset = xOffset or 0
  yOffset = yOffset or 0
  -- this used to be a canvas instead but turns out switching between canvases can be quite the overhead
  love.graphics.setScissor(xOffset + self.frameOriginX * self.gfxScale, yOffset + self.frameOriginY * self.gfxScale, self.baseWidth * self.gfxScale, self.baseHeight * self.gfxScale)
  love.graphics.push("transform")
  love.graphics.translate(self.frameOriginX * self.gfxScale, self.frameOriginY * self.gfxScale)
end

-- to be used in conjunction with setDrawArea
-- resets the draw area and removes the translation
function ClientStack:resetDrawArea()
  love.graphics.pop()
  love.graphics.setScissor()
end

function ClientStack:drawCharacter()
  if self.engine.do_countdown then
    if self.engine.clock and self.engine.clock > 0 then
      local desiredFade = config.portrait_darkness / 100
      local startFrame = 50
      local fadeDuration = 30
      if self.engine.clock <= 50 then
        self.portraitFade = 0
      elseif self.engine.clock > 50 and self.engine.clock <= startFrame + fadeDuration then
        local percent = (self.engine.clock - startFrame) / fadeDuration
        self.portraitFade = desiredFade * percent
      end
    end
  else
    self.portraitFade = config.portrait_darkness / 100
  end

  self.character:drawPortrait(self.renderIndex, self.panelOriginXOffset, self.panelOriginYOffset, self.portraitFade, self.gfxScale)
end

function ClientStack:drawFrame()
  local frameImage = self.assets.frame

  if frameImage then
    local scaleX = self:canvasWidth() / frameImage:getWidth()
    local scaleY = self:canvasHeight() / frameImage:getHeight()
    GraphicsUtil.draw(frameImage, 0, 0, 0, scaleX, scaleY)
  end
end

function ClientStack:drawWall(displacement, rowCount)
  local wallImage = self.assets.wall

  if wallImage then
    local y = (4 - displacement + rowCount * 16) * self.gfxScale
    local width = 96
    local scaleX = width * self.gfxScale / wallImage:getWidth()
    GraphicsUtil.draw(wallImage, 4 * self.gfxScale, y, 0, scaleX, scaleX)
  end
end

function ClientStack:drawCountdown()
  if self.engine.do_countdown and self.engine.countdown_timer and self.engine.countdown_timer > 0 then
    local ready_x = 16
    local initial_ready_y = 4
    local ready_y_drop_speed = 6
    local ready_y = initial_ready_y + (math.min(8, self.engine.clock) - 1) * ready_y_drop_speed
    local countdown_x = 44
    local countdown_y = 68
    if self.engine.clock <= 8 then
      drawGfxScaled(self, themes[config.theme].images.IMG_ready, ready_x, ready_y)
    elseif self.engine.clock >= 9 and self.engine.countdown_timer and self.engine.countdown_timer > 0 then
      if self.engine.countdown_timer >= 100 then
        drawGfxScaled(self, themes[config.theme].images.IMG_ready, ready_x, ready_y)
      end
      local IMG_number_to_draw = themes[config.theme].images.IMG_numbers[math.ceil(self.engine.countdown_timer / 60)]
      if IMG_number_to_draw then
        drawGfxScaled(self, IMG_number_to_draw, countdown_x, countdown_y)
      end
    end
  end
end

function ClientStack:canvasWidth()
  return self.baseWidth * self.gfxScale
end

function ClientStack:canvasHeight()
  return self.baseHeight * self.gfxScale
end

function ClientStack.attackSoundInfoForMatch(isChainLink, chainSize, comboSize, metalCount)
  if metalCount > 0 then
    return {type = consts.ATTACK_TYPE.shock, size = metalCount}
  elseif isChainLink then
    return {type = consts.ATTACK_TYPE.chain, size = chainSize}
  elseif comboSize > 3 then
    return {type = consts.ATTACK_TYPE.combo, size = comboSize}
  end
  return nil
end

-- Queues the character sound for an attack to play with the frame's other sounds, if the attack is big enough for one
---@param isChainLink boolean
---@param chainSize integer
---@param comboSize integer
---@param metalCount integer
function ClientStack:queueAttackSoundEffect(isChainLink, chainSize, comboSize, metalCount)
  if self:canPlaySfx() then
    self.combo_chain_play = self.attackSoundInfoForMatch(isChainLink, chainSize, comboSize, metalCount)
  end
end

-- Plays the character sound of the queued attack, if there is one
function ClientStack:playQueuedAttackSound()
  if self.combo_chain_play then
    self.character:playAttackSfx(self.combo_chain_play)
    self.combo_chain_play = nil
  end
end

---@param doCountdown boolean if the stack should have a countdown at the beginning
function ClientStack:setCountdown(doCountdown)
  self.engine:setCountdown(doCountdown)
end

---@return boolean
function ClientStack:isCatchingUp()
  return self.engine.play_to_end == true and not self:game_ended()
end

-- Remembers a stack whose garbage this one may get, to draw the garbage with its art
---@param garbageSource ClientStack
function ClientStack:setGarbageSource(garbageSource)
  self.garbageSource = garbageSource
end

function ClientStack:setMaxRunsPerFrame(maxRunsPerFrame)
  self.engine:setMaxRunsPerFrame(maxRunsPerFrame)
end

---@return boolean
function ClientStack:game_ended()
  return self.engine:game_ended()
end

---@param assetPack IngameAssetPack
function ClientStack:assignAssets(assetPack)
  self.assets = assetPack
end

-- Runs a stack that plays recorded inputs up to its newest input as fast as it can
---@param enable boolean
function ClientStack:enableCatchup(enable)
end

-- Returns who played the stack and what it looked like, as a replay keeps it
---@param stackIndex integer the index of the engine's stack in the replay
---@return StackMetadata
function ClientStack:toReplayMetadata(stackIndex)
  local metadata = ReplayV3.createStackMetadata(stackIndex, self.character.id, self.panels_dir, self.player and self.player.wins)
  metadata.renderIndex = self.renderIndex
  return metadata
end

function ClientStack:deinit()
  ModController:releaseModsFor(self)
end

---@alias GarbageTarget {frameOriginX: number, frameOriginY: number, mirror_x: integer, canvasWidth: number}

---@param garbageTarget GarbageTarget
function ClientStack:setGarbageTarget(garbageTarget)
  self.garbageTarget = garbageTarget
end

--------------------------------
------ abstract functions ------
--------------------------------

function ClientStack:runGameOver()
  error("did not implement runGameOver")
end

-- Returns how much health the stack starts with
---@return integer
function ClientStack:getMaxHealth()
  error("did not implement getMaxHealth")
end

-- Returns if the stack has inputs it hasn't played yet
---@return boolean
function ClientStack:hasInputsToPlay()
  return false
end

-- Takes what the player of the stack presses this frame
---@return string? input nil for a stack that plays by itself
function ClientStack:readControls()
end

-- Returns if the stack can stay alive for a while when topped out, which a multibar shows
---@return boolean
function ClientStack:hasMultibar()
  return true
end

-- Returns the times that keep the stack alive while topped out, in frames. A stack without panels has none.
---@return integer stopTime
---@return integer shakeTime
---@return integer preStopTime
---@return integer peakShakeTime what the shake time was when the shaking started
function ClientStack:getSurvivalTimes()
  return 0, 0, 0, 0
end

-- Returns how many swaps the player has left in a match that limits them
---@return integer?
function ClientStack:getSwapsLeft()
end

---@return integer? score nil for a stack that has none
function ClientStack:getScore()
end

-- Returns the speed the stack rises at
---@return number? speed nil for a stack that doesn't rise
function ClientStack:getSpeed()
  error("did not implement getSpeed")
end

-- Returns the player's rating, or what is shown in its place
---@return number?
function ClientStack:getRating()
  error("did not implement getRating")
end

---@return boolean
function ClientStack:canPlaySfx()
  error("did not implement canPlaySfx")
end

---@param matchEnded boolean?
function ClientStack:render(matchEnded)
  error("did not implement render")
end

-- Returns the attacks the stack sent as an attack file writes them, nil when it sent none or isn't a player's
---@return table? attackSettings
---@return table? state how the file is written, see FileUtils.writeJson
function ClientStack:getAttackPatternData()
  return nil
end

-- Draws what belongs above the stack and above anything flying over it, such as pop effects and cards.
-- The match calls it after every stack and telegraph has been drawn.
function ClientStack:renderEffects()
end

return ClientStack
