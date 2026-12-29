local NavigationStack = require("client.src.NavigationStack")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")

-- The scenes shown over the whole game, such as a bug report or the debug settings, dimming the game's own navigation stack,
-- which goes on under them. It is empty and hidden until a scene is opened on it. While open it has the touches and, as its
-- scenes have any player's focus in front of the game's, every press.
---@class OverlayStack : NavigationStack
---@overload fun(options: UiElementOptions): OverlayStack
local OverlayStack = class(
---@param self OverlayStack
function(self)
  self:setLayoutRule("floating", Layout.floatAt("leftTop"))
  self:setVisibility(false)
end, NavigationStack)

---@return boolean
function OverlayStack:isOpen()
  return #self.scenes > 0
end

-- Shows the scene over the game; nothing while another is open
---@param scene Scene
function OverlayStack:open(scene)
  if self:isOpen() then
    return
  end
  self:setVisibility(true)
  self:push(scene)
end

-- Takes every scene off, which leaves the focus with the game's own scenes
function OverlayStack:close()
  if not self:isOpen() then
    return
  end
  local shownScene = self.scenes[#self.scenes]
  self:removeScenesAbove(0)
  shownScene.uiRoot:setVisibility(false)
  shownScene.uiRoot:detach()
  self:setVisibility(false)
end

-- Puts the scene on without the menu background, which would cover the game under it
---@param scene Scene
function OverlayStack:addScene(scene)
  scene.showsMenuBackground = false
  NavigationStack.addScene(self, scene)
end

-- Goes back to the previous scene, or closes the overlay from its only one
---@param transition Transition?
---@param callback function?
function OverlayStack:pop(transition, callback)
  if #self.scenes == 1 then
    self:close()
  else
    NavigationStack.pop(self, transition, callback)
  end
end

-- Goes back to the scene below the scene, or closes the overlay when it is the bottom one
---@param scene Scene a scene on the stack
---@param transition Transition?
---@param callback function?
function OverlayStack:popFrom(scene, transition, callback)
  if self:findScene(scene) == 1 then
    self:close()
  else
    NavigationStack.popFrom(self, scene, transition, callback)
  end
end

-- The music stays that of the game's own scenes
function OverlayStack:applyMusic()
end

-- Keeps touches beside what the scene shows from reaching the game under it
---@return boolean
function OverlayStack:onTouch()
  return true
end

---@return boolean
function OverlayStack:onRelease()
  return true
end

---@param dt number
function OverlayStack:updateSelf(dt)
  if self:isOpen() then
    NavigationStack.updateSelf(self, dt)
  end
end

function OverlayStack:drawSelf()
  local dimColor = GAME.theme.colors.darkTransparentBackgroundColor
  GraphicsUtil.setColor(dimColor[1], dimColor[2], dimColor[3], dimColor[4])
  GraphicsUtil.drawRectangle("fill", 0, 0, self.layoutRect.width, self.layoutRect.height)
  GraphicsUtil.setColor(1, 1, 1, 1)
  NavigationStack.drawSelf(self)
end

return OverlayStack
