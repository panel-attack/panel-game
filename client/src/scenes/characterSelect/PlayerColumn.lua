local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local PopInElement = require("client.src.scenes.characterSelect.PopInElement")
local PickableMods = require("client.src.scenes.characterSelect.PickableMods")
local ModPickerPage = require("client.src.scenes.characterSelect.ModPickerPage")
local PlayerSettingRows = require("client.src.scenes.characterSelect.PlayerSettingRows")
local LoadingPicture = require("client.src.scenes.characterSelect.LoadingPicture")
local PlayerTexts = require("client.src.scenes.characterSelect.PlayerTexts")
local PingLabel = require("client.src.scenes.characterSelect.PingLabel")
local WinsBadge = require("client.src.scenes.characterSelect.WinsBadge")

local ROW_GAP = 8
local HEADER_HEIGHT = 60
local HEADER_PADDING = {left = 18, right = 20, top = 0, bottom = 0}
local RECORDS_PADDING = {left = 0, right = 0, top = 8, bottom = 8}
local NAME_FONT_SIZE = 20
local STATS_FONT_SIZE = 13
local LOADING_HEIGHT = 40
local COMPACT_LOADING_HEIGHT = 24
local ROOM_LEVEL_SIZE = 30
local LEAST_WIDTH_FOR_NUMBER_ICON = 290
local LEAST_WIDTH_FOR_RATING_AND_WIN_RATE = 340
local COMPACT_HEADER_PADDING = {left = 14, right = 12, top = 0, bottom = 0}
local COMPACT_HEADER_GAP = 6
local SELECTION_FRAME_REACH = 18
local CLIPPED_MENU_PADDING = {left = 0, right = 0, top = SELECTION_FRAME_REACH, bottom = SELECTION_FRAME_REACH}
local CLIPPED_MENU_CLIP = {vertical = true}
local FILLS = {horizontal = Layout.GROW, vertical = Layout.GROW}
local LINE_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}

---@class PlayerColumnOptions : UiElementOptions
---@field player Player a local player
---@field setup MatchSetup
---@field room BattleRoom
---@field animator Animator
---@field width number
---@field bodyHeight number the height of the rows, and of a picker opened in their place
---@field number integer? the player's number, nil where they are the only local one
---@field openInputDevices fun()
---@field startLeaving fun(player: Player) called when the player starts holding back to leave
---@field onHintsChanged fun()

-- What one local player sets up a match with: their name and stats, then a row for each setting. A picker opens in place of the
-- rows, so each player picks without getting in the way of the others.
---@class PlayerColumn : UiElement
---@field isCompact boolean whether the header has no room for the number icon, with less room between its parts
---@field player Player
---@field options PlayerColumnOptions
---@field statsLabel Label
---@field winsBadge WinsBadge? nil in a mode that doesn't count wins
---@field roomLevelArea UiElement holds the picture of the level the room sets, hidden where the player picks theirs
---@field records UiElement holds the last and best result at the picked settings
---@field body UiElement holds the page shown
---@field page PopInElement the rows or a picker's page
---@field settingsPage PopInElement the page of the rows
---@field picker ModPickerPage? the picker's page shown, nil while the rows are
---@field menu Menu the rows
---@field settingNames PlayerSettingName[] the settings the rows are of, in their order
---@field rows table<PlayerSettingName, MenuItem> every row made, kept for when a style lists its setting again
---@overload fun(options: PlayerColumnOptions): PlayerColumn
local PlayerColumn = class(
---@param self PlayerColumn
---@param options PlayerColumnOptions
function(self, options)
  self.options = options
  self.player = options.player
  self.isCompact = options.width < LEAST_WIDTH_FOR_NUMBER_ICON
  self.rows = {}
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childGap", ROW_GAP)
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(options.width), vertical = Layout.FIT})
  self:addChild(self:createHeader())
  self.body = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(options.bodyHeight)}}})
  self:addChild(self.body)
  self.settingsPage = self:createSettingsPage()
  self.page = self.settingsPage
  self.body:addChild(self.page)
  self:showReady()
  self:refreshStats()
  self:refreshRecords()
  self:refreshRoomLevel()
  self:connectToPlayers()
end, ui.UiElement)
PlayerColumn.TYPE = "PlayerColumn"
PlayerColumn.HEADER_HEIGHT = HEADER_HEIGHT
PlayerColumn.ROW_GAP = ROW_GAP

