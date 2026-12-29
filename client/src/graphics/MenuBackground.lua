local Animator = require("client.src.graphics.Animator")
local SceneAnimation = require("client.src.graphics.SceneAnimation")
local Theme = require("client.src.mods.Theme")
local GraphicsUtil = require("client.src.graphics.graphics_util")

-- The main menu's background: the configured theme's main menu scene, or its main menu image when it has none. The menu scenes
-- show it behind everything else (see Scene:setMenuBackground). It is one animation on an animator of its own, so it carries on
-- unbroken from one scene to the next.
local MenuBackground = {}

local animator = Animator()
---@type SceneAnimation?
local animation
---@type number? the game time of the frame it was last advanced in
local advancedAt

-- Returns the background, following the configured theme: loaded from its main menu scene, which is loaded again from a theme
-- switched to or for a canvas scale changed since, and falling back on its main menu image
---@return SceneAnimation
function MenuBackground.get()
  local fallbackImage = themes[config.theme].images.bg_main
  if not animation then
    animation = SceneAnimation(Theme.MAIN_MENU_SCENE_FILE, nil, animator, fallbackImage)
  end
  animation:setFallbackImage(fallbackImage)
  animation:play(animator)
  return animation
end

-- Advances the background once a frame, however many of the scenes showing it update in that frame, as two do in a transition
---@param dt number seconds since the last update
function MenuBackground.update(dt)
  MenuBackground.get()
  if advancedAt ~= GAME.timer then
    advancedAt = GAME.timer
    animator:update(dt)
  end
end

-- Draws the background covering the canvas
function MenuBackground.draw()
  GraphicsUtil.drawBackgroundCovering(MenuBackground.get())
end

return MenuBackground
