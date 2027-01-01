local class = require("common.lib.class")
local logger = require("common.lib.logger")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local TELEGRAPH_HEIGHT = 16
local TELEGRAPH_PADDING = 2 --vertical space between telegraph and stack
local TELEGRAPH_BLOCK_WIDTH = 26
local ICON_WIDTH = 24

-- Sender is the sender of these attacks, must implement clock, frameOriginX, frameOriginY, and character
local Telegraph = {}

Telegraph.HEIGHT_ABOVE_STACK = TELEGRAPH_HEIGHT + TELEGRAPH_PADDING

--The telegraph_attack_animation below refers the little loop shape attacks make before they start traveling toward the target.
local telegraph_attack_animation_speed = {
    4,4,4,4,4,2,2,2,2,1,
    1,1,1,.5,.5,.5,.5,1,1,1,
    1,2,2,2,2,4,4,4,4,8}

--the following are angles out of 64, 0 being right, 32 being left, 16 being down, and 48 being up.
local telegraph_attack_animation_angles = {}
--[1] for attacks where the destination is right of the origin

telegraph_attack_animation_angles[1] = {}
for i=24,24+#telegraph_attack_animation_speed-1 do
  telegraph_attack_animation_angles[1][#telegraph_attack_animation_angles[1]+1] = i%64
end
--[-1] for attacks where the destination is left of the origin
telegraph_attack_animation_angles[-1] = {}
local leftward_animation_angle = 8
while #telegraph_attack_animation_angles[-1] <= #telegraph_attack_animation_speed do
  telegraph_attack_animation_angles[-1][#telegraph_attack_animation_angles[-1]+1] = leftward_animation_angle
  leftward_animation_angle = leftward_animation_angle - 1
  if leftward_animation_angle < 0 then
    leftward_animation_angle = 64
  end
end

local telegraph_attack_animation = {}
telegraph_attack_animation[1] = {}
local leftward_or_rightward = {-1, 1}
for k, animation in ipairs(leftward_or_rightward) do
  telegraph_attack_animation[animation] = {}
  for frame=1,#telegraph_attack_animation_speed do
    local distance = telegraph_attack_animation_speed[frame]
    local angle = telegraph_attack_animation_angles[animation][frame]/64

                --[[ use trigonometry to find the change in x and the change in y, given the hypotenuse (telegraph_attack_animation_speed) and the angle we should be traveling (2*math.pi*telegraph_attack_animation_angles[left_or_right][frame]/64)
                
                I think:              
                change in y will be hypotenuse*sin angle
                change in x will be hypotenuse*cos angle
                --]]

    telegraph_attack_animation[animation][frame] = {}
    telegraph_attack_animation[animation][frame].dx = distance * math.cos(angle*2*math.pi)
    telegraph_attack_animation[animation][frame].dy = distance * math.sin(angle*2*math.pi)
  end
end

-- Returns the left end of a place on the receiver's telegraph, in its units
---@param receiver GarbageTarget
---@param index integer from 0, the place nearest the stack's outer end
---@return number
function Telegraph:telegraphRenderXPosition(receiver, index)
  local increment = -TELEGRAPH_BLOCK_WIDTH * receiver.mirror_x

  local result = receiver.frameOriginX
  if receiver.mirror_x == 1 then
    result = result + receiver:canvasWidth() / receiver.gfxScale + increment
  end

  result = result + (increment * index)

  return result
end

-- Returns where the icon in the place is on the screen
---@param receiver ClientStack
---@param index integer of the place, 0 for the first
---@return number x
---@return number y
---@return number width
---@return number height
function Telegraph:getIconArea(receiver, index)
  local scale = receiver.gfxScale
  local x = self:telegraphRenderXPosition(receiver, index) * scale
  local y = (receiver.frameOriginY - Telegraph.HEIGHT_ABOVE_STACK) * scale
  return x, y, ICON_WIDTH * scale, TELEGRAPH_HEIGHT * scale
end

function Telegraph:attackAnimationStartFrame()
  -- In games PA is inspired by the attack animation only happens after the card_animation
  -- In PA garbage is removed from telegraph early in order to afford the 1 second desync tolerance for online play
  -- to compensate, both attacks and telegraph are shown earlier so they are shown long enough and early enough
  -- their attacks being rendered immediately produces a decent compromise on visuals
  return 2
end

function Telegraph:attackAnimationEndFrame()
  return GARBAGE_TRANSIT_TIME + 1
end

-- how many frames the attack for a piece of garbage has been underway
-- garbage records the stopWatch it was earned at, which lags behind the clock by countdowns and other pauses of the physics
---@param sender ClientStack
---@param frameEarned integer
---@return integer
function Telegraph:attackFrame(sender, frameEarned)
  return sender.engine.stopWatch - frameEarned
end

Telegraph.totalTimeAfterLoopToDestination = (Telegraph:attackAnimationEndFrame() - (Telegraph:attackAnimationStartFrame() + #telegraph_attack_animation_speed))
-- TODO:
-- animation seems to start 1 frame early and the loopy part does not spin quite as far outwards it seems
function Telegraph:renderAttack(sender, receiver, frameEarned, telegraphIndex, rowOrigin, colOrigin)
  local attackFrame = self:attackFrame(sender, frameEarned)
  if attackFrame < self:attackAnimationStartFrame() or attackFrame >= self:attackAnimationEndFrame() then
    return
  end

  local character = sender.character
  local width, height = character.telegraph_garbage_images["attack"]:getDimensions()
  local imageScale = 16 / math.max(width, height)

  if sender.opacityForFrame then
    GraphicsUtil.setColor(1, 1, 1, sender:opacityForFrame(attackFrame, 1, 8))
  end

  local destinationX = self:telegraphRenderXPosition(receiver, telegraphIndex) + (TELEGRAPH_BLOCK_WIDTH / 2) - ((TELEGRAPH_BLOCK_WIDTH / 16) / 2)
  destinationX = destinationX * receiver.gfxScale

  local attackX = (colOrigin - 1) * 16 + sender.panelOriginX
  local attackY = (11 - rowOrigin) * 16 + sender.panelOriginY + (sender.displacement or 0)
  -- -1 for left, 1 for right
  local horizontalDirection = math.sign(destinationX - attackX * sender.gfxScale)

  -- We can't guarantee every frame was rendered, so we must calculate the exact location regardless of how many frames happened.
  for frame = 1, math.min(attackFrame - self:attackAnimationStartFrame(), #telegraph_attack_animation_speed) do
    attackX = attackX + telegraph_attack_animation[horizontalDirection][frame].dx
    attackY = attackY + telegraph_attack_animation[horizontalDirection][frame].dy
  end

  -- at the start of an attack, the attack sprite makes a small half loop around its origin
  --  that is mostly independent of where the attack goes after (except for choosing the side around which to loop)
  if attackFrame <= #telegraph_attack_animation_speed + self:attackAnimationStartFrame() then
    -- if we aren't past the loopy part yet, draw directly
    local attackScale = sender.gfxScale * imageScale
    GraphicsUtil.draw(character.telegraph_garbage_images["attack"], attackX * sender.gfxScale, attackY * sender.gfxScale, 0, attackScale, attackScale)
  else
    -- if we are, attackOriginX and attackOriginY are set to the end of the loopy animation now
    -- that means we have to calculate the distance to the desired garbage
    -- and then split up the remaining distance in equal steps across frames
    --
    -- Note that the destination can change after the attack animation started:
    -- According to my insight the destination only ever moves FURTHER AWAY
    -- in that event, the attack animation would skip slightly ahead in that moment; we don't do interpolation for that so far
    attackFrame = attackFrame - (self:attackAnimationStartFrame() + #telegraph_attack_animation_speed)
    local percent =  attackFrame / Telegraph.totalTimeAfterLoopToDestination

    local destinationY = (receiver.frameOriginY - Telegraph.HEIGHT_ABOVE_STACK - TELEGRAPH_PADDING) * receiver.gfxScale
    attackX = attackX * sender.gfxScale
    attackY = attackY * sender.gfxScale
    attackX = attackX + percent * (destinationX - attackX)
    attackY = attackY + percent * (destinationY - attackY)

    local attackScale = (sender.gfxScale + percent * (receiver.gfxScale - sender.gfxScale)) * imageScale
    GraphicsUtil.draw(character.telegraph_garbage_images["attack"], attackX, attackY, 0, attackScale, attackScale)
  end

  GraphicsUtil.setColor(1, 1, 1, 1)
end

-- An attack that is still on the telegraph of the stack it is aimed at
---@class TelegraphAttack
---@field sender ClientStack
---@field garbage Garbage
---@field queuePosition integer how many of its sender's attacks land before it

-- Returns the attacks on the telegraph of each stack, those their senders send next first
---@param match ClientMatch
---@return table<ClientStack, TelegraphAttack[]>
function Telegraph.getAttacksByReceiver(match)
  local attacksByReceiver = {}
  for i, sender in ipairs(match.stacks) do
    if not sender:game_ended() then
      local garbageQueue = sender.engine.outgoingGarbage
      local receivers = {}
      for _, attack in ipairs(match.engine.garbageRouter.attackTurnsByStack[i]:getLatestDecision().telegraphedAttacks) do
        receivers[garbageQueue.history[attack.historyIndex]] = match.stacks[attack.targetIndex]
      end
      local stagedCount = #garbageQueue.stagedGarbage
      for j = stagedCount, 1, -1 do
        local garbage = garbageQueue.stagedGarbage[j]
        local receiver = receivers[garbage]
        if receiver then
          local attacks = attacksByReceiver[receiver] or {}
          attacks[#attacks + 1] = {sender = sender, garbage = garbage, queuePosition = stagedCount - j}
          attacksByReceiver[receiver] = attacks
        end
      end
    end
  end
  for _, attacks in pairs(attacksByReceiver) do
    table.sort(attacks, function(a, b)
      if a.queuePosition ~= b.queuePosition then
        return a.queuePosition < b.queuePosition
      elseif a.garbage.frameEarned ~= b.garbage.frameEarned then
        return a.garbage.frameEarned < b.garbage.frameEarned
      end
      return a.sender.engine.which < b.sender.engine.which
    end)
  end
  return attacksByReceiver
end

-- Draws the attacks on their way to a stack, those without a place on its telegraph flying to the last one
---@param receiver ClientStack
---@param attacks TelegraphAttack[] on the receiver
---@param placeCount integer how many attacks the telegraph has room for
function Telegraph:renderAttacks(receiver, attacks, placeCount)
  if config.renderAttacks then
    for i, attack in ipairs(attacks) do
      self:renderAttacksOfGarbage(attack.sender, receiver, attack.garbage, math.min(i, placeCount) - 1)
    end
  end
end

-- Draws the attack a piece of garbage was earned with, a chain's garbage having one for each link.
---@param sender ClientStack
---@param receiver ClientStack
---@param garbage Garbage
---@param telegraphIndex integer
function Telegraph:renderAttacksOfGarbage(sender, receiver, garbage, telegraphIndex)
  if garbage.isChain and garbage.links then
    for frameEarned, location in pairs(garbage.links) do
      self:renderAttack(sender, receiver, frameEarned, telegraphIndex, location.rowEarned, location.colEarned)
    end
  else
    self:renderAttack(sender, receiver, garbage.frameEarned, telegraphIndex, garbage.rowEarned, garbage.colEarned)
  end
end

function Telegraph:renderStageGarbageIcon(sender, receiver, garbage, telegraphIndex)
  local character = sender.character
  local image
  if garbage.isChain then
    if config.renderAttacks then
      if garbage.links then
        local displayHeight = 0
        for _, frameEarned in ipairs(garbage.linkTimes) do
          if self:attackFrame(sender, frameEarned) > self:attackAnimationEndFrame() then
            displayHeight = displayHeight + 1
          end
        end
        if displayHeight == 0 then
          return
        else
          -- 14 is the maximum we have default data for
          displayHeight = math.min(displayHeight, 14)
          image = character.telegraph_garbage_images[displayHeight][6]
        end
      else
        if self:attackFrame(sender, garbage.frameEarned) < self:attackAnimationEndFrame() then
          return
        end
        -- 14 is the maximum we have default data for
        image = character.telegraph_garbage_images[math.min(garbage.height, 14)][6]
      end
    else
      -- 14 is the maximum we have default data for
      image = character.telegraph_garbage_images[math.min(garbage.height, 14)][6]
    end
  else
    if config.renderAttacks then
      if self:attackFrame(sender, garbage.frameEarned) < self:attackAnimationEndFrame() then
        return
      end
    end
    if garbage.isMetal then
      image = character.telegraph_garbage_images["metal"]
    else
      image = character.telegraph_garbage_images[1][garbage.width]
    end
  end

  local x, y, width, height = self:getIconArea(receiver, telegraphIndex)
  GraphicsUtil.draw(image, x, y, 0, width / image:getWidth(), height / image:getHeight())
end

-- Draws the garbage of the first attacks on the stack's telegraph
---@param receiver ClientStack
---@param attacks TelegraphAttack[] on the receiver
---@param iconCount integer how many attacks at most have an icon
function Telegraph:renderGarbageIcons(receiver, attacks, iconCount)
  if config.renderTelegraph then
    for i = 1, math.min(#attacks, iconCount) do
      self:renderStageGarbageIcon(attacks[i].sender, receiver, attacks[i].garbage, i - 1)
    end
  end
end

return Telegraph
