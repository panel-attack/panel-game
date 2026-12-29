local class = require("common.lib.class")
local Transition = require("client.src.scenes.Transitions.Transition")
local Layout = require("client.src.ui.Layout")
local Label = require("client.src.ui.Label")
local InputSource = require("client.src.input.InputSource")

---@class MessageTransition : Transition
---@field message string the text shown, or its localization key when it is translated
---@field label Label shows the message
---@overload fun(startTime: number, duration: number, message: string, translate: boolean?): table
local MessageTransition = class(
function(transition, startTime, duration, message, translate)
  if translate == nil then
    translate = true
  end
  transition.message = message
  transition.label = Label.createBody({text = message, translate = translate, wraps = true, textAlign = "center",
                                       layoutRules = {sizing = {horizontal = Layout.GROW}}})
  transition.uiRoot:setLayoutRule("childAlignment", Layout.CENTER)
  transition.uiRoot:addChild(transition.label)
  transition.uiRoot.isFocusRoot = true
  transition.uiRoot:focusChild(transition.label, InputSource.anyPlayer)
  -- a select or a back skips the rest of the message
  transition.uiRoot.activate = function()
    transition.progress = 1
  end
  transition.uiRoot.back = transition.uiRoot.activate
end, Transition)

function MessageTransition:updateScenes(dt)
  if self.progress > 0.2 then
    self.uiRoot:dispatchPresses(InputSource.anyPlayer, dt)
  end
end

function MessageTransition:draw()
  self.uiRoot:draw()
end

return MessageTransition
