local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local InputSource = require("client.src.input.InputSource")

local DISCORD_URL = "https://discord.panelattack.com"
local LOGO_PATH = "client/assets/themes/Panel Attack Modern/discord_logo.png"
local LOGO_SIZE = 96
local LOGO_ROW_RULES = {sizing = {horizontal = Layout.GROW, vertical = Layout.FIT}, childAlignment = Layout.CENTER_HORIZONTALLY}
local PARAGRAPHS = {"discord_message_line1", "discord_message_line2", "discord_message_line3"}

-- The first run's invitation to the community's Discord: a card with the logo, the welcome and the message over the answers to go
-- on or join the server.
---@class DiscordCommunitySetupScene : Scene
---@field card MenuCard the welcome
---@field heading Label the card's welcome
---@field paragraphs Label[] the card's message
---@field answers ButtonRowMenuItem Next, then joining the server
---@field page MenuPage
---@field menuRows MenuRows
---@overload fun(sceneParams: table?): DiscordCommunitySetupScene
local DiscordCommunitySetupScene = class(
---@param self DiscordCommunitySetupScene
function(self, sceneParams)
  self.music = {"main"}
  self:setMenuBackground()

  self.card = ui.MenuCard.createForText()
  local logoRow = ui.UiElement({layoutRules = LOGO_ROW_RULES})
  logoRow:addChild(ui.ImageContainer({image = love.graphics.newImage(LOGO_PATH),
                                      layoutRules = {sizing = Layout.fixedSize(LOGO_SIZE, LOGO_SIZE)}}))
  self.card:addChild(logoRow)
  self.heading = ui.MenuCard.createTextHeading({text = "discord_welcome_title"})
  self.card:addChild(self.heading)
  self.paragraphs = {}
  for i, text in ipairs(PARAGRAPHS) do
    self.paragraphs[i] = ui.MenuCard.createParagraph({text = text})
    self.card:addChild(self.paragraphs[i])
  end

  self.menuRows = ui.MenuRows({card = self.card, rowsAlignment = "center", rows = {{title = "discord_join_link", createItem = function()
    return self:createAnswers()
  end}}})
  self.page = ui.MenuPage({content = self.menuRows, onBack = function()
    self.answers:goBackToCancelAnswer()
  end})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)
end, Scene)

DiscordCommunitySetupScene.name = "DiscordCommunitySetupScene"

-- The first run's question names the game, with no way back
---@return boolean
function DiscordCommunitySetupScene:isOfferingBack()
  return false
end

-- Returns the answers: Next, then joining the server, selected
---@return ButtonRowMenuItem
function DiscordCommunitySetupScene:createAnswers()
  self.answers = ui.ButtonRowMenuItem.createForQuestion({
    {title = "next_button", onClick = function()
      self:playValidationSfx()
      self:goOn()
    end},
    {title = "discord_join_link", onClick = function()
      self:playValidationSfx()
      love.system.openURL(DISCORD_URL)
    end},
  }, function()
    self:goOn()
  end)
  return self.answers
end

-- Remembers the invitation was shown and goes on to what the first run shows next
function DiscordCommunitySetupScene:goOn()
  config.discordCommunityShown = true
  write_conf_file()
  GAME.navigationStack:pop()
end

return DiscordCommunitySetupScene
