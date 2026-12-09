local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local consts = require("common.engine.consts")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local tableUtils = require("common.lib.tableUtils")
local SoundController = require("client.src.music.SoundController")
local DebugSettings = require("client.src.debug.DebugSettings")
local Animator = require("client.src.graphics.Animator")
local InputSource = require("client.src.input.InputSource")

---@alias sceneMusic ("none" | "main" | "title_screen" | "select_screen")

-- Base class for a container representing a single screen of PanelAttack.
-- Each scene is named after its file, ending in Scene, in a field <Scene>.name = "<Scene>" (for identification in errors and debugging)
-- Each scene must add its UiElements as children to its uiRoot property
---@class Scene
---@field uiRoot UiElement
---@field music sceneMusic
---@field fallbackMusic sceneMusic
---@field keepMusic boolean
---@field animator Animator runs everything the scene shows, the navigation stack updates it while the scene is the active one
---@field sceneAnimation SceneAnimation? the scene's animation file, played on the scene's animator
---@field acceptsDroppedReplay boolean whether a replay file dropped on the window opens while the scene is the active one
---@overload fun(sceneParams: table): Scene
local Scene = class(
---@param self Scene
  function (self, sceneParams)
    sceneParams = sceneParams or {}
    -- hidden until the navigation stack draws the scene, so a scene loaded before it is pushed is not on screen.
    -- It floats, as the roots the navigation stack holds during a transition lie over each other.
    self.uiRoot = ui.UiElement({
      layoutRules = {sizing = Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT), floating = Layout.floatAt("leftTop")},
      isVisible = false
    })
    -- the root is the top of every focus chain of the scene, so the scene gets the presses none of its ui used
    self.uiRoot.isFocusRoot = true
    self.uiRoot.handlePress = function(uiRoot, inputSource, dt)
      return self:handlePress(inputSource, dt)
    end
    -- scenes may specify theme music to use that is played once they are switched to
    -- eligible labels:
    -- main
    -- select_screen
    -- title_screen
    -- any other labels will be synonymous to nil/none
    self.music = "none"
    self.fallbackMusic = "none"
    -- if no music/fallbackMusic is specified,
    --  the scene can alternatively specify it wants to keep the music that is currently playing
    --  if kept at false, the music will always change at scene switch
    self.keepMusic = false
    self.animator = Animator()
  end
)

Scene.acceptsDroppedReplay = false

local sceneMusicLabels = { "title_screen", "main", "select_screen" }
-- tries to apply the passed music with respect to the current theme's available musics
local function applyMusic(music)
  if music and tableUtils.contains(sceneMusicLabels, music) then
    if GAME.theme.musics[music] and config.enableMenuMusic then
      SoundController:playMusic(GAME.theme.musics[music])
      return true
    end
  end
  return false
end

function Scene:applyMusic()
  if not applyMusic(self.music) then
    if not applyMusic(self.fallbackMusic) then
      if not self.keepMusic then
        SoundController:stopMusic()
      end
    end
  end
end

-- Advances the scene's animator, with its animation file playing on it, the navigation stack calls it while the scene is the active one
---@param dt number seconds since the last update
function Scene:updateAnimations(dt)
  if self.sceneAnimation then
    self.sceneAnimation:play(self.animator)
  end
  self.animator:update(dt)
end

-- The input sources that navigate the scene: the any-player source unless the scene is navigated by its players
local ANY_PLAYER = {InputSource.anyPlayer}

-- The sources whose presses the scene dispatches each frame
---@return InputSource[]
function Scene:getInputSources()
  return ANY_PLAYER
end

-- Gives what each of the scene's input sources pressed this frame to what it has focused in the scene's ui.
-- The navigation stack calls it once a frame while the scene is the active one, before the scene's update.
---@param dt number seconds since the last frame
function Scene:dispatchPresses(dt)
  for _, inputSource in ipairs(self:getInputSources()) do
    -- a press of an earlier source may have released this one's device
    if inputSource:shouldDispatchInputs() then
      self.uiRoot:dispatchPresses(inputSource, dt)
    end
  end
end

-- Uses a press nothing the input source has focused in the scene's ui used; scenes override it for the presses that are
-- the scene's own
---@param inputSource InputSource
---@param dt number seconds since the last frame
---@return boolean # true if the scene used a press
function Scene:handlePress(inputSource, dt)
  return false
end

-- abstract functions to be implemented per scene

-- Ran every frame while the scene is active. The scene's ui isn't updated here: the navigation stack updates it afterwards
function Scene:update(dt)
  self:updateSelf(dt)
end

-- Lays out the tree the scene's ui is in: the game's while the navigation stack shows the scene, else the scene's own
function Scene:layOut()
  self.uiRoot:getRoot():layOut()
end

-- Draws the scene, whose ui the layout of its tree placed first
function Scene:draw()
  assert(not self.uiRoot.layoutDirty, "a scene is drawn before its ui is laid out")
  self:drawSelf()
  self.uiRoot:draw()
end

function Scene:updateSelf(dt)
  -- Optional implementation in subclasses
end

function Scene:drawSelf()
  -- Optional implementation in subclasses
end

function Scene:refreshLocalization()
  self.uiRoot:refreshLocalization()
end

function Scene:drawCommunityMessage()
  if not DebugSettings.showStackDebugInfo() then
    GraphicsUtil.printf(join_community_msg or "", 0, (668 / 720) * GAME.globalCanvas:getHeight(), GAME.globalCanvas:getWidth(), "center")
  end
end

-- Returns whether the scene is drawn right now, rather than under another scene or replaced by a transition's message
---@return boolean
function Scene:isOnScreen()
  return self.uiRoot:isOnScreen()
end

-- The scene's menu sounds, played only while it is on screen
function Scene:playMoveSfx()
  self.uiRoot:playMoveSfx()
end

function Scene:playValidationSfx()
  self.uiRoot:playValidationSfx()
end

function Scene:playCancelSfx()
  self.uiRoot:playCancelSfx()
end

-- Goes back to the previous scene with the cancel sound
function Scene:pop()
  self:playCancelSfx()
  GAME.navigationStack:pop()
end

-- Called when the navigation stack takes the scene off, whichever way; the scene is never shown again
function Scene:onLeave()
end

-- if a scene displays information within UI elements it will often not directly bind to the fields
-- refresh should update all UI elements with potentially updatable information with their most recent values
-- refresh is customarily called whenever a scene becomes the active scene
function Scene:refresh()

end

return Scene