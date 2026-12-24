local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local InputSource = require("client.src.input.InputSource")
local RendererSetting = require("client.src.graphics.RendererSetting")

-- Shown at startup after the game restarted itself without Vulkan because Vulkan stopped working: a card asks whether to keep
-- starting on the renderer it restarted on, over the answers to try Vulkan again next time or keep it.
---@class RendererFallbackSetupScene : Scene
---@field card MenuCard the question
---@field message Label the card's message naming the renderer the game restarted on
---@field answers ButtonRowMenuItem trying Vulkan again, then keeping the renderer
---@field page MenuPage
---@field menuRows MenuRows
---@overload fun(sceneParams: {rendererName: string}): RendererFallbackSetupScene
local RendererFallbackSetupScene = class(
---@param self RendererFallbackSetupScene
---@param sceneParams {rendererName: string} the name of the renderer the game restarted on
function(self, sceneParams)
  self.music = {"main"}
  self:setMenuBackground()

  self.card = ui.MenuCard.createForText()
  self.card:addChild(ui.MenuCard.createTextHeading({text = "renderer_fallback_title"}))
  self.message = ui.MenuCard.createParagraph({text = "renderer_fallback_message", replacements = {sceneParams.rendererName}})
  self.card:addChild(self.message)

  self.menuRows = ui.MenuRows({card = self.card, rowsAlignment = "center", rows = {{title = "renderer_fallback_keep", createItem = function()
    return self:createAnswers()
  end}}})
  self.page = ui.MenuPage({content = self.menuRows, onBack = function()
    self.answers:goBackToCancelAnswer()
  end})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)
end, Scene)

RendererFallbackSetupScene.name = "RendererFallbackSetupScene"

-- The first run's question names the game, with no way back
---@return boolean
function RendererFallbackSetupScene:isOfferingBack()
  return false
end

-- Returns the answers: trying Vulkan again next time, then keeping the renderer, selected
---@return ButtonRowMenuItem
function RendererFallbackSetupScene:createAnswers()
  self.answers = ui.ButtonRowMenuItem.createForQuestion({
    {title = "renderer_fallback_try_again", onClick = function()
      self:playValidationSfx()
      self:tryDefaultRendererAgain()
    end},
    {title = "renderer_fallback_keep", onClick = function()
      self:playValidationSfx()
      self:keepFallbackRenderer()
    end},
  }, function()
    self:tryDefaultRendererAgain()
  end)
  return self.answers
end

-- Saves OpenGL as the renderer so every launch avoids Vulkan, and leaves the prompt
function RendererFallbackSetupScene:keepFallbackRenderer()
  config.renderer = RendererSetting.OPENGL
  write_conf_file()
  GAME.navigationStack:pop()
end

-- Leaves the prompt with the setting unchanged, so the next launch lets LÖVE pick Vulkan again
function RendererFallbackSetupScene:tryDefaultRendererAgain()
  GAME.navigationStack:pop()
end

return RendererFallbackSetupScene
