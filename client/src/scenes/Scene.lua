local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local DebugSettings = require("client.src.debug.DebugSettings")
local Animator = require("client.src.graphics.Animator")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local MenuBackground = require("client.src.graphics.MenuBackground")
local Signal = require("common.lib.signal")

---@alias MusicLabel ("main" | "title_screen" | "select_screen") a theme's menu track
---@alias SceneMusic (MusicLabel[] | "inherit" | "none")

-- Base class for a container representing a single screen of PanelAttack.
-- Each scene is named after its file, ending in Scene, in a field <Scene>.name = "<Scene>" (for identification in errors and debugging)
-- Each scene must add its UiElements as children to its uiRoot property
---@class Scene : Signal
---@field name string the scene's class name, for errors and logs
---@field match ClientMatch? the match of a scene that plays one
---@field uiRoot UiElement
---@field navigationStack NavigationStack the stack the scene is on, the game's own until it is put on one
---@field music SceneMusic what plays while the scene is the active one: the first of the labels the theme has a track for,
--- "inherit" for what the nearest scene below it that names its own plays, or "none"
---@field animator Animator runs everything the scene shows, the navigation stack updates it while the scene is the active one
---@field sceneAnimation SceneAnimation? the scene's animation file, played on the scene's animator
---@field showsMenuBackground boolean whether the main menu's background, which the menu scenes share, is behind everything else
---@field acceptsDroppedReplay boolean whether a replay file dropped on the window opens while the scene, or a menu scene it owns, is
--- the active one, by openDroppedReplay
---@field page MenuPage? the page of a scene that shows one, whose top bar the navigation stack names the scenes below on
---@field menuRows MenuRows? the rows of a scene that is a menu, the content of its page
---@field hintRoomOnRight number? how far the hints stay from the screen's right edge, clear of something the scene shows beside
--- them; the hint bar's own room when nil
---@field hasCompactHints boolean whether the hint bar is only as wide as its hints, over a scene that draws along the bottom
---@field hintCorner ("rightBottom"|"leftTop") the corner of the screen the hint bar is in
---@field showsSecrets boolean? true for a scene that shows what logs the player in, which a bug report then takes no screenshot of
---@overload fun(sceneParams: table): Scene
local Scene = class(
---@param self Scene
  function (self, sceneParams)
    sceneParams = sceneParams or {}
    -- hidden until the navigation stack draws the scene, so a scene loaded before it is pushed is not on screen.
    -- It floats, as the roots the navigation stack holds during a transition lie over each other.
    self.uiRoot = ui.UiElement({
      layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, floating = Layout.floatAt("leftTop")},
      isVisible = false
    })
    self.uiRoot.debugName = self.name
    -- the root is the top of every focus chain of the scene, so the scene gets the presses none of its ui used
    self.uiRoot.isFocusRoot = true
    self.uiRoot.handlePress = function(uiRoot, inputSource, dt)
      return self:handlePress(inputSource, dt)
    end
    self.navigationStack = GAME.navigationStack
    self.music = "none"
    self.animator = Animator()
    self.showsMenuBackground = false
    self.hasCompactHints = false
    self.hintCorner = "rightBottom"
    Signal.turnIntoEmitter(self)
    self:createSignal("hintsChanged")
  end
)

Scene.acceptsDroppedReplay = false
local NO_NAMES = {}
local NO_ACTIONS = {}
Scene.namesSceneBelow = false

-- Returns whether the scene plays a track of its own right now, such as a game's stage track, which goes on whatever its music
-- names
---@return boolean
function Scene:isPlayingOwnTrack()
  return false
end

-- Advances the scene's animator, with its animation file playing on it, and the menu background when the scene shows it. The
-- navigation stack calls it while the scene is the active one, and for both scenes of a transition.
---@param dt number seconds since the last update
function Scene:updateAnimations(dt)
  local sceneAnimation = self.sceneAnimation
  if sceneAnimation then
    sceneAnimation:play(self.animator)
  end
  self.animator:update(dt)
  if self.showsMenuBackground then
    MenuBackground.update(dt)
  end
end

-- Shows the main menu's background behind everything else in the scene, carrying on from the scene before it that showed it
function Scene:setMenuBackground()
  self.showsMenuBackground = true
end

-- Draws what is behind everything else in the scene: the menu background when the scene shows it
function Scene:drawBackground()
  if self.showsMenuBackground then
    MenuBackground.draw()
  end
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
-- the scene's own. A back does what the back arrow of the scene's page does.
---@param inputSource InputSource
---@param dt number seconds since the last frame
---@return boolean # true if the scene used a press
function Scene:handlePress(inputSource, dt)
  local page = self.page
  if page and page.isEnabled and inputSource:isPressed(UIKeyPress.BACK) then
    page:goBack()
    return true
  end
  return false
end

-- abstract functions to be implemented per scene

-- Ran every frame while the scene is active. The scene's ui isn't updated here: the navigation stack updates it afterwards
function Scene:update(dt)
  self:updateSelf(dt)
end

-- Lays out the tree the scene's ui is in, the game's while the navigation stack shows the scene. The scene's ui fills the
-- screen it is on, so it has to be on one.
function Scene:layOut()
  assert(self.uiRoot.parent, "a scene is laid out on a screen: the navigation stack's, or one a test puts it on")
  self.uiRoot:getRoot():layOut()
