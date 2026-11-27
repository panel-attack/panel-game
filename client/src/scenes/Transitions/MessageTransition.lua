local class = require("common.lib.class")
local Transition = require("client.src.scenes.Transitions.Transition")
local Layout = require("client.src.ui.Layout")
local Label = require("client.src.ui.Label")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")

---@class MessageTransition : Transition
---@overload fun(startTime: number, duration: number, message: string, translate: boolean?): table
local MessageTransition = class(
function(transition, startTime, duration, message, translate)
  if translate == nil then
    translate = true
  end
  transition.message = message
  transition.label = Label({text = message, translate = translate})
  -- the message is centered on the screen
  transition.uiRoot:setLayoutRule("childAlignment", Layout.CENTER)
  transition.uiRoot:addChild(transition.label)
end, Transition)

function MessageTransition:updateScenes(dt)
  if self.progress > 0.2 then
    -- give an avenue for early skip
    if InputSource.anyPlayer:isPressed(UIKeyPress.SELECT) or InputSource.anyPlayer:isPressed(UIKeyPress.BACK) then
      self.progress = 1
    end
  end
end

function MessageTransition:draw()
  self.uiRoot:draw()
end

return MessageTransition
