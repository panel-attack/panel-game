local logger = require("common.lib.logger")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local DirectTransition = require("client.src.scenes.Transitions.DirectTransition")
local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")

-- The stack of scenes, an element of the game's ui tree. Its children are the ui roots it draws right now, so the scene
-- on screen is laid out and touched as part of that one tree; see attachDrawableRoots.
---@class NavigationStack : UiElement
---@field scenes Scene[]
---@field transition Transition? the transition running; a change without a named one runs a DirectTransition, ended in the call
---@field callback function?
---@field isTopSceneNewThisUpdate boolean whether the scene on top was shown since the last update began; a key event that
--- changes scenes comes before the update, and the press it was already acted on
local NavigationStack = class(
  function(self)
    self.scenes = {}
    self.transition = nil
    self.callback = nil
    self.isTopSceneNewThisUpdate = false
    self:setLayoutRule("sizing", Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT))
  end,
  UIElement
)

-- Shows the scene now on top through the transition: from when it ends, which for a change without a named transition is in
-- this call, so the next press already reaches the scene
---@param oldScene Scene? the scene shown until now
---@param transition Transition? DirectTransition when none is given
---@param callback function? called once the scene on top is shown
function NavigationStack:startTransitionToTopScene(oldScene, transition, callback)
  self:runCallbackOfCutTransition()
  transition = transition or DirectTransition()
  transition.oldScene = oldScene
  transition.newScene = self.scenes[#self.scenes]
  self.transition = transition
  self.callback = callback
  self:endTransitionIfDone()
  if self.transition then
    self:attachDrawableRoots()
  end
end

-- Once the running transition is done, makes the scene on top the active one, taking the old scene's ui off the screen
function NavigationStack:endTransitionIfDone()
  local transition = self.transition
  if transition and transition.progress >= 1 then
    -- a popped scene is in neither the stack nor a transition once this one ends
    if transition.oldScene then
      transition.oldScene.uiRoot:setVisibility(false)
    end
    local callback = self.callback
    self.callback = nil
    self:finishShowingTopScene(callback)
  end
end

-- Ends the running transition that a scene change cuts short, running its callback so what it was to do once it ended is done
function NavigationStack:runCallbackOfCutTransition()
  local callback = self.callback
  self.transition = nil
  self.callback = nil
  if callback then
    callback()
  end
end

-- Makes the scene on top the active one: attaches its ui, plays its music, runs the callback and refreshes it
---@param callback function?
function NavigationStack:finishShowingTopScene(callback)
  self.transition = nil
  self.isTopSceneNewThisUpdate = true
  self:attachDrawableRoots()
  self.scenes[#self.scenes]:applyMusic()
  if callback then
    callback()
  end
  self.scenes[#self.scenes]:refresh()
end

-- Takes the scenes above the index off the stack, top first, and leaves each
---@param index integer the index of the last scene that stays
function NavigationStack:removeScenesAbove(index)
  for i = #self.scenes, index + 1, -1 do
    local scene = self.scenes[i]
    self.scenes[i] = nil
    scene:onLeave()
  end
end

-- Puts the scene on top of the stack, with the transition if one is given
---@param newScene Scene
---@param transition Transition?
function NavigationStack:push(newScene, transition)
  local activeScene = self.scenes[#self.scenes]
  logger.debug("Pushing scene " .. newScene.name .. " on top of stack")
  self.scenes[#self.scenes + 1] = newScene
  self:startTransitionToTopScene(activeScene, transition)
end

-- Goes back to the previous scene, with the transition if one is given; the callback runs once it is shown
---@param transition Transition?
---@param callback function?
function NavigationStack:pop(transition, callback)
  if #self.scenes > 1 then
    local activeScene = self.scenes[#self.scenes]
    logger.debug("Popping scene " .. activeScene.name .. ", new active scene is " .. self.scenes[#self.scenes - 1].name)
    self:removeScenesAbove(#self.scenes - 1)
    self:startTransitionToTopScene(activeScene, transition, callback)
  end
end

-- Goes back to the bottom scene, usually the main menu, with the transition if one is given; the callback runs once it is
-- shown
---@param transition Transition?
---@param callback function?
function NavigationStack:popToTop(transition, callback)
  if #self.scenes > 1 or transition then
    local activeScene = self.scenes[#self.scenes]
    logger.debug("Popping from scene " .. activeScene.name .. " to top scene " .. self.scenes[1].name)
    self:removeScenesAbove(1)
    self:startTransitionToTopScene(activeScene, transition, callback)
  end
end

-- Goes back to the lowest scene of the class itself, not a subclass of it, or to the bottom scene if none is of it, with the
-- transition if one is given; the callback runs once it is shown
---@param sceneClass table a Scene class
---@param transition Transition?
---@param callback function?
function NavigationStack:popToLowest(sceneClass, transition, callback)
  local targetIndex
  for i, scene in ipairs(self.scenes) do
    if getmetatable(scene) == sceneClass then
      targetIndex = i
      break
    end
  end

  if not targetIndex then
    self:popToTop(transition, callback)
  else
    local activeScene = self.scenes[#self.scenes]
    logger.debug("Popping scene " .. activeScene.name .. ", down to " .. self.scenes[targetIndex].name)
    self:removeScenesAbove(targetIndex)
    self:startTransitionToTopScene(activeScene, transition, callback)
  end
end

-- Puts the new scene in place of the one on top, with the transition if one is given; the callback runs once it is shown
---@param newScene Scene
---@param transition Transition?
---@param callback function?
function NavigationStack:replace(newScene, transition, callback)
  local activeScene = self.scenes[#self.scenes]

  if activeScene then
    logger.debug("Replacing scene " .. activeScene.name .. " with scene " .. newScene.name)
    self:removeScenesAbove(#self.scenes - 1)
    self.scenes[#self.scenes + 1] = newScene
    self:startTransitionToTopScene(activeScene, transition, callback)
  else
    self:push(newScene, transition)
  end
end

function NavigationStack:getActiveScene()
  if self.transition then
    return nil
  else
    return self.scenes[#self.scenes]
  end
end

-- Returns whether the scene on top is of the class itself, not a subclass of it, during a transition too
---@param sceneClass table a Scene class
---@return boolean
function NavigationStack:isTopScene(sceneClass)
  return getmetatable(self.scenes[#self.scenes]) == sceneClass
end

-- Returns whether a scene on the stack is of the class itself, not a subclass of it
---@param sceneClass table a Scene class
---@return boolean
function NavigationStack:containsScene(sceneClass)
  for _, scene in ipairs(self.scenes) do
    if getmetatable(scene) == sceneClass then
      return true
    end
  end
  return false
end

-- Returns the scene drawn right now: the one the running transition draws, or else the scene on top
---@return Scene?
function NavigationStack:getDrawnScene()
  if self.transition then
    return self.transition:getDrawnScene()
  else
    return self.scenes[#self.scenes]
  end
end

---@param scene Scene?
---@param drawnScene Scene?
local function showIfDrawn(scene, drawnScene)
  if scene then
    scene.uiRoot:setVisibility(scene == drawnScene)
  end
end

-- Shows the ui tree of the scene drawn right now and hides those of the other scenes on the stack or in the transition,
-- so that UIElement:isOnScreen tells whether an element is drawn
function NavigationStack:showOnlyDrawnScene()
  local drawnScene = self:getDrawnScene()
  for _, scene in ipairs(self.scenes) do
    showIfDrawn(scene, drawnScene)
  end
  if self.transition then
    showIfDrawn(self.transition.oldScene, drawnScene)
    showIfDrawn(self.transition.newScene, drawnScene)
  end
end

-- Makes the stack's children the ui roots it can draw: the running transition's and those of its two scenes, or else the
-- root of the scene on top, and shows the one drawn right now. A scene under the top is in no tree, so it is not laid
-- out until it is shown again. Nothing under the stack is touched while a transition runs.
function NavigationStack:attachDrawableRoots()
  local roots = {}
  local transition = self.transition
  if transition then
    roots[#roots + 1] = transition.oldScene and transition.oldScene.uiRoot
    roots[#roots + 1] = transition.newScene and transition.newScene.uiRoot
    roots[#roots + 1] = transition.uiRoot
  elseif #self.scenes > 0 then
    roots[1] = self.scenes[#self.scenes].uiRoot
  end
  for i = #self.children, 1, -1 do
    if not tableUtils.indexOf(roots, self.children[i]) then
      self.children[i]:detach()
    end
  end
  for _, root in ipairs(roots) do
    if root.parent ~= self then
      self:addChild(root)
    end
  end
  self.isEnabled = transition == nil
  self:showOnlyDrawnScene()
end

-- Runs the transition, or the logic of the scene on top. A scene's update never updates its ui: the stack's children are the
-- roots that are shown, which the stack's update updates once each after this. A scene shown before this update began gets
-- its presses from the next one.
function NavigationStack:updateSelf(dt)
  if self.transition then
    self.transition:update(dt)
    self:endTransitionIfDone()
    if self.transition then
      self:showOnlyDrawnScene()
    end
  else
    if #self.scenes == 0 then
      error("There better be an active scene. We bricked.")
    end
    local scene = self.scenes[#self.scenes]
    scene:updateAnimations(dt)
    if not self.isTopSceneNewThisUpdate then
      scene:dispatchPresses(dt)
    end
    -- a press can take the scene off the stack or show another over it, and only the active scene runs its logic
    if self:getActiveScene() == scene then
      scene:update(dt)
    end
  end
  self.isTopSceneNewThisUpdate = false
end

-- Draws nothing here: the scene or transition draws its own ui root, in NavigationStack:drawSelf
function NavigationStack:drawChildren()
end

function NavigationStack:drawSelf()
  if self.transition then
    self.transition:draw()
  else
    if #self.scenes == 0 then
      error("There better be an active scene. We bricked.")
    end
    self.scenes[#self.scenes]:draw()
  end
end

return NavigationStack