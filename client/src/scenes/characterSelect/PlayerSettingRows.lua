local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")
local InputPromptRenderer = require("client.src.graphics.InputPromptRenderer")
local PickableMods = require("client.src.scenes.characterSelect.PickableMods")
local PopInElement = require("client.src.scenes.characterSelect.PopInElement")

local ROW_HEIGHT = 56
local ROW_SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(ROW_HEIGHT)}
local ROW_PADDING = {left = 20, right = 20, top = 0, bottom = 0}
local ROW_PART_GAP = 10
local CHARACTER_PICTURE_HEIGHT = 48
local PICTURE_HEIGHT = 44
local NARROW_PICTURE_HEIGHT = 36
local LEVEL_WIDTH = 23
local NARROW_LEVEL_WIDTH = 17
local CHOICES_HEIGHT = 40
local DEVICE_PICTURE_SIZE = 40
local NOTE_FONT_SIZE = 15
local NOTE_PADDING_BESIDE_GEAR = {left = 0, right = 12, top = 0, bottom = 0}
local LONGEST_REASON_ON_ROW = 40
local READY_DRAW_STATES = {"default", "selected", "pressed", "ready", "readyPressed"}

---@class PlayerSettingRowOptions
---@field player Player whose setting it is
---@field setup MatchSetup
---@field room BattleRoom
---@field animator Animator
---@field isNarrow boolean whether the column is too narrow for pictures at their full size
---@field openPicker fun(kind: PickableModKind)
---@field openInputDevices fun()
---@field toggleReady fun()

-- Gives a row the size and the padding every row of a player's column has
---@param row MenuItem
---@return MenuItem
local function fitInColumn(row)
  row:setLayoutRule("sizing", ROW_SIZING)
  row:setLayoutRule("padding", ROW_PADDING)
  row:setLayoutRule("childGap", ROW_PART_GAP)
  return row
end

---@class ModRowOptions : MenuItemOptions
---@field kind PickableModKind
---@field player Player
---@field room BattleRoom
---@field animator Animator
---@field pictureHeight number

-- The row of a mod the player picks: its name and picture. Left and right step through the mods and a select opens the picker.
---@class ModRow : ButtonMenuItem
---@field kind PickableModKind
---@field player Player
---@field room BattleRoom
---@field animator Animator
---@field pictureHeight number
---@field picture UiElement? nil until the pick is first shown
---@field pictureArea PopInElement holds the picture, which pops when another mod is picked
---@overload fun(options: ModRowOptions, onClick: ButtonMenuItemAction): ModRow
local ModRow = class(
---@param self ModRow
---@param options ModRowOptions
function(self, options)
  self.kind = options.kind
  self.player = options.player
  self.room = options.room
  self.animator = options.animator
  self.pictureHeight = options.pictureHeight
  self.pictureArea = PopInElement({})
  self:addChild(self.pictureArea)
  self:showPick()
  self.player:connectSignal(self.kind.changedSignal, self, self.onPickChanged)
  if self.kind == PickableMods.panels then
    self.player:connectSignal("levelDataChanged", self, self.showPick)
  end
end, ui.ButtonMenuItem)
ModRow.TYPE = "ModRow"

function ModRow:showPick()
  local id = self.player.settings[self.kind.settingName]
  local name, translate = PickableMods.getName(self.kind, id)
  self:setSubtitle(name, translate)
  local previousPicture = self.picture
  if previousPicture then
    previousPicture:detach()
  end
  local picture = self.kind.createPicture(id, self.pictureHeight, self.room:getPanelColorCount(self.player))
  self.picture = picture
  self.pictureArea:addChild(picture)
end

function ModRow:onPickChanged()
  self:showPick()
  self.pictureArea:popIn(self.animator)
end

---@param inputSource InputSource
---@return boolean
function ModRow:handlePress(inputSource)
  local offset
  if inputSource:isPressedOrRepeating(UIKeyPress.LEFT) then
    offset = -1
  elseif inputSource:isPressedOrRepeating(UIKeyPress.RIGHT) then
    offset = 1
  else
    return false
  end
  PickableMods.step(self.kind, self.player, offset)
  self:playMoveSfx()
  return true
end

---@param kind PickableModKind
---@param options PlayerSettingRowOptions
---@return ModRow
local function createModRow(kind, options)
  local pictureHeight = PICTURE_HEIGHT
  if options.isNarrow then
    pictureHeight = NARROW_PICTURE_HEIGHT
  elseif kind == PickableMods.character then
    pictureHeight = CHARACTER_PICTURE_HEIGHT
  end
  return ModRow({title = kind.title, subtitle = "", leastWidth = 0, kind = kind, player = options.player, room = options.room,
                 animator = options.animator, pictureHeight = pictureHeight}, function(row)
    row:playValidationSfx()
    options.openPicker(kind)
  end)
