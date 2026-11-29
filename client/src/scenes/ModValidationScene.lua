local class = require("common.lib.class")
local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local ModLoader = require("client.src.mods.ModLoader")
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

  local modWarningLabel = ui.Label.createBody({text = text, translate = false})
  self.scrollContainer:addChild(modWarningLabel)
  self.uiRoot:addChild(self.scrollContainer)
end,
Scene)

ModValidationScene.name = "ModValidationScene"

-- Up and down scroll the list by a step, left and right by a page, and a back leaves
---@param inputSource InputSource
---@param dt number
---@return boolean
function ModValidationScene:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.UP, .25, 0.03) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, SCROLL_STEP)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN, .25, 0.03) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, -SCROLL_STEP)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.SCROLL_PAGE_UP) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, self.scrollContainer.layoutRect.height - SCROLL_STEP)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.SCROLL_PAGE_DOWN) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, SCROLL_STEP - self.scrollContainer.layoutRect.height)
  elseif inputSource:isPressed(UIKeyPress.BACK) then
    self:playCancelSfx()
    GAME.navigationStack:pop()
  else
    return false
  end
  return true
end

function ModValidationScene:drawSelf()
end

return ModValidationScene