-- Returns the height of as many rows
---@param count integer
---@return number
function PlayerColumn.getRowsHeight(count)
  return count * (PlayerSettingRows.HEIGHT + ROW_GAP) - ROW_GAP
end

function PlayerColumn:connectToPlayers()
  local player = self.player
  player:connectSignal("wantsReadyChanged", self, PlayerColumn.onReadyChanged)
  player:connectSignal("styleChanged", self, PlayerColumn.refreshRows)
  player:connectSignal("levelDataChanged", self, PlayerColumn.refreshRecords)
  for _, signalName in ipairs({"ratingChanged", "leagueChanged", "winrateChanged"}) do
    player:connectSignal(signalName, self, PlayerColumn.refreshStats)
  end
  for _, participant in ipairs(self.options.room.players) do
    participant:connectSignal("wantsReadyChanged", self, PlayerColumn.refreshNote)
    participant:connectSignal("hasLoadedChanged", self, PlayerColumn.refreshNote)
  end
end

---@return MenuCard
function PlayerColumn:createHeader()
  local options, player = self.options, self.player
  local header = ui.MenuCard({})
  header:setLayoutRule("layoutDirection", "leftToRight")
  header:setLayoutRule("sizing", {horizontal = Layout.GROW, vertical = Layout.fixed(HEADER_HEIGHT)})
  header:setLayoutRule("padding", self.isCompact and COMPACT_HEADER_PADDING or HEADER_PADDING)
  if self.isCompact then
    header:setLayoutRule("childGap", COMPACT_HEADER_GAP)
  end
  header:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  local numberIcon = options.number and GAME.theme:getPlayerNumberIcon(options.number)
  if numberIcon and not self.isCompact then
    header:addChild(ui.ImageContainer({image = numberIcon, layoutRules = {sizing = Layout.fixedSize(27, 21)}}))
  end
  local texts = ui.UiElement({layoutRules = {sizing = LINE_SIZING, layoutDirection = "topToBottom"}})
  texts:addChild(ui.Label({text = PlayerTexts.getName(player), translate = false, fontSize = NAME_FONT_SIZE, shrinksToFit = true},
                          Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL))
  local line = ui.UiElement({layoutRules = {sizing = LINE_SIZING, childGap = 10, childAlignment = Layout.CENTER_VERTICALLY}})
  self.statsLabel = ui.Label({text = "", translate = false, fontSize = STATS_FONT_SIZE, shrinksToFit = true},
                             Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.SUBTITLE)
  line:addChild(self.statsLabel)
  if options.room.online then
    line:addChild(PingLabel({player = player, fontSize = STATS_FONT_SIZE}))
  end
  texts:addChild(line)
  header:addChild(texts)
  header:addChild(LoadingPicture.create(player, self.isCompact and COMPACT_LOADING_HEIGHT or LOADING_HEIGHT))
  self.roomLevelArea = ui.UiElement({})
  header:addChild(self.roomLevelArea)
  self.records = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.FIT, vertical = Layout.GROW}, childGap = 8,
                                              padding = RECORDS_PADDING}})
  header:addChild(self.records)
  if options.setup.countsWins then
    self.winsBadge = WinsBadge.create(player, options.room)
    header:addChild(self.winsBadge)
  end
  return header
end

-- Shows the player's rating and win rate, or in a narrow column only the rating of a player who has one
function PlayerColumn:refreshStats()
  local countsWins = self.options.setup.countsWins
  self.statsLabel:setHiddenAndFloating(not countsWins)
  if countsWins then
    local ratingText
    if self.options.room.online then
      ratingText = PlayerTexts.getRatingText(self.player)
    end
    local stats = PlayerTexts.listStats(self.player, ratingText)
    local text = PlayerTexts.join(stats)
    if self.options.width < LEAST_WIDTH_FOR_RATING_AND_WIN_RATE then
      text = stats[1]
    end
    self.statsLabel:setText(text, nil, false)
  end
end

function PlayerColumn:refreshRecords()
  while #self.records.children > 0 do
    self.records.children[1]:detach()
  end
  local records = self.options.setup.getRecords(self.player.settings)
  if records then
    self.records:addChild(ui.MenuItemBadge({value = tostring(records.last), caption = loc("ss_last_result")}))
    self.records:addChild(ui.MenuItemBadge({value = tostring(records.best), caption = loc("ss_best_result")}))
  end
  self.records:setHiddenAndFloating(records == nil)