end

---@param options PlayerSettingRowOptions
---@return SliderMenuItem
local function createLevelRow(options)
  local player = options.player
  local levelWidth = LEVEL_WIDTH
  if options.isNarrow then
    levelWidth = NARROW_LEVEL_WIDTH
  end
  local slider = ui.LevelSlider({tickLength = levelWidth, value = player.settings.level, onValueChange = function(slider)
    if slider.value ~= player.settings.level then
      slider:playMoveSfx()
      options.setup:setLevel(player, slider.value)
    end
  end})
  player:connectSignal("levelChanged", slider, slider.setValue)
  return ui.SliderMenuItem({title = "level", leastWidth = 0}, slider)
end

---@param options PlayerSettingRowOptions
---@return SliderMenuItem
local function createSpeedRow(options)
  local player = options.player
  local slider = ui.MenuSlider({min = 1, max = 99, value = player.settings.speed, onValueChange = function(slider)
    if slider.value ~= player.settings.speed then
      slider:playMoveSfx()
      player:setSpeed(slider.value)
    end
  end})
  player:connectSignal("startingSpeedChanged", slider, slider.setValue)
  return ui.SliderMenuItem({title = "speed", leastWidth = 0}, slider)
end

---@param control MenuButtonGroup | PopupPicker
---@param value any
local function showPickedValue(control, value)
  control:setSelectedIndex(tableUtils.indexOf(control.values, value))
end

---@param options PlayerSettingRowOptions
---@return ButtonGroupMenuItem
local function createStyleRow(options)
  local player = options.player
  local styles = {GameModes.Styles.CLASSIC, GameModes.Styles.MODERN}
  local group = ui.MenuButtonGroup({
    buttons = {ui.MenuButtonGroupChoice({text = "ss_style_classic"}), ui.MenuButtonGroupChoice({text = "endless_modern"})},
    values = styles,
    selectedIndex = tableUtils.indexOf(styles, player.settings.style),
    height = CHOICES_HEIGHT,
    onChange = function(group, style)
      group:playMoveSfx()
      options.setup:setStyle(player, style)
    end
  })
  player:connectSignal("styleChanged", group, showPickedValue)
  return ui.ButtonGroupMenuItem({title = "ss_style", leastWidth = 0}, group)
end

---@param options PlayerSettingRowOptions
---@return PopupPickerMenuItem
local function createDifficultyRow(options)
  local player = options.player
  local names, difficulties = {}, {}
  for difficulty, name in ipairs(LevelPresets.CLASSIC_DIFFICULTY_NAME_KEYS) do
    names[difficulty] = {text = name}
    difficulties[difficulty] = difficulty
  end
  local picker = ui.PopupPicker({choices = names, values = difficulties, selectedIndex = player.settings.difficulty,
                                 onChange = function(picker, difficulty)
                                   picker:playMoveSfx()
                                   options.setup:setDifficulty(player, difficulty)
                                 end})
  player:connectSignal("difficultyChanged", picker, showPickedValue)
  return ui.PopupPickerMenuItem({title = "difficulty", leastWidth = 0}, picker)
end

-- Returns the first reason short enough to read on the row and how many more there are, as the panel of opponents says them all
---@param comments string? the server's reasons, one a line
---@return string? # nil without a short enough reason
local function summarizeReasons(comments)
  local shortReason
  local count = 0
  for reason in (comments or ""):gmatch("[^\n]+") do
    count = count + 1
    if not shortReason and #reason <= LONGEST_REASON_ON_ROW then
      shortReason = reason
    end
  end
  if shortReason and count > 1 then
    return shortReason .. " (+" .. count - 1 .. ")"
  end
  return shortReason
end

-- Says under the title whether the room's next match is ranked, warning a player who wants it to be that it isn't, and why
---@param row SwitchMenuItem
---@param player Player
---@param room BattleRoom
local function showRankedStatus(row, player, room)
  local text, color = loc("ss_casual"), Theme.getTextColor(Theme.TEXT_COLOR_NAMES.SUBTITLE)
  if room.ranked then
    text = loc("ss_ranked")
  elseif player.settings.wantsRanked and room.rankedComments then
    color = ui.ConnectionWarning.WARNING_COLOR
    local reasons = summarizeReasons(room.rankedComments)
    if reasons then
      text = text .. ": " .. reasons
    end
  end
  row:setSubtitle(text, false)
  row:setSubtitleColor(color)
end

