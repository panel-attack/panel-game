local class = require("common.lib.class")
local UiElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")

-- A transition, or more specifically a scene transition represents an object that handles going from one scene to the next
-- For the duration of handover, the transition is responsible for handling both update and draw calls on the scenes
-- (the general rule of thumb however is that you never want to update the old scene once the transition started, only the draw)
-- Both scenes keep their animations running though, as both are drawn
---@class Transition
---@field startTime number
---@field duration number
---@field timePassed number
---@field progress number
---@field oldScene Scene? the scene shown until now, set by the navigation stack
---@field newScene Scene the scene to show, set by the navigation stack
---@field uiRoot UiElement
local Transition = class(function(transition, startTime, duration)
  transition.startTime = startTime
  transition.timePassed = 0
  transition.duration = duration
  transition.progress = 0
  -- a child of the navigation stack while the transition runs, floating over the roots of its two scenes
  transition.uiRoot = UiElement({
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, floating = Layout.floatAt("leftTop")}
  })

end)

function Transition:update(dt)
  self.timePassed = self.timePassed + dt
  self.progress = self.timePassed / self.duration
  local oldScene = self.oldScene
  if oldScene then
    oldScene:updateAnimations(dt)
  end
  self.newScene:updateAnimations(dt)
  self:updateScenes(dt)
end

function Transition:updateScenes(dt)
end

function Transition:draw()
  error("A transition must implement a draw function")
end

-- Returns the scene the transition draws right now, if it draws one
---@return Scene?
function Transition:getDrawnScene()
  return nil
end

return Transition