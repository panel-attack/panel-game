local logger = require("common.lib.logger")
local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")
local HintBar = require("client.src.ui.HintBar")
local DirectTransition = require("client.src.scenes.Transitions.DirectTransition")
local inputManager = require("client.src.inputManager")
local SoundController = require("client.src.music.SoundController")
local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")

local NO_ACTIONS = {}
local NO_SCENES = {}
local HINT_BAR_FLOATING = Layout.floatAt("leftBottom")

-- The stack of scenes, an element of the game's ui tree. Its children are the ui roots it draws right now, so the scene
-- on screen is laid out and touched as part of that one tree, and the hint bar drawn over it; see attachDrawableRoots.
---@class NavigationStack : UiElement
---@field scenes Scene[]
---@field hintBar HintBar along the screen's bottom over the scene on top, naming what it offers
---@field transition Transition? the transition running; a change without a named one runs a DirectTransition, ended in the call
---@field callback function? run once the transition ends
---@field scenesToEnter Scene[] the scenes the transition put on, entered once it ends
---@field isTopSceneNewThisUpdate boolean whether the scene on top was shown since the last update began; a key event that
--- changes scenes comes before the update, and the press it was already acted on
local NavigationStack = class(
  function(self)
    self.scenes = {}
    self.transition = nil
    self.callback = nil
    self.scenesToEnter = NO_SCENES
    self.isTopSceneNewThisUpdate = false
    self:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.GROW})
    self.hintBar = HintBar({inputManager = inputManager, layoutRules = {floating = HINT_BAR_FLOATING}})
    self:addChild(self.hintBar)
  end,
  UIElement
)

