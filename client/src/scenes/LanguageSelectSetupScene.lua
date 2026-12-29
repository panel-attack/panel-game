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
---@field page MenuPage
---@field menuRows MenuRows the languages, under the card while the tried one has one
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
  self.menuRows = ui.MenuRows({rows = rows, rowsAlignment = "bottom", translate = false})
  local page = ui.MenuPage({content = self.menuRows})
  self:showPage(page)
  self.uiRoot:focusChild(page, InputSource.anyPlayer)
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
  local menuRows = self.menuRows
  menuRows.shown.card = nil
  if disclaimer and disclaimer ~= "" then
    menuRows.shown.card = self.card
  end
  menuRows:showCard(menuRows.shown.card)
end

-- Returns the language's row, choosing it keeping the language
---@param options MenuItemOptions
---@param languageCode LanguageCode
---@return ButtonMenuItem
function LanguageSelectSetupScene:createLanguageItem(options, languageCode)
  return ui.ButtonMenuItem(options, function()
    self:playValidationSfx()
    self:choose(languageCode)
  end)
end

-- Switches the game to the language and shows the screen in it, with the card about its translation when it has one; English,
-- the language the game is written in, has none
---@param languageCode LanguageCode
function LanguageSelectSetupScene:tryLanguage(languageCode)
  GAME:setLanguage(languageCode)
  if self.menuRows then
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
