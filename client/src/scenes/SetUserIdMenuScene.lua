local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local utf8 = require("common.lib.utf8Additions")
local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local save = require("client.src.save")

-- Scene for setting the user id the client logs in to a server with
---@class SetUserIdMenuScene : Scene
---@field serverIp string the server whose user id is set
---@field idInputField InputField
local SetUserIdMenuScene = class(function(self, sceneParams)
  self.music = "inherit"
  self:load(sceneParams)
end, Scene)

SetUserIdMenuScene.name = "SetUserIdMenuScene"

function SetUserIdMenuScene:load(sceneParams)
  local menuX, menuY = unpack(themes[config.theme].main_menu_screen_pos)
  self.backgroundImg = themes[config.theme].images.bg_main
  self.serverIp = sceneParams.serverIp

  self.idInputField = ui.InputField({
    layoutRules = {sizing = {horizontal = Layout.fixed(200), vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)},
                   floating = Layout.floatAt("leftTop", menuX, menuY + 30)},
    value = save.read_user_id_file(self.serverIp),
    filter = ui.InputField.Filter.NUMERIC,
    onConfirm = function() self:confirmId() end,
    onCancel = function() self:leave() end,
  })

  self.confirmationButton = ui.TextButton({
    label = ui.Label.createBody({text = "go_"}),
    layoutRules = {floating = Layout.floatAt("leftTop", menuX, menuY + 60)},
    onClick = function() self:confirmId() end
  })

  self.warningLabel = ui.Label.createBody({
    text = "THIS IS THE EQUIVALENT TO YOUR ACCOUNT AND PASSWORD IN ONE\n" ..
           "DO NOT SHARE WITH ANYONE\n" ..
           "ONLY CHANGE TO SYNC YOUR ID BETWEEN DIFFERENT DEVICES\n" ..
           "ALTERING THIS TO SOMETHING ELSE THAN AN EXISTING ID WILL MAKE IT IMPOSSIBLE TO CONNECT TO 2P VS ONLINE FOR THIS SERVER\n",
    translate = false,
    wrap = true,
    textAlign = "center",
    layoutRules = {
      floating = Layout.floatAt("centerBottom", 0, -50),
      sizing = {horizontal = Layout.GROW},
    },
    fontSize = 20,
  })

  self.idInputField:startEditing()
  self.idInputField.offset = utf8.len(self.idInputField.value)
  self.uiRoot:addChild(self.idInputField)
  self.uiRoot:addChild(self.confirmationButton)
  self.uiRoot:addChild(self.warningLabel)
end

function SetUserIdMenuScene:confirmId()
  if self.idInputField.value == "" then
    -- nothing entered, leave whatever ID is saved (if any) untouched
    self:leave()
    return
  end

  local hasNonDigits = string.match(self.idInputField.value, "[^%d]")
  if not hasNonDigits then
    -- not much point in doing validation but let's stay numeric at least
    self:playValidationSfx()
    save.write_user_id_file(self.idInputField.value, self.serverIp)
    self:leave()
  else
    self:playCancelSfx()
  end
end

-- Returns to the scene the menu was opened from, which stays on the screen it showed
function SetUserIdMenuScene:leave()
  -- the field takes typed text until told to stop, even once its scene is gone
  self.idInputField:stopEditing()
  GAME.navigationStack:pop()
end

function SetUserIdMenuScene:drawSelf()
  self.backgroundImg:draw()
  local menuX, menuY = unpack(themes[config.theme].main_menu_screen_pos)
  GraphicsUtil.printf("Enter User ID (or paste from clipboard)", menuX, menuY)
end

return SetUserIdMenuScene