end

-- Draws the scene, whose ui the layout of its tree placed first. Drawn before that, it stops a debug build and draws nothing in
-- a player's build.
function Scene:draw()
  if self.uiRoot.layoutDirty then
    assert(not DEBUG_ENABLED, "a scene is drawn before its ui is laid out")
    return
  end
  self:drawBackground()
  self:drawSelf()
  self.uiRoot:draw()
end

function Scene:updateSelf(dt)
  -- Optional implementation in subclasses
end

function Scene:drawSelf()
  -- Optional implementation in subclasses
end

-- Writes the scene's texts again in the language now in use, its path too
function Scene:refreshLocalization()
  self.uiRoot:refreshLocalization()
  self:showPath(self.navigationStack:getPath(self))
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
  self.navigationStack:pop()
end

-- Called when the navigation stack puts the scene on, once the scene is shown
function Scene:onEnter()
end

-- Called when the navigation stack takes the scene off, whichever way; the scene is never shown again
function Scene:onLeave()
end

-- Returns the scene's name in the path of the scenes above it, translated; nil leaves it out of the path, as Home is
---@return string?
function Scene:getTitle()
  return nil
end

-- Returns the heading of the scene's top bar, translated: its title, unless the scene is named otherwise there; nil shows the
-- game's name
---@param namesBelow string[] the titles of the scenes below it, outermost first (NavigationStack:getPath)
---@return string?
function Scene:getHeading(namesBelow)
  return self:getTitle()
end

-- Returns whether a back leaves the scene, so its top bar shows a back arrow; a scene a first run shows, and Home, have no way
-- back
---@return boolean
function Scene:isOfferingBack()
  return true
end

-- Shows on the scene's page, if it has one, its heading under the crumb naming the scenes below it, with the back arrow where a
-- back leaves it; a scene with no way back names nothing below it. The navigation stack calls it whenever it shows the scene.
---@param namesBelow string[] the titles of the scenes below it, outermost first (NavigationStack:getPath)
function Scene:showPath(namesBelow)
  local page = self.page
  if page then
    local isOfferingBack = self:isOfferingBack()
    page:showPath(isOfferingBack and self:getCrumb(namesBelow) or NO_NAMES, self:getHeading(namesBelow), isOfferingBack)
  end
end

-- Puts the page in the scene's ui as the scene's page, tells of its hints changing as the scene's own and puts the scenes its
-- rows open on the scene's navigation stack
---@param page MenuPage
function Scene:showPage(page)
  self.page = page
  self.uiRoot:addChild(page)
  page.onHintsChanged = function()
    self:tellHintsChanged()
  end
  local menuRows = self.menuRows
  if menuRows then
    menuRows.onOpenScene = function(scene)
      self.navigationStack:push(scene)
    end
  end
end

-- Returns what the player can do on the scene, for the hint bar naming the buttons: what its page offers, or nothing
---@return HintAction[]
function Scene:getHintActions()
  local page = self.page
  return page and page:getHintActions() or NO_ACTIONS
end

-- Returns what tapping a hint does in a scene played by touch, nil while the hints name keys or buttons
---@return fun(action: HintAction)?
function Scene:getHintTapHandler()
  return nil
end

-- Tells that what the scene offers, or the room its hints keep on the right, may have changed (see hintsChanged)
function Scene:tellHintsChanged()
  self:emitSignal("hintsChanged", self)
end

-- Returns the scene whose rules the scene follows: itself, or for a menu scene the scene with the logic that opened it
---@return Scene
function Scene:getOwner()
  return self
end

-- Shows a replay dropped while the scene, or a menu scene it owns, is the active one; only for scenes with acceptsDroppedReplay
---@param replay ReplayV3
---@param fileName string
function Scene:openDroppedReplay(replay, fileName)
  error(self.name .. " doesn't take dropped replays")
end

-- Adds to a menu scene the scene owns what the scene shows over each of its menus, such as the main menu's version; nothing by
-- default
---@param ownedScene Scene
function Scene:addOverlaysTo(ownedScene)
end

-- Runs each frame a menu scene the scene owns is shown what the scene does each frame over its menus, such as Puzzles asking a
-- player without a device for one; nothing by default
---@param ownedScene Scene
---@param dt number
function Scene:updateOwnedScene(ownedScene, dt)
end

-- Returns the names the crumb of the scene's top bar shows over its heading, outermost first: the nearest of the scenes below it,
-- as many as a crumb names
---@param namesBelow string[] the titles of the scenes below it, outermost first (NavigationStack:getPath)
---@return string[]
function Scene:getCrumb(namesBelow)
  local crumb = {}
  for i = math.max(1, #namesBelow - ui.TopBar.MOST_CRUMB_NAMES + 1), #namesBelow do
    crumb[#crumb + 1] = namesBelow[i]
  end
  return crumb
end

-- if a scene displays information within UI elements it will often not directly bind to the fields
-- refresh should update all UI elements with potentially updatable information with their most recent values
-- refresh is customarily called whenever a scene becomes the active scene
function Scene:refresh()

end

return Scene