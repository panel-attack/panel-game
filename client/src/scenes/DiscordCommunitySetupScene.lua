local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local save = require("client.src.save")
local InputConfigMenuScene = require("client.src.scenes.InputConfigMenuScene")
local logger = require("common.lib.logger")
local InputSource = require("client.src.input.InputSource")

local DiscordCommunitySetupScene = class(function(self, sceneParams)
  self.music = "main"

  local titleFontSize = 28
  local bodyFontSize = 14

  local contentStack = ui.StackPanel({
    alignment = "top",
    layoutRules = {
      sizing = {horizontal = Layout.fixed(consts.CANVAS_WIDTH)},
      childAlignment = {x = "center"},
      floating = Layout.floatAt("centerCenter")
    }
  })
  
  local titleLabel = ui.Label.createBody({
    fontSize = titleFontSize,
    text = "discord_welcome_title"
  })
  contentStack:addElement(titleLabel)
  
  contentStack:addElement(ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 10)}
  }))
  
  local discordLogo = ui.ImageContainer({
    image = love.graphics.newImage("client/assets/themes/Panel Attack Modern/discord_logo.png"),
    layoutRules = {sizing = Layout.fixedSize(160, 160)}
  })
  contentStack:addElement(discordLogo)
  
  contentStack:addElement(ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 10)}
  }))
  
  local messageLine1 = ui.Label.createBody({
    fontSize = bodyFontSize,
    text = "discord_message_line1"
  })
  contentStack:addElement(messageLine1)

  contentStack:addElement(ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 10)}
  }))

  local messageLine2 = ui.Label.createBody({
    fontSize = bodyFontSize,
    text = "discord_message_line2"
  })
  contentStack:addElement(messageLine2)
  
  contentStack:addElement(ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 10)}
  }))

  local messageLine3 = ui.Label.createBody({
    fontSize = bodyFontSize,
    text = "discord_message_line3"
  })
  contentStack:addElement(messageLine3)

  local discordLinkButton = ui.ButtonMenuItem({title = "discord_join_link", onClick = function()
    self:playValidationSfx()
    love.system.openURL("https://discord.panelattack.com")
  end})
  
  local continueButton = ui.ButtonMenuItem({title = "next_button", onClick = function()
    self:playValidationSfx()
    config.discordCommunityShown = true
    write_conf_file()
    GAME.navigationStack:pop()
  end})
  
  contentStack:addElement(ui.UiElement({
    layoutRules = {sizing = Layout.fixedSize(1, 20)}
  }))
  
  local menu = ui.Menu({menuItems = {discordLinkButton, continueButton}})
  contentStack:addElement(menu)
  self.menu = menu
  self.uiRoot:focusChild(self.menu, InputSource.anyPlayer)

  self.uiRoot:addChild(contentStack)
end, Scene)

DiscordCommunitySetupScene.name = "DiscordCommunitySetupScene"

function DiscordCommunitySetupScene:update(dt)
  GAME.theme.images.bg_main:play(self.animator)
end

function DiscordCommunitySetupScene:draw()
  GAME.theme.images.bg_main:draw()
  self.uiRoot:draw()
end

return DiscordCommunitySetupScene