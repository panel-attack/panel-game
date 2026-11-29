local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local save = require("client.src.save")
local logger = require("common.lib.logger")
local InputSource = require("client.src.input.InputSource")

local LanguageSelectSetup = class(function(self, sceneParams)
  self.music = "main"
  self:load(sceneParams)
end, Scene)

function LanguageSelectSetup:load(sceneParams)
  local contentStack = ui.StackPanel({
    alignment = "top",
    layoutRules = {
      sizing = {horizontal = Layout.fixed(consts.CANVAS_WIDTH)},
      childAlignment = {x = "center"},
      floating = Layout.floatAt("centerCenter")
    }
  })
  self.uiRoot:addChild(contentStack)

  local titleLabel = ui.Label.createBody({
    text = "Select your language",
    translate = false
  })
  contentStack:addElement(titleLabel)

  local spacer = ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 30)}
  })
  contentStack:addElement(spacer)

  -- made before the menu, whose first row is selected as the menu is built and shows its disclaimer here
  self.disclaimerLabel = ui.Label.createBody({
    text = "",
    translate = false
  })

  self.menu = self:createLanguageMenu()
  contentStack:addElement(self.menu)
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)

  contentStack:addElement(ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 60)}
  }))

  contentStack:addElement(self.disclaimerLabel)
end

-- Switches the game to the language and shows its translation disclaimer, which English doesn't have
---@param languageCode LanguageCode
function LanguageSelectSetup:setLanguage(languageCode)
  GAME:setLanguage(languageCode)
  self.disclaimerLabel.fontSize = Localization.languageCodeToFontData[languageCode].fontSize
  if languageCode == "EN" then
    self.disclaimerLabel:setText("", nil, false)
  else
    self.disclaimerLabel:setText("translation_disclaimer", nil, true)
    self.disclaimerLabel:refreshLocalization()
  end
end

LanguageSelectSetup.name = "LanguageSelectSetup"

function LanguageSelectSetup:createLanguageMenu()
  local languageMenuItems = {}
  local languageData = Localization:getLanguageLabelsWithFonts()

  for _, language in ipairs(languageData) do
    -- each language's name is written in its own language, which the theme's fonts have the letters for
    local menuItem = ui.ButtonMenuItem({title = language.name, translate = false, onClick = function()
      self:playValidationSfx()
      config.language_code = language.code
      GAME:setLanguage(language.code)
      write_conf_file()
      GAME.navigationStack:pop()
      for _, scene in ipairs(GAME.navigationStack.scenes) do
        scene:refreshLocalization()
      end
    end})
    -- the highlighted language is tried out at once, so the screen and the disclaimer show in it
    menuItem.onSelectedFunction = function()
      self:setLanguage(language.code)
    end
    table.insert(languageMenuItems, menuItem)
  end

  local menu = ui.Menu({menuItems = languageMenuItems, supportsBackButton = false})
  return menu
end

function LanguageSelectSetup:update(dt)
  GAME.theme.images.bg_main:play(self.animator)
end

function LanguageSelectSetup:draw()
  GAME.theme.images.bg_main:draw()
  self.uiRoot:draw()
end

return LanguageSelectSetup