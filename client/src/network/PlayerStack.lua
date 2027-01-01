---@class PlayerStack
local PlayerStack = require("client.src.PlayerStack")
local KeyDataEncoding = require("common.data.KeyDataEncoding")

function PlayerStack.handle_input_taunt(self)
  if self.inputMethod ~= "touch" then
    local input = self.player.inputSource:getDevice()
    local sounds = self.character.sounds
    if input.isDown["TauntUp"] and self:can_taunt() and sounds.taunt_up then
      self:taunt("up", sounds.taunt_up)
    elseif input.isDown["TauntDown"] and self:can_taunt() and sounds.taunt_down then
      self:taunt("down", sounds.taunt_down)
    end
  end
end

-- Returns if the stack has inputs it hasn't played yet
---@return boolean
function PlayerStack:hasInputsToPlay()
  return #self.engine.confirmedInput > self.engine.clock
end

-- Takes what the local player presses right now, which may be a taunt too
---@return string input
function PlayerStack:readControls()
  self:handle_input_taunt()

  if self.inputMethod == "touch" then
    return self.touchInputDetector:encodedCharacterForCurrentTouchInput()
  end

  local input = self.player.inputSource:getDevice()
  return KeyDataEncoding.base64encode[
    ((input.isDown["Raise1"] or input.isDown["Raise2"] or input.isPressed["Raise1"] or input.isPressed["Raise2"]) and 32 or 0) +
    ((input.isDown["Swap1"] or input.isDown["Swap2"]) and 16 or 0) +
    ((input.isDown["Up"] or input.isPressed["Up"]) and 8 or 0) +
    ((input.isDown["Down"] or input.isPressed["Down"]) and 4 or 0) +
    ((input.isDown["Left"] or input.isPressed["Left"]) and 2 or 0) +
    ((input.isDown["Right"] or input.isPressed["Right"]) and 1 or 0) + 1
  ]
end