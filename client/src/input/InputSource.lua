local class = require("common.lib.class")
local inputManager = require("client.src.inputManager")
local UIKeyPress = require("client.src.input.UIKeyPress")

-- An InputSource is whoever navigates the UI: it owns one focus chain through the UI tree and supplies the presses that drive it.
-- Every local player owns one for their lifetime; InputSource.anyPlayer drives the UI no single player owns (menus, pause, lobby).
--
-- It is the only place the UI reads keys, and it reads them as the presses of UIKeyPress: a player's source reads the
-- player's own device, the any-player source every device, claimed by a player or not. The any-player source also reads
-- the fallback keys of the keyboard, each only while no input configuration binds the key.
--
-- What still reads keys itself, because it is about the keys and not about a press: typing in a text field, taking the
-- key to bind in the input configuration, the keyboard shortcuts, the holds that claim a device, and the match.
---@class InputSource
---@field player Player? the player this source belongs to; nil only for InputSource.anyPlayer
---@overload fun(player: Player?): InputSource
local InputSource = class(
---@param self InputSource
---@param player Player?
function(self, player)
  self.player = player
end)

InputSource.TYPE = "InputSource"

---The device a player's source reads
---@return InputConfiguration
function InputSource:getDevice()
  local player = assert(self.player, "the any-player source reads every device")
  local inputConfiguration = player.inputConfiguration
  if not inputConfiguration then
    error("InputSource of player " .. tostring(player.name) .. " has no claimed device")
  end
  return inputConfiguration
end

---@return boolean # false only for the source of a player who has claimed no device, which has no press to read
function InputSource:shouldDispatchInputs()
  local player = self.player
  return player == nil or player.inputConfiguration ~= nil
end

---Reads the keys of a press
---@param press UIKeyPress
---@return boolean startedThisFrame
---@return number? secondsHeld by its longest held key, nil while none of its keys is held
function InputSource:readPress(press)
  if type(press) ~= "table" or not press.keyName then
    error("not a UIKeyPress: " .. tostring(press))
  end
  local keyName = press.keyName
  if self.player then
    local device = self:getDevice()
    return device.isDown[keyName] ~= nil and device.isDown[keyName] ~= false, device.isPressed[keyName]
  end

  local everyDevice = inputManager.everyDevice
  local startedThisFrame = everyDevice.isDown[keyName] ~= nil
  local secondsHeld = everyDevice.isPressed[keyName]
  local fallbackKeys = press.fallbackKeys
  if fallbackKeys then
    local keys = inputManager.mappedKeys
    for i = 1, #fallbackKeys do
      local key = fallbackKeys[i]
      if not inputManager:isBoundInAnyConfiguration(key) then
        startedThisFrame = startedThisFrame or keys.isDown[key] ~= nil
        local seconds = keys.isPressed[key]
        if seconds and (not secondsHeld or seconds > secondsHeld) then
          secondsHeld = seconds
        end
      end
    end
  end
  return startedThisFrame, secondsHeld
end

---Returns true on the frame the press starts, and not again however long it is held
---@param press UIKeyPress
---@return boolean
function InputSource:isPressed(press)
  return (self:readPress(press))
end

---Returns true on the frame the press starts and again at the key repeat rate while it is held
---@param press UIKeyPress
---@param delay number? seconds held before the first repeat, the standard key delay by default
---@param repeatPeriod number? seconds between repeats, the standard repeat period by default
---@return boolean
function InputSource:isPressedOrRepeating(press, delay, repeatPeriod)
  local startedThisFrame, secondsHeld = self:readPress(press)
  if secondsHeld then
    return inputManager.heldKeyRepeats(secondsHeld, delay, repeatPeriod)
  end
  return startedThisFrame
end

---Returns true while the press is held, from the frame after it started
---@param press UIKeyPress
---@return boolean
function InputSource:isHeld(press)
  local _, secondsHeld = self:readPress(press)
  return secondsHeld ~= nil
end

---The keys read for any key: the player's device, or for the any-player source every key not ignored until released
---@param inputSource InputSource
---@return {isDown: table, isPressed: table}
local function getAnyKeys(inputSource)
  return inputSource.player and inputSource:getDevice() or inputManager.mappedKeys
end

---Returns true on the frame any key starts: any key of the player's device, or for the any-player source any key of any
---device but the modifier keys, for screens that go on at any key
---@return boolean
function InputSource:isAnyPressed()
  for key in pairs(getAnyKeys(self).isDown) do
    if not UIKeyPress.MODIFIER_KEYS[key] then
      return true
    end
  end
  return false
end

---Returns the seconds the longest held of the keys or buttons has been held, leaving out the modifier keys and any held
---for longer than startedWithinSeconds
---@param isPressed table<any, number> seconds held by key or button
---@param startedWithinSeconds number
---@return number # 0 while none is held
function InputSource.longestHeldSeconds(isPressed, startedWithinSeconds)
  local longestHold = 0
  for key, secondsHeld in pairs(isPressed) do
    if not UIKeyPress.MODIFIER_KEYS[key] and secondsHeld <= startedWithinSeconds and secondsHeld > longestHold then
      longestHold = secondsHeld
    end
  end
  return longestHold
end

---Returns the seconds the longest held key has been held, for drawing how far a hold has come, of the keys isAnyPressed
---reads
---@param startedWithinSeconds number
---@return number # 0 while no key is held
function InputSource:longestHeldKeysSeconds(startedWithinSeconds)
  return InputSource.longestHeldSeconds(getAnyKeys(self).isPressed, startedWithinSeconds)
end

InputSource.anyPlayer = InputSource()

return InputSource