---@param options PlayerSettingRowOptions
---@return SwitchMenuItem
local function createRankedRow(options)
  local player, room = options.player, options.room
  local switch = ui.MenuSwitch({startValue = player.settings.wantsRanked, onValueChange = function(_, value)
    player:setWantsRanked(value)
  end})
  player:connectSignal("wantsRankedChanged", switch, switch.setValue)
  local row = ui.SwitchMenuItem({title = "ss_ranked", subtitle = "ss_casual", leastWidth = 0}, switch)
  local function refresh(rankedRow)
    showRankedStatus(rankedRow, player, room)
  end
  refresh(row)
  room:connectSignal("rankedStatusChanged", row, refresh)
  player:connectSignal("wantsRankedChanged", row, refresh)
  return row
end

-- The picture of the player's input device with its number.
---@class DevicePicture : UiElement
---@field player Player
local DevicePicture = class(function(self, options)
  self.player = options.player
  self:setLayoutRule("sizing", Layout.fixedSize(DEVICE_PICTURE_SIZE, DEVICE_PICTURE_SIZE))
end, ui.UiElement)
DevicePicture.TYPE = "DevicePicture"

function DevicePicture:drawSelf()
  local device = self.player.inputConfiguration
  if device then
    local middle = DEVICE_PICTURE_SIZE / 2
    InputPromptRenderer.renderIconWithNumber(device.deviceType, middle, middle, DEVICE_PICTURE_SIZE, 1, device.controllerImageVariant,
                                             device.deviceNumber)
  end
end

---@param row ButtonMenuItem
---@param device InputConfiguration?
local function showDeviceName(row, device)
  if device and device.deviceName then
    row:setSubtitle(device.deviceName, false)
  else
    row:setSubtitle("ss_no_input", true)
  end
end

---@param options PlayerSettingRowOptions
---@return ButtonMenuItem
local function createInputRow(options)
  local player = options.player
  local row = ui.ButtonMenuItem({title = "ss_input", subtitle = "ss_no_input", leastWidth = 0}, function(row)
    row:playValidationSfx()
    options.openInputDevices()
  end)
  row:addChild(DevicePicture({player = player}))
  showDeviceName(row, player.inputConfiguration)
  player:connectSignal("inputConfigurationChanged", row, showDeviceName)
  return row
end

-- The row that makes the player ready, filled while they are, with a note on what the match is waiting for.
---@class ReadyRow : ButtonMenuItem
---@field isReady boolean
---@field note Label
---@overload fun(options: MenuItemOptions, onClick: ButtonMenuItemAction): ReadyRow
local ReadyRow = class(
---@param self ReadyRow
function(self)
  self.isReady = false
  self.note = ui.Label({text = "", translate = false, fontSize = NOTE_FONT_SIZE, shrinksToFit = true,
                        layoutRules = {padding = NOTE_PADDING_BESIDE_GEAR}}, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.PICKED)
  self:addChild(self.note)
end, ui.ButtonMenuItem)
ReadyRow.TYPE = "ReadyRow"
ReadyRow.uiStyle = "ReadyMenuItem"

---@param isReady boolean
function ReadyRow:showReady(isReady)
  self.isReady = isReady
  self:applySelectionColors()
end

---@param note string already translated
function ReadyRow:showNote(note)
  if note ~= self.note.text then
    self.note:setText(note, nil, false)
  end
end

---@return ThemeTextColorName
function ReadyRow:getTextColorName()
  if self.isReady then
    return Theme.TEXT_COLOR_NAMES.PICKED
  end
  return ui.ButtonMenuItem.getTextColorName(self)
end

---@return string[]
function ReadyRow:getAllDrawStates()
  return READY_DRAW_STATES
end

---@return string
function ReadyRow:getCurrentDrawState()
  if self.isReady then
    return self.isPressed and "readyPressed" or "ready"
  elseif self.isPressed then
    return "pressed"
  end
  return self.isSelected and "selected" or "default"
end

---@param options PlayerSettingRowOptions
---@return ReadyRow
local function createReadyRow(options)
  return ReadyRow({title = "ready", leastWidth = 0}, options.toggleReady)
end

---@type table<PlayerSettingName, fun(options: PlayerSettingRowOptions): MenuItem>
local ROW_CREATORS = {
  character = function(options)
    return createModRow(PickableMods.character, options)
  end,
  stage = function(options)
    return createModRow(PickableMods.stage, options)
  end,
  panels = function(options)
    return createModRow(PickableMods.panels, options)
  end,
  style = createStyleRow,
  speed = createSpeedRow,
  difficulty = createDifficultyRow,
  level = createLevelRow,
  ranked = createRankedRow,
  input = createInputRow,
  ready = createReadyRow,
}

-- Makes the row of each setting a player picks before a match, which shows the setting as it changes, whoever changes it.
---@class PlayerSettingRows
local PlayerSettingRows = {HEIGHT = ROW_HEIGHT}

---@param name PlayerSettingName
---@param options PlayerSettingRowOptions
---@return MenuItem
function PlayerSettingRows.create(name, options)
  return fitInColumn(ROW_CREATORS[name](options))
end

return PlayerSettingRows
