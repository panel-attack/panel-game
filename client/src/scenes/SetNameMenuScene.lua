local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local utf8 = require("common.lib.utf8Additions")
local class = require("common.lib.class")
local playerName = require("common.lib.playerName")

local NAME_FIELD_WIDTH = 200

-- Scene for setting the username
-- sceneParams.onNameSet is called instead of returning to the previous scene once a name was confirmed
local SetNameMenuScene = class(
  function (self, sceneParams)
    self.music = "inherit"
    self.onNameSet = sceneParams and sceneParams.onNameSet
    self:load(sceneParams)
  end,
  Scene
)

SetNameMenuScene.name = "SetNameMenuScene"

function SetNameMenuScene:load()
  local x, y = unpack(themes[config.theme].main_menu_screen_pos)
  self.promptLabel = ui.Label.createBody({
    text = "op_enter_name",
    layoutRules = {floating = Layout.floatAt("centerTop", 0, y)}
  })
  self.uiRoot:addChild(self.promptLabel)

  self.validationLabel = ui.Label.createBody({
    text = "",
    layoutRules = {floating = Layout.floatAt("centerTop", 0, y + 20)},
    translate = false
  })
  self.uiRoot:addChild(self.validationLabel)

  self.nameField = ui.InputField({
    placeholder = "username",
    value = config.name,
    layoutRules = {sizing = {horizontal = Layout.fixed(NAME_FIELD_WIDTH), vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)},
                   floating = Layout.floatAt("centerTop", 0, y + 50)},
    charLimit = NAME_LENGTH_LIMIT,
    onConfirm = function() self:confirmName() end,
    onCancel = function()
      self:playCancelSfx()
      self.nameField:stopEditing()
      GAME.navigationStack:pop()
    end,
  })
  self.uiRoot:addChild(self.nameField)

  self.nameLengthLabel = ui.Label.createBody({
    layoutRules = {floating = Layout.floatAt("centerTop", NAME_FIELD_WIDTH / 2 + 30, y + 50 + 5.5)},
    translate = false,
    text = "(" .. self.nameField.value:len() .. "/" .. NAME_LENGTH_LIMIT .. ")"
  })
  self.uiRoot:addChild(self.nameLengthLabel)

  self.confirmationButton = ui.TextButton({
    label = ui.Label.createBody({text = "mm_set_name"}),
    layoutRules = {floating = Layout.floatAt("centerTop", 0, y + 100)},
    onClick = function(selfElement, inputSource, holdTime)
      self:confirmName()
    end
  })
  self.uiRoot:addChild(self.confirmationButton)

  self.backgroundImg = themes[config.theme].images.bg_main

  self.nameField:startEditing()
  self.nameField.offset = utf8.len(self.nameField.value)
end

function SetNameMenuScene:confirmName()
  if playerName.validate(self.nameField.value) then
    self:playValidationSfx()
    config.name = self.nameField.value
    write_conf_file()
    GAME.localPlayer.name = config.name
    self.nameField:stopEditing()
    if self.onNameSet then
      self.onNameSet()
    else
      GAME.navigationStack:pop()
    end
  end
end

function SetNameMenuScene:update(dt)
  self.backgroundImg:play(self.animator)

  if self.nameField.isEditing then
    self.nameLengthLabel:setText("(" .. self.nameField.value:len() .. "/" .. NAME_LENGTH_LIMIT .. ")")
    local isValid, invalidReason = playerName.validate(self.nameField.value)
    if isValid then
      self.validationLabel:setText("", nil, false)
    elseif self.nameField.value == "" then
      self.validationLabel:setText("username_blank_warning", nil, true)
    else
      -- the other rules only have the server's English explanation
      self.validationLabel:setText(invalidReason, nil, false)
    end
    self.confirmationButton:setEnabled(isValid)
  end
end

function SetNameMenuScene:draw()
  self.backgroundImg:draw()

  self.uiRoot:draw()
end

return SetNameMenuScene