end

-- Shows the level the room sets for the player, such as a challenge's stage
function PlayerColumn:refreshRoomLevel()
  local room = self.options.room
  local isSetByRoom = not room:isLevelPickedBy(self.player)
  self.roomLevelArea:setHiddenAndFloating(not isSetByRoom)
  if isSetByRoom then
    while #self.roomLevelArea.children > 0 do
      self.roomLevelArea.children[1]:detach()
    end
    self.roomLevelArea:addChild(ui.ImageContainer({
      image = themes[config.theme].images.IMG_levels[room:getStackSettings(self.player).level],
      layoutRules = {sizing = Layout.fixedSize(ROOM_LEVEL_SIZE, ROOM_LEVEL_SIZE)}
    }))
  end
end

---@param name PlayerSettingName
---@return MenuItem
function PlayerColumn:getRow(name)
  if not self.rows[name] then
    local options = self.options
    self.rows[name] = PlayerSettingRows.create(name, {
      player = self.player,
      setup = options.setup,
      room = options.room,
      animator = options.animator,
      width = options.width,
      openPicker = function(kind)
        self:openPicker(kind)
      end,
      openInputDevices = options.openInputDevices,
      toggleReady = function()
        self:toggleReady()
      end,
    })
  end
  return self.rows[name]
end

-- Returns the rows of the settings the player picks from now, taking note which they are
---@return MenuItem[]
function PlayerColumn:listRows()
  self.settingNames = self.options.setup:listSettings(self.options.room, self.player)
  return tableUtils.map(self.settingNames, function(name)
    return self:getRow(name)
  end)
end

---@return PlayerSettingName # the setting whose row is selected
function PlayerColumn:getSelectedSetting()
  return self.settingNames[self.menu.selectedIndex]
end

---@param name PlayerSettingName
function PlayerColumn:selectSetting(name)
  self.menu:setSelectedIndex(tableUtils.indexOf(self.settingNames, name) or 1)
end

