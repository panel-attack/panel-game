local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local InputSource = require("client.src.input.InputSource")

local TITLE = "Select your language"

-- The first run's choice of language: a row for each language named in its own language, at the bottom of the screen. The
-- highlighted language is tried at once, so the screen shows in it, with a card about its translation when it has one.
---@class LanguageSelectSetupScene : Scene
---@field card MenuCard the card about the tried language's translation
---@field disclaimer Label the card's text
---@field page MenuPage the rows, under the card while the tried language has one
---@overload fun(sceneParams: table?): LanguageSelectSetupScene
local LanguageSelectSetupScene = class(
---@param self LanguageSelectSetupScene
function(self, sceneParams)
  self.music = {"main"}
  self:setMenuBackground()
  self:load()
end, Scene)

LanguageSelectSetupScene.name = "LanguageSelectSetupScene"

function LanguageSelectSetupScene:load()
  self.card = ui.MenuCard.createForText()
  self.disclaimer = ui.MenuCard.createParagraph({text = "translation_disclaimer"})
  self.card:addChild(self.disclaimer)

  local rows = {}
  for i, language in ipairs(Localization:getLanguages()) do
    rows[i] = {title = language.name, createItem = function(options)
      return self:createLanguageItem(options, language.code)
    end, onSelect = function()
      self:tryLanguage(language.code)
    end}
  end
  self.page = ui.MenuPage({title = TITLE, rows = rows, rowsAlignment = "bottom", translate = false})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)
  self:showDisclaimerCard()
end

-- The screen names itself in English, with no way back, as the first run needs a language
---@return string
function LanguageSelectSetupScene:getTitle()
  return TITLE
end

---@return boolean
function LanguageSelectSetupScene:isOfferingBack()
  return false
end

-- Shows the card about the tried language's translation over the rows, or none for a language without one
function LanguageSelectSetupScene:showDisclaimerCard()
  local disclaimer = Localization.data[Localization:get_language()]["translation_disclaimer"]
  self.page.options.card = nil
  if disclaimer and disclaimer ~= "" then
    self.page.options.card = self.card
  end
  self.page:showCard(self.page.options.card)
end

-- Returns the language's row, choosing it keeping the language
---@param options MenuItemOptions
---@param languageCode LanguageCode
---@return ButtonMenuItem
function LanguageSelectSetupScene:createLanguageItem(options, languageCode)
  ---@cast options ButtonMenuItemOptions
  options.onClick = function()
    self:playValidationSfx()
    self:choose(languageCode)
  end
  return ui.ButtonMenuItem(options)
end

-- Switches the game to the language and shows the screen in it, with the card about its translation when it has one; English,
-- the language the game is written in, has none
---@param languageCode LanguageCode
function LanguageSelectSetupScene:tryLanguage(languageCode)
  GAME:setLanguage(languageCode)
  if self.page then
    self:showDisclaimerCard()
    self:refreshLocalization()
  end
end

-- Keeps the language and leaves, showing every scene left in it
---@param languageCode LanguageCode
function LanguageSelectSetupScene:choose(languageCode)
  config.language_code = languageCode
  GAME:setLanguage(languageCode)
  write_conf_file()
  GAME.navigationStack:pop()
  for _, scene in ipairs(GAME.navigationStack.scenes) do
    scene:refreshLocalization()
  end
end

return LanguageSelectSetupScene
