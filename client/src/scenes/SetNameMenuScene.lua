local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local playerName = require("common.lib.playerName")
local InputSource = require("client.src.input.InputSource")

local NO_INPUT_SOURCES = {}

---@class SetNameMenuParams
---@field onNameSet function? called instead of returning to the previous scene once a name was confirmed

-- Scene for setting the username: a card asking for it and saying why a typed name is refused, over a row with the field and
-- the name's length, then Set name
---@class SetNameMenuScene : Scene
---@field onNameSet function? called instead of returning to the previous scene once a name was confirmed
---@field nameField InputField
---@field card MenuCard the prompt and the status
---@field status Label the card's text under the prompt: why the typed name is refused, or what the name is for while it is valid
---@field page MenuPage
---@field menuRows MenuRows
---@field validatedName string? the name the status and the set name row were last shown for
---@field validatedRow MenuItem? the set name row last set back or not, a menu showing its rows again makes a new one
---@overload fun(sceneParams: SetNameMenuParams?): SetNameMenuScene
local SetNameMenuScene = class(
---@param self SetNameMenuScene
---@param sceneParams SetNameMenuParams?
function(self, sceneParams)
  self.music = "inherit"
  self.onNameSet = sceneParams and sceneParams.onNameSet
  self:load()
end, Scene)

SetNameMenuScene.name = "SetNameMenuScene"

function SetNameMenuScene:load()
  self:setMenuBackground()

  self.nameField = ui.InputField({
    value = config.name,
    charLimit = NAME_LENGTH_LIMIT,
    onConfirm = function()
      self:confirmName()
    end,
    onCancel = function()
      self:playCancelSfx()
      self:leave()
    end,
  })

  self.card = ui.MenuCard.createForText()
  self.card:addChild(ui.MenuCard.createTextHeading({text = "op_enter_name"}))
  self.status = ui.MenuCard.createParagraph({text = "menu_name_sub"})
  self.card:addChild(self.status)

  self.menuRows = ui.MenuRows({card = self.card, rows = {
    {title = "menu_name", createItem = function(options)
      return ui.FieldMenuItem(options, self.nameField, {showsLength = true})
    end},
    {title = "mm_set_name", createItem = function(options)
      return ui.ButtonMenuItem(options, function()
        self:confirmName()
      end)
    end},
  }})
  self.page = ui.MenuPage({content = self.menuRows, onBack = function()
    self:leave()
  end})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)

  self.nameField:startEditing()
  self:showValidation()
end

---@return string
function SetNameMenuScene:getTitle()
  return loc("menu_name")
end

-- Stops typing into the field and returns to the previous scene
function SetNameMenuScene:leave()
  self.nameField:stopEditing()
  GAME.navigationStack:pop()
end

-- Saves a valid name with the validation sound and leaves; a refused name does nothing
function SetNameMenuScene:confirmName()
  if playerName.validate(self.nameField.value) then
    self:playValidationSfx()
    config.name = self.nameField.value
    write_conf_file()
    GAME.localPlayer.name = config.name
    self.nameField:stopEditing()
    local onNameSet = self.onNameSet
    if onNameSet then
      onNameSet()
    else
      GAME.navigationStack:pop()
    end
  end
end

-- Shows in the card why the typed name is refused, or what the name is for while it is valid, and sets back the set name row
-- while it is refused
function SetNameMenuScene:showValidation()
  self.validatedName = self.nameField.value
  self.validatedRow = self.menuRows.menu.menuItems[2]
  local isValid, invalidReason = playerName.validate(self.nameField.value)
  if isValid then
    self.status:setText("menu_name_sub", nil, true)
  elseif self.nameField.value == "" then
    self.status:setText("username_blank_warning", nil, true)
  else
    self.status:setText(invalidReason, nil, false)
  end
  self.menuRows.menu.menuItems[2]:setSetBack(not isValid)
end

---Nothing presses the menu while the field is typed into, as typing takes the keys the menu moves with
---@return InputSource[]
function SetNameMenuScene:getInputSources()
  if self.nameField.isEditing then
    return NO_INPUT_SOURCES
  end
  return Scene.getInputSources(self)
end

---@param dt number
function SetNameMenuScene:updateSelf(dt)
  if self.nameField.isEditing and (self.nameField.value ~= self.validatedName or
                                   self.menuRows.menu.menuItems[2] ~= self.validatedRow) then
    self:showValidation()
  end
end

return SetNameMenuScene