-- Shows the scene now on top, with its path, through the transition: from when it ends, which for a change without a named
-- transition is in this call, so the next press already reaches the scene
---@param oldScene Scene? the scene shown until now
---@param transition Transition? DirectTransition when none is given
---@param callback function? called once the scene on top is shown
---@param scenesToEnter Scene[]? the scenes the change put on, entered once the scene on top is shown
function NavigationStack:startTransitionToTopScene(oldScene, transition, callback, scenesToEnter)
  self:endCutTransition()
  local topScene = self.scenes[#self.scenes]
  topScene:showPath(self:getPath(topScene))
  transition = transition or DirectTransition()
  transition.oldScene = oldScene
  transition.newScene = topScene
  self.transition = transition
  self.callback = callback
  self.scenesToEnter = scenesToEnter or NO_SCENES
  self:endTransitionIfDone()
  if self.transition then
    self.hintBar:setActions(NO_ACTIONS)
    self:attachDrawableRoots()
  end
end

-- Once the running transition is done, makes the scene on top the active one, taking the old scene's ui off the screen
function NavigationStack:endTransitionIfDone()
  local transition = self.transition
  if transition and transition.progress >= 1 then
    -- a popped scene is in neither the stack nor a transition once this one ends
    local oldScene = transition.oldScene
    if oldScene then
      oldScene.uiRoot:setVisibility(false)
    end
    local callback, scenesToEnter = self.callback, self.scenesToEnter
    self.callback = nil
    self.scenesToEnter = NO_SCENES
    self:finishShowingTopScene(callback, scenesToEnter)
  end
end

-- Ends the running transition that a scene change cuts short, doing what it was to do once it ended: runs its callback and
-- enters the scenes it put on that are still on the stack
function NavigationStack:endCutTransition()
  local callback, scenesToEnter = self.callback, self.scenesToEnter
  self.transition = nil
  self.callback = nil
  self.scenesToEnter = NO_SCENES
  if callback then
    callback()
  end
  for _, scene in ipairs(scenesToEnter) do
    if tableUtils.indexOf(self.scenes, scene) then
      scene:onEnter()
    end
  end
end

-- Makes the scene on top the active one: attaches its ui, plays its music, runs the callback, refreshes it and enters the
-- scenes the change put on, the lowest first
---@param callback function?
---@param scenesToEnter Scene[]?
function NavigationStack:finishShowingTopScene(callback, scenesToEnter)
  self.transition = nil
  self.isTopSceneNewThisUpdate = true
  self:attachDrawableRoots()
  self:showHintsOfActiveScene()
  self:applyMusic()
  if callback then
    callback()
  end
  self.scenes[#self.scenes]:refresh()
  for _, scene in ipairs(scenesToEnter or NO_SCENES) do
    scene:onEnter()
  end
end

-- Returns the music the scene on top of the scenes plays: its own, or when it inherits, that of the nearest scene below it naming
-- its own; nil when that scene plays none or no scene names any
---@param scenes Scene[]
---@return MusicLabel[]?
local function findMusic(scenes)
  for i = #scenes, 1, -1 do
    local music = scenes[i].music
    if type(music) == "table" then
      return music
    elseif music == "none" then
      return nil
    end
  end
  return nil
end

-- Returns the theme's track for the first of the labels it has one for, while menu music is on
---@param music MusicLabel[]?
---@return Music?
local function findThemeTrack(music)
  if music and config.enableMenuMusic then
    for _, label in ipairs(music) do
      if GAME.theme.musics[label] then
        return GAME.theme.musics[label]
      end
    end
  end
end

-- Plays the music of the scene on top, going on with its track if that already plays; a scene playing a track of its own keeps
-- it
function NavigationStack:applyMusic()
  local topScene = self.scenes[#self.scenes]
  if topScene and topScene:isPlayingOwnTrack() then
    return
  end
  local track = findThemeTrack(findMusic(self.scenes))
  if track then
    SoundController:playMusic(track)
  else
    SoundController:stopMusic()
  end
end

-- Names on the hint bar what the scene on top offers, keeping the room on the right it asks for
function NavigationStack:showHintsOfActiveScene()
  local scene = self.scenes[#self.scenes]
  self.hintBar:setRoomOnRight(scene.hintRoomOnRight)
  self.hintBar:setActions(scene:getHintActions())
end

-- Returns whether the hint bar is drawn: not while a scene in front of the stack has a focus, whose hints are then shown
---@return boolean
function NavigationStack:isShowingHints()
  local focusRoot = self:getRoot():findFocusRoot()
  return focusRoot == nil or focusRoot.parent == self
end

-- Names the scene's hints again when the scene telling they changed is the active one
---@param stack NavigationStack
---@param scene Scene
local function onHintsChanged(stack, scene)
  if not stack.transition and scene == stack:getActiveScene() then
    stack:showHintsOfActiveScene()
  end
end

-- Puts the scene on top of the stack, without showing it yet, following what it tells of its hints
---@param scene Scene
function NavigationStack:addScene(scene)
  self.scenes[#self.scenes + 1] = scene
  scene.navigationStack = self
  scene:connectSignal("hintsChanged", self, onHintsChanged)
end

-- Takes the scenes above the index off the stack, top first, and leaves each
---@param index integer the index of the last scene that stays
function NavigationStack:removeScenesAbove(index)
  for i = #self.scenes, index + 1, -1 do
    local scene = self.scenes[i]
    self.scenes[i] = nil
    scene:disconnectSignal("hintsChanged", self)
    scene:onLeave()
  end
end

-- Puts the scene on top of the stack, with the transition if one is given, and enters it once it is shown
---@param newScene Scene
---@param transition Transition?
function NavigationStack:push(newScene, transition)
  local activeScene = self.scenes[#self.scenes]
  logger.debug("Pushing scene " .. newScene.name .. " on top of stack")
  self:addScene(newScene)
  self:startTransitionToTopScene(activeScene, transition, nil, {newScene})
end

-- Puts the scenes on top of the stack in their order, as a link deep into a menu opens each menu on the way, showing only the
-- last, with the transition if one is given; each is entered, the lowest first
---@param newScenes Scene[]
---@param transition Transition?
function NavigationStack:pushAll(newScenes, transition)
  local activeScene = self.scenes[#self.scenes]
  for _, newScene in ipairs(newScenes) do
    logger.debug("Pushing scene " .. newScene.name .. " on top of stack")
    self:addScene(newScene)
  end
  self:startTransitionToTopScene(activeScene, transition, nil, newScenes)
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
---@param sceneClass ClassTable a Scene class
---@param transition Transition?
---@param callback function?
function NavigationStack:popToLowest(sceneClass, transition, callback)
  for i, scene in ipairs(self.scenes) do
    if getmetatable(scene) == sceneClass then
      self:popToIndex(i, transition, callback)
      return
    end
  end
  self:popToTop(transition, callback)
end

-- Goes back to the scene at the index, taking every scene above it off, with the transition if one is given; the callback runs
-- once it is shown
---@param index integer
---@param transition Transition?
---@param callback function?
function NavigationStack:popToIndex(index, transition, callback)
  local activeScene = self.scenes[#self.scenes]
  logger.debug("Popping scene " .. activeScene.name .. ", down to " .. self.scenes[index].name)
  self:removeScenesAbove(index)
  self:startTransitionToTopScene(activeScene, transition, callback)
end

-- Returns where the scene is on the stack, counted from the bottom, asserting it is on it
---@param scene Scene
---@return integer
function NavigationStack:findScene(scene)
  local index = tableUtils.indexOf(self.scenes, scene)
  assert(index, (scene.name or "a scene") .. " is not on the navigation stack")
  return index
end

-- Goes back to the scene itself, whatever the scenes above it are named, as to the menu a mode was opened from; the callback
-- runs once it is shown
---@param scene Scene a scene on the stack
---@param transition Transition?
---@param callback function?
function NavigationStack:popTo(scene, transition, callback)
  self:popToIndex(self:findScene(scene), transition, callback)
end

-- Goes back to the scene below the scene, taking it off along with every scene above it, as leaving a scene with menus of its
-- own leaves those; the callback runs once the scene below is shown
---@param scene Scene a scene on the stack, not its bottom one
---@param transition Transition?
---@param callback function?
function NavigationStack:popFrom(scene, transition, callback)
  local index = self:findScene(scene)
  assert(index > 1, "the bottom scene stays on the navigation stack")
  self:popToIndex(index - 1, transition, callback)
end

-- Puts the new scene in place of the scene and every scene above it, with the transition if one is given, and enters it; the
-- callback runs once it is shown
---@param scene Scene a scene on the stack
---@param newScene Scene
---@param transition Transition?
---@param callback function?
function NavigationStack:replaceFrom(scene, newScene, transition, callback)
  local index = self:findScene(scene)
  local activeScene = self.scenes[#self.scenes]
  logger.debug("Replacing scene " .. scene.name .. " and the scenes above it with scene " .. newScene.name)
  self:removeScenesAbove(index - 1)
  self:addScene(newScene)
  self:startTransitionToTopScene(activeScene, transition, callback, {newScene})
end

-- Puts the new scene in place of the one on top, with the transition if one is given, and enters it; the callback runs once it
-- is shown
---@param newScene Scene
---@param transition Transition?
---@param callback function?
function NavigationStack:replace(newScene, transition, callback)
  local activeScene = self.scenes[#self.scenes]

  if activeScene then
    logger.debug("Replacing scene " .. activeScene.name .. " with scene " .. newScene.name)
    self:removeScenesAbove(#self.scenes - 1)
    self:addScene(newScene)
    self:startTransitionToTopScene(activeScene, transition, callback, {newScene})
  else
    self:push(newScene, transition)
  end
end

-- Returns the titles of the scenes below the scene, outermost first, as the top bar names them: a scene without a title is left
-- out, as is one whose title the scene above it names too, as a day's date names its month. Empty for a scene not on the stack.
---@param scene Scene
---@return string[]
function NavigationStack:getPath(scene)
  local path = {}
  local index = tableUtils.indexOf(self.scenes, scene)
  for i = 1, (index or 1) - 1 do
    local title = not self.scenes[i + 1].namesSceneBelow and self.scenes[i]:getTitle()
    if title then
      path[#path + 1] = title
    end
  end
  return path
end

-- Returns the scene on top, which during a transition is the scene the stack is changing to
---@return Scene
function NavigationStack:getActiveScene()
  return self.scenes[#self.scenes]
end

-- Returns whether the scene on top is of the class itself, not a subclass of it, during a transition too
---@param sceneClass ClassTable a Scene class
---@return boolean
function NavigationStack:isTopScene(sceneClass)
  return getmetatable(self.scenes[#self.scenes]) == sceneClass
end

-- Returns whether a scene on the stack is of the class itself, not a subclass of it
---@param sceneClass ClassTable a Scene class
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
  local transition = self.transition
  if transition then
    return transition:getDrawnScene()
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
  local transition = self.transition
  if transition then
    showIfDrawn(transition.oldScene, drawnScene)
    showIfDrawn(transition.newScene, drawnScene)
  end
end

-- Makes the stack's children the ui roots it can draw: the running transition's and those of its two scenes, or else the
-- root of the scene on top, and the hint bar over them, and shows the one drawn right now. A scene under the top is in no
-- tree, so it is not laid out until it is shown again. Nothing under the stack is touched while a transition runs.
function NavigationStack:attachDrawableRoots()
  local roots = {}
  local transition = self.transition
  if transition then
    local oldScene = transition.oldScene
    if oldScene then
      roots[#roots + 1] = oldScene.uiRoot
    end
    roots[#roots + 1] = transition.newScene.uiRoot
    roots[#roots + 1] = transition.uiRoot
  elseif #self.scenes > 0 then
    roots[1] = self.scenes[#self.scenes].uiRoot
  end
  roots[#roots + 1] = self.hintBar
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
  local transition = self.transition
  if transition then
    transition:update(dt)
    self:endTransitionIfDone()
    if transition then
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
    if not self.transition and self:getActiveScene() == scene then
      scene:update(dt)
    end
  end
  self.isTopSceneNewThisUpdate = false
end

-- Draws nothing here: the scene or transition draws its own ui root, and the hint bar is drawn over it, in
-- NavigationStack:drawSelf
function NavigationStack:drawChildren()
end

function NavigationStack:drawSelf()
  local transition = self.transition
  if transition then
    transition:draw()
  else
    if #self.scenes == 0 then
      error("There better be an active scene. We bricked.")
    end
    self.scenes[#self.scenes]:draw()
  end
  if self:isShowingHints() then
    self.hintBar:draw()
  end
end

return NavigationStack