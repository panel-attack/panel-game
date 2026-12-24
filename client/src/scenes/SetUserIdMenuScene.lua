local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local save = require("client.src.save")
local consts = require("common.engine.consts")
local fileUtils = require("client.src.FileUtils")
local InputSource = require("client.src.input.InputSource")

local NO_INPUT_SOURCES = {}

-- Scene for setting the user id the client logs in to a server with: a card asking for it and warning what it is, over a row
-- naming the server with the field the id is typed into, then Go!
---@class SetUserIdMenuScene : Scene
---@field serverIp string the server whose user id is set
---@field idInputField InputField
---@field card MenuCard the prompt and the warning
---@field prompt Label the card's heading asking for the id
---@field warning Label the card's warning about what the id is
---@field page MenuPage
---@overload fun(sceneParams: {serverIp: string}): SetUserIdMenuScene
local SetUserIdMenuScene = class(
---@param self SetUserIdMenuScene
---@param sceneParams {serverIp: string}
function(self, sceneParams)
  self.music = "inherit"
  self:load(sceneParams)
end, Scene)

SetUserIdMenuScene.name = "SetUserIdMenuScene"
SetUserIdMenuScene.showsSecrets = true

-- Returns the servers whose user id the player can set: the main server, so an existing id can be entered before the first login on
-- a new device, then every other server the player has an id saved for
---@return string[]
function SetUserIdMenuScene.getServers()
  local servers = {consts.SERVER_LOCATION}
  for _, directory in ipairs(fileUtils.getFilteredDirectoryItems("servers")) do
    if directory ~= consts.SERVER_LOCATION and fileUtils.exists("servers/" .. directory .. "/user_id.txt") then
      servers[#servers + 1] = directory
    end
  end
  return servers
end

---@param sceneParams {serverIp: string}
function SetUserIdMenuScene:load(sceneParams)
  self.serverIp = sceneParams.serverIp
  self:setMenuBackground()

  self.idInputField = ui.InputField({
    value = save.read_user_id_file(self.serverIp),
    filter = ui.InputField.Filter.NUMERIC,
    onConfirm = function()
      self:confirmId()
    end,
    onCancel = function()
      self:leave()
    end,
  })

  self.card = ui.MenuCard.createForText()
  self.prompt = ui.MenuCard.createTextHeading({text = "online_id_prompt"})
  self.card:addChild(self.prompt)
  self.warning = ui.MenuCard.createWarning({text = "online_id_warning"})
  self.card:addChild(self.warning)

  self.page = ui.MenuPage({title = "menu_edit_online_id", card = self.card, rows = {
    {title = self.serverIp, translate = false, createItem = function(options)
      ---@cast options FieldMenuItemOptions
      options.field = self.idInputField
      return ui.FieldMenuItem(options)
    end},
    {title = "go_", createItem = function(options)
      ---@cast options ButtonMenuItemOptions
      -- confirming plays the sound of how it went
      options.onClick = function()
        self:confirmId()
      end
      return ui.ButtonMenuItem(options)
    end},
  }, onBack = function()
    self:leave()
  end})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)

  self.idInputField:startEditing()
end

---@return string
function SetUserIdMenuScene:getTitle()
  return loc("menu_edit_online_id")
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

---Nothing presses the menu while the field is typed into, as typing takes the keys the menu moves with
---@return InputSource[]
function SetUserIdMenuScene:getInputSources()
  if self.idInputField.isEditing then
    return NO_INPUT_SOURCES
  end
  return Scene.getInputSources(self)
end

return SetUserIdMenuScene
