local class = require("common.lib.class")
local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local ModLoader = require("client.src.mods.ModLoader")
local InputSource = require("client.src.input.InputSource")
local system = require("client.src.system")
local UIKeyPress = require("client.src.input.UIKeyPress")

local SCROLL_STEP = 14

local ModValidationScene = class(
function(self, sceneParams)
  self.scrollContainer = ui.ScrollContainer({
    scrollOrientation = "vertical",
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}, padding = {left = 10}}
  })
  local text = "\n"
  for mod, reason in pairs(ModLoader.invalidMods) do
    text = text .. "Failed to validate mod " .. mod.id .. " at path " .. mod.path .. " for the following reason:\n" .. reason .. "\n"
  end

  text = text .. "\n\nThe mentioned mods have been disabled"
  if system.isMobileOS() then
    text = text .. "\nPress the Back button to continue"
  else
    text = text .. "\nPress Escape to continue"
  end

  local modWarningLabel = ui.Label({text = text, translate = false})
  self.scrollContainer:addChild(modWarningLabel)
  self.uiRoot:addChild(self.scrollContainer)
end,
Scene)

ModValidationScene.name = "ModValidationScene"

function ModValidationScene:updateSelf(dt)
  local inputSource = InputSource.anyPlayer
  if inputSource:isPressedOrRepeating(UIKeyPress.UP, .25, 0.03) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, SCROLL_STEP)
  end
  if inputSource:isPressedOrRepeating(UIKeyPress.DOWN, .25, 0.03) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, -SCROLL_STEP)
  end
  if inputSource:isPressedOrRepeating(UIKeyPress.SCROLL_PAGE_UP) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, self.scrollContainer.layoutRect.height - SCROLL_STEP)
  end
  if inputSource:isPressedOrRepeating(UIKeyPress.SCROLL_PAGE_DOWN) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, SCROLL_STEP - self.scrollContainer.layoutRect.height)
  end
  if inputSource:isPressed(UIKeyPress.BACK) then
    self:playCancelSfx()
    GAME.navigationStack:pop()
  end
end

function ModValidationScene:drawSelf()
end

return ModValidationScene