---@return PopInElement
function PlayerColumn:createSettingsPage()
  self.menu = ui.Menu({menuItems = self:listRows(), supportsBackButton = false, layoutRules = {sizing = FILLS, childGap = ROW_GAP}})
  self:clipRowsIfNeeded()
  self.menu:setSelectedIndex(#self.settingNames)
  self.menu.onScroll = function(menu, dx, dy)
    if not self.player.settings.wantsReady then
      ui.Menu.onScroll(menu, dx, dy)
    end
  end
  local page = PopInElement({layoutRules = {sizing = FILLS}})
  page:addChild(self.menu)
  page.onFocus = function(_, inputSource)
    self:focusSettings(inputSource)
  end
  page.back = function()
    self:goBackFromSettings()
  end
  return page
end

-- Scrolls the rows only where they don't all fit, as the edge of a menu that scrolls cuts off the selected row's frame
function PlayerColumn:clipRowsIfNeeded()
  if PlayerColumn.getRowsHeight(#self.settingNames) <= self.options.bodyHeight then
    self.menu:setLayoutRule("clip", nil)
    self.menu:setLayoutRule("padding", nil)
  else
    self.menu:setLayoutRule("clip", CLIPPED_MENU_CLIP)
    self.menu:setLayoutRule("padding", CLIPPED_MENU_PADDING)
  end
end

-- Shows the rows of the settings the player picks from now, the selection staying on its setting
function PlayerColumn:refreshRows()
  local selectedName = self:getSelectedSetting()
  self.menu:setMenuItems(self:listRows())
  self:selectSetting(selectedName)
  self:clipRowsIfNeeded()
end

-- Gives the presses to the ready row alone while the player is ready, as nothing else can be changed then, else to the rows
---@param inputSource InputSource
function PlayerColumn:focusSettings(inputSource)
  if self.player.settings.wantsReady then
    self.settingsPage:focusChild(self.rows.ready, inputSource)
  else
    self.settingsPage:focusChild(self.menu, inputSource)
  end
end

function PlayerColumn:goBackFromSettings()
  if self.player.settings.wantsReady then
    self:playCancelSfx()
    self.player:setWantsReady(false)
  else
    self.options.startLeaving(self.player)
  end
end

function PlayerColumn:toggleReady()
  local wantsReady = not self.player.settings.wantsReady
  if wantsReady then
    self:playValidationSfx()
  else
    self:playCancelSfx()
  end
  self.player:setWantsReady(wantsReady)
end

function PlayerColumn:onReadyChanged()
  self:showReady()
  if self.picker then
    self:showPicker(nil)
  else
    self:focusPage()
  end
  self.options.onHintsChanged()
end

-- Disables every row but Ready while the player is ready
function PlayerColumn:showReady()
  local isReady = self.player.settings.wantsReady
  for name, row in pairs(self.rows) do
    if name ~= "ready" then
      row:setEnabled(not isReady)
    end
  end
  self.rows.ready:showReady(isReady)
  if isReady then
    self.menu:setSelectedIndex(tableUtils.indexOf(self.settingNames, "ready"))
  end
  self:refreshNote()
end

-- Says on the ready row what a ready player's match is waiting for
function PlayerColumn:refreshNote()
  self.rows.ready:showNote(self:getWaitingText())
end

---@return string # already translated, empty while the match waits for nothing or the player isn't ready
function PlayerColumn:getWaitingText()
  if not self.player.settings.wantsReady then
    return ""
  end
  local missing = tableUtils.filter(self.options.room.players, function(participant)
    return not participant.settings.wantsReady
  end)
  if #missing == 1 then
    return loc("ss_waiting_for", PlayerTexts.getName(missing[1]))
  elseif #missing > 1 then
    return loc("ss_waiting_for_count", #missing)
  end
  return self.player.hasLoaded and "" or loc("ss_loading")
end

---@return boolean # whether back leaves the room rather than going back within the column
function PlayerColumn:isBackLeaving()
  return not self.picker and not self.player.settings.wantsReady
end

-- Shows a picker's page, or the rows for nil, in place of the page shown, with a quick pop
---@param picker ModPickerPage?
function PlayerColumn:showPicker(picker)
  local page = picker or self.settingsPage
  self.picker = picker
  self.page:detach()
  self.page = page
  self.body:addChild(page)
  self:focusPage()
  page:popIn(self.options.animator)
  self.options.onHintsChanged()
end

function PlayerColumn:focusPage()
  for inputSource in pairs(self.focusedFrom) do
    self:focusChild(self.page, inputSource)
  end
end

---@param inputSource InputSource
function PlayerColumn:onFocus(inputSource)
  self:focusChild(self.page, inputSource)
end

---@param kind PickableModKind
function PlayerColumn:openPicker(kind)
  self:openFolder(kind, PickableMods.getTopFolder(kind), nil)
end

---@param kind PickableModKind
---@param folder PickableModFolder
---@param pickerBelow ModPickerPage? the page a back shows again, nil for the picker's first, which goes back to the rows
function PlayerColumn:openFolder(kind, folder, pickerBelow)
  local picker
  picker = ModPickerPage({
    kind = kind,
    folder = folder,
    pickerBelow = pickerBelow,
    player = self.player,
    colorCount = self.options.room:getPanelColorCount(self.player),
    width = self.options.width,
    onPick = function(id, isSuperSelect)
      self:pick(kind, id, isSuperSelect)
    end,
    onOpenFolder = function(innerFolder)
      self:openFolder(kind, innerFolder, picker)
    end,
    onBack = function()
      self:showPicker(pickerBelow)
    end,
  })
  self:showPicker(picker)
end

-- Opens the same folders of the same picker as the page of another column, with the selection on the same mod or folder
---@param picker ModPickerPage
function PlayerColumn:openSamePicker(picker)
  local options = picker.options
  if options.pickerBelow then
    self:openSamePicker(options.pickerBelow)
  end
  self:openFolder(options.kind, options.folder, self.picker)
  assert(self.picker):selectSameAs(picker)
end

-- Shows what another column of the same player shows: the same selected row, and the same picker where one is open
---@param column PlayerColumn
function PlayerColumn:showSameAs(column)
  self:selectSetting(column:getSelectedSetting())
  if column.picker then
    self:openSamePicker(column.picker)
  end
end

-- Sets the picked mod, with what a super selected character brings, and shows the rows again
---@param kind PickableModKind
---@param id string
---@param isSuperSelect boolean
function PlayerColumn:pick(kind, id, isSuperSelect)
  if kind == PickableMods.character then
    characters[id]:playSelectionSfx()
  else
    self:playValidationSfx()
  end
  if isSuperSelect then
    self.player:setCharacterWithStageAndPanels(id)
  else
    kind.pick(self.player, id)
  end
  self:showPicker(nil)
end

return PlayerColumn
