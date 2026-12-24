local PATH = (...):gsub('%.[^%.]+$', '')
local Button = require(PATH .. ".Button")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local InputPromptRenderer = require("client.src.graphics.InputPromptRenderer")
local StackPanel = require(PATH .. ".StackPanel")
local UiElement = require(PATH .. ".UIElement")

-- the player's icon is drawn this far down in its row
local PLAYER_ICON_Y = 2

---@class ChangeInputButtonOptions : ButtonOptions
---@field players Player[]
---@field openInputDeviceOverlay fun() releases every local player's input device and opens the overlay to pick them again

-- Button that displays current player input assignments and allows changing them
---@class ChangeInputButton : Button
---@field players Player[] The players we query assignments for
---@field localHumanPlayers Player[]
---@field openInputDeviceOverlay fun() Callback invoked when button is clicked to change inputs, releases the assignments and opens the overlay
---@field titleLabel Label Title text label
---@field iconContainer StackPanel Container for player assignment icons
---@field signalConnections table[] Array of signal subscriptions for live updates
local ChangeInputButton = class(
  function(self, options)
    options = options or {}

    self.players = options.players
    self.localHumanPlayers = {}
    for _, player in ipairs(self.players) do
      if player.isLocal and player.human then
        self.localHumanPlayers[#self.localHumanPlayers+1] = player
      end
    end

    self.openInputDeviceOverlay = options.openInputDeviceOverlay

    self.signalConnections = {}

    local width = 80

    self.titleLabel = Label.createBody({
      wrapWidth = width,
      textAlign = "center",
      text = "change_input_device",
    })

    -- the title and the players' rows centered across the container, which is centered in the button
    self.iconContainer = StackPanel({
      alignment = "top",
      layoutRules = {sizing = {horizontal = Layout.fixed(width)}, childAlignment = Layout.CENTER_HORIZONTALLY},
    })

    self:setLayoutRule("childAlignment", Layout.CENTER)
    self:addChild(self.iconContainer)

    self:subscribeToPlayerSignals()
    self:updateSummary()
  end,
  Button
)

function ChangeInputButton:onClick()
  if #self.localHumanPlayers == 0 then
    self:playCancelSfx()
    return
  else
    local hasAssignment = false
    for _, player in ipairs(self.localHumanPlayers) do
      if player.inputConfiguration then
        hasAssignment = true
        break
      end
    end

    if hasAssignment then
      self:playCancelSfx()
      self.openInputDeviceOverlay()
    else
      self:playMoveSfx()
    end
  end
end

function ChangeInputButton:onResize()
end

function ChangeInputButton:updateSummary()
  while #self.iconContainer.children > 0 do
    self.iconContainer.children[1]:detach()
  end

  if not self.localHumanPlayers then
    self.isEnabled = true
    return
  end

  if #self.localHumanPlayers == 0 then
    self.isEnabled = true
    return
  end

  self.iconContainer:addChild(self.titleLabel)

  local spacer = UiElement({layoutRules = {sizing = Layout.fixedSize(1, 4)}})
  self.iconContainer:addChild(spacer)
      
  for i, player in ipairs(self.localHumanPlayers) do
    self:addPlayerRow(player, i)

    if i < #self.localHumanPlayers then
      spacer = UiElement({layoutRules = {sizing = Layout.fixedSize(1, 4)}})
      self.iconContainer:addChild(spacer)
    end
  end

  self.isEnabled = true
end

local iconSize = 20

---@param player Player
---@param playerIndex number
function ChangeInputButton:addPlayerRow(player, playerIndex)
  local playerRow = StackPanel({
    alignment = "left",
    layoutRules = {sizing = {vertical = Layout.fixed(iconSize)}},
  })

  self:addPlayerIcons(playerRow, player, playerIndex)
  self.iconContainer:addChild(playerRow)
end

---@param playerRow StackPanel
---@param player Player
---@param playerIndex number
function ChangeInputButton:addPlayerIcons(playerRow, player, playerIndex)

  local playerIcon = UiElement({layoutRules = {sizing = Layout.fixedSize(iconSize, iconSize)}})
  playerIcon.drawSelf = function(elementSelf)
    if GAME.theme then
      local playerNumberIcon = GAME.theme:getPlayerNumberIcon(playerIndex)
      if playerNumberIcon then
        local scale = iconSize / math.max(playerNumberIcon:getWidth(), playerNumberIcon:getHeight())
        love.graphics.draw(playerNumberIcon, 0, PLAYER_ICON_Y, 0, scale, scale)
      end
    end
  end
  playerRow:addChild(playerIcon)

  if player.inputConfiguration then
    local smallSpacer = UiElement({layoutRules = {sizing = Layout.fixedSize(4, iconSize)}})
    playerRow:addChild(smallSpacer)

    local deviceIcon = UiElement({layoutRules = {sizing = Layout.fixedSize(iconSize, iconSize)}})
    deviceIcon.drawSelf = function(elementSelf)
      local inputConfiguration = player.inputConfiguration
      if not inputConfiguration then
        return
      end
      InputPromptRenderer.renderIconWithNumber(
        inputConfiguration.deviceType,
        iconSize/2,
        iconSize/2,
        iconSize,
        1,
        inputConfiguration.controllerImageVariant,
        inputConfiguration.deviceNumber
      )
    end
    playerRow:addChild(deviceIcon)
  end
end

function ChangeInputButton:subscribeToPlayerSignals()
  if not self.localHumanPlayers then
    return
  end

  for _, player in ipairs(self.localHumanPlayers) do
    local connection = player:connectSignal("inputConfigurationChanged", self, self.updateSummary)
    self.signalConnections[#self.signalConnections + 1] = {player = player, connection = connection}
  end
end

return ChangeInputButton