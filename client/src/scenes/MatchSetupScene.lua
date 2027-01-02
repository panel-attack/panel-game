local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local Scene = require("client.src.scenes.Scene")
local MatchSetup = require("client.src.MatchSetup")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local InputDeviceOverlay = require("client.src.scenes.components.InputDeviceOverlay")
local HoldToLeave = require("client.src.scenes.characterSelect.HoldToLeave")
local PlayerColumn = require("client.src.scenes.characterSelect.PlayerColumn")
local OpponentList = require("client.src.scenes.characterSelect.OpponentList")
local NextMatchPanel = require("client.src.scenes.characterSelect.NextMatchPanel")
local PlayerTexts = require("client.src.scenes.characterSelect.PlayerTexts")

local COLUMN_MOST_WIDTH = 436
local LIST_LEAST_WIDTH = 300
local COLUMN_MOST_WIDTH_BESIDE_PANEL = 360
local COLUMN_MOST_SHARE_BESIDE_PANEL = 0.4
local COLUMN_LEAST_SHARE_OVER_PANEL = 0.5
local COLUMN_GAP = 40
local NARROW_COLUMN_GAP = 12
local LEAST_WIDTH_FOR_FULL_GAP = 800
local PORTRAIT_GAP = 8
local SIDE_PADDING = 12
local TOP_PADDING = 14
local PORTRAIT_TOP_PADDING = 40
local BAR_HEIGHT = 46
local BAR_GAP = 12
local ROOM_ABOVE_HINTS = 8
local LEAST_PICKER_HEIGHT = 400

---@class MatchSetupSceneParams
---@field battleRoom BattleRoom

-- Where the players of a room set up their next match: a column of rows for each local player, and a list of everyone else, or what
-- the next match waits for in an open room.
-- What there is to set comes from the mode's MatchSetup.
---@class MatchSetupScene : Scene
---@field battleRoom BattleRoom
---@field setup MatchSetup
---@field localPlayers Player[] the players at this device, in the order of their columns
---@field otherPlayers Player[] everyone else, a computer opponent too
---@field columns PlayerColumn[]
---@field opponentList OpponentList?
---@field nextMatchPanel NextMatchPanel? in place of the list in an open room
---@field topBar TopBar
---@field lane UiElement holds the columns and the list
---@field holdToLeave HoldToLeave
---@field inputDeviceOverlay InputDeviceOverlay
---@field namesBelow string[] the titles of the scenes below, as the navigation stack last gave them
---@field canvasWidth number the size of the canvas the columns were made for
---@field canvasHeight number
---@overload fun(sceneParams: MatchSetupSceneParams): MatchSetupScene
local MatchSetupScene = class(
---@param self MatchSetupScene
---@param sceneParams MatchSetupSceneParams
function(self, sceneParams)
  self.music = {"select_screen", "main"}
  self.battleRoom = sceneParams.battleRoom
  self.setup = MatchSetup.getForMode(self.battleRoom.mode)
  self.namesBelow = {}
  self:readPlayers()
  self:startSettings()
  self.uiRoot:setLayoutRule("layoutDirection", "topToBottom")
  self.uiRoot:setLayoutRule("childAlignment", Layout.CENTER_HORIZONTALLY)
  self.uiRoot:setLayoutRule("childGap", BAR_GAP)
  self:buildColumns()
  self.inputDeviceOverlay = InputDeviceOverlay({players = self.localPlayers, onCancel = function()
    self:leave()
  end, onClose = function()
    self:focusColumns()
    self:tellHintsChanged()
  end})
  self.uiRoot:addChild(self.inputDeviceOverlay)
  self.uiRoot.update = function(uiRoot, dt)
    self:rebuildIfCanvasChanged()
    ui.UiElement.update(uiRoot, dt)
  end
end, Scene)

MatchSetupScene.name = "MatchSetupScene"

-- Sorts out the players who set up here, each in the order of their numbers
function MatchSetupScene:readPlayers()
  local players = shallowcpy(self.battleRoom.players)
  table.sort(players, function(a, b)
    return a.playerNumber < b.playerNumber
  end)
  self.localPlayers, self.otherPlayers = {}, {}
  for _, player in ipairs(players) do
    if player.isLocal and player:isHuman() then
      self.localPlayers[#self.localPlayers + 1] = player
    else
      self.otherPlayers[#self.otherPlayers + 1] = player
    end
  end
end

-- Starts each local player where they last left off, and shows for everyone the preset of the level data they have, save for a
-- level the room sets
function MatchSetupScene:startSettings()
  for _, player in ipairs(self.battleRoom.players) do
    if self.battleRoom:isLevelPickedBy(player) then
      if player.isLocal then
        self.setup:startWithPlayersSettings(player)
      end
      MatchSetup.showPresetOfLevelData(player, player.settings.levelData)
      player:connectSignal("levelDataChanged", self, MatchSetupScene.onLevelDataChanged)
    end
  end
end

---@param levelData LevelData
---@param player Player
function MatchSetupScene:onLevelDataChanged(levelData, player)
  MatchSetup.showPresetOfLevelData(player, levelData)
end

-- Makes the top bar, the columns and the list for the canvas's size, in place of the ones made for another
function MatchSetupScene:buildColumns()
  for _, element in ipairs({self.topBar, self.lane}) do
    element:detach()
  end
  self.columns = {}
  self.opponentList, self.nextMatchPanel = nil, nil
  local width, height = GAME:getCanvasSize()
  self.canvasWidth, self.canvasHeight = width, height
  local isPortrait = height > width
  local topPadding = TOP_PADDING
  if isPortrait then
    topPadding = PORTRAIT_TOP_PADDING
  end
  self.uiRoot:setLayoutRule("padding", {left = SIDE_PADDING, right = SIDE_PADDING, top = topPadding, bottom = 0})
  local laneHeight = height - topPadding - BAR_HEIGHT - BAR_GAP - ui.HintBar.HEIGHT - ROOM_ABOVE_HINTS
  local laneWidth
  if isPortrait then
    laneWidth = self:buildPortraitLane(width - 2 * SIDE_PADDING, laneHeight)
  else
    laneWidth = self:buildLandscapeLane(width - 2 * SIDE_PADDING, laneHeight)
  end
  self.topBar = ui.TopBar({layoutRules = {sizing = {horizontal = Layout.fixed(laneWidth), vertical = Layout.fixed(BAR_HEIGHT)}}})
  self.uiRoot:addChild(self.topBar)
  self.uiRoot:moveChild(self.topBar, 1)
  self.uiRoot:addChild(self.lane)
  self.uiRoot:moveChild(self.lane, 2)
  self.holdToLeave = HoldToLeave({topBar = self.topBar, animator = self.animator, leave = function()
    self:leave()
  end})
  self:showPath(self.namesBelow)
  self:focusColumns()
end

-- Returns the width of each of so many columns sharing the most width
---@param mostWidth number
---@param count integer
---@param gap number
---@return number
local function getColumnWidth(mostWidth, count, gap)
  return math.min(COLUMN_MOST_WIDTH, math.floor((mostWidth - (count - 1) * gap) / count))
end

-- Puts the columns side by side, the list of everyone else after them, returning the width they take. The columns give up width
-- before the list does, as their rows can put a control under its title.
---@param mostWidth number
---@param height number
---@return number
function MatchSetupScene:buildLandscapeLane(mostWidth, height)
  if self.battleRoom.isOpen then
    return self:buildLandscapeLaneWithPanel(mostWidth, height)
  end
  local hasList = #self.otherPlayers > 0
  local columnCount = #self.localPlayers
  local count = columnCount
  if hasList then
    count = count + 1
  end
  local gap = COLUMN_GAP
  if count > 2 or mostWidth < LEAST_WIDTH_FOR_FULL_GAP then
    gap = NARROW_COLUMN_GAP
  end
  local columnWidth = getColumnWidth(mostWidth, count, gap)
  local listWidth = columnWidth
  if hasList and columnWidth < LIST_LEAST_WIDTH and columnCount > 0 then
    listWidth = LIST_LEAST_WIDTH
    columnWidth = getColumnWidth(mostWidth - listWidth - gap, columnCount, gap)
  end
  local bodyHeight = height - PlayerColumn.HEADER_HEIGHT - PlayerColumn.ROW_GAP
  self.lane = ui.UiElement({layoutRules = {childGap = gap}})
  self:addColumns(columnWidth, bodyHeight, self.lane)
  self:addOpponentList(listWidth, height)
  local laneWidth = columnCount * (columnWidth + gap) - gap
  if hasList then
    laneWidth = laneWidth + gap + listWidth
  end
  return laneWidth
end

-- Puts the panel about the next match beside the column, with all the width the column leaves, returning the width they take
---@param mostWidth number
---@param height number
---@return number
function MatchSetupScene:buildLandscapeLaneWithPanel(mostWidth, height)
  local columnWidth = math.min(COLUMN_MOST_WIDTH_BESIDE_PANEL, math.floor(mostWidth * COLUMN_MOST_SHARE_BESIDE_PANEL))
  self.lane = ui.UiElement({layoutRules = {childGap = NARROW_COLUMN_GAP}})
  self:addColumns(columnWidth, height - PlayerColumn.HEADER_HEIGHT - PlayerColumn.ROW_GAP, self.lane)
  self:addNextMatchPanel(mostWidth - columnWidth - NARROW_COLUMN_GAP, height)
  return mostWidth
end

-- Puts the list of everyone else, or the panel about the next match, under the columns, returning the width they take
---@param mostWidth number
---@param height number
---@return number
function MatchSetupScene:buildPortraitLane(mostWidth, height)
  local columnWidth = getColumnWidth(mostWidth, math.max(1, #self.localPlayers), NARROW_COLUMN_GAP)
  self.lane = ui.UiElement({layoutRules = {layoutDirection = "topToBottom", childGap = PORTRAIT_GAP}})
  local laneWidth, listHeight = columnWidth, height
  if #self.localPlayers > 0 then
    local bodyHeight = height - PlayerColumn.HEADER_HEIGHT - PlayerColumn.ROW_GAP
    if self.battleRoom.isOpen or #self.otherPlayers > 0 then
      local rowCount = #self.setup:listSettings(self.battleRoom, self.localPlayers[1])
      local leastPickerHeight, leastListHeight = LEAST_PICKER_HEIGHT, OpponentList.LEAST_HEIGHT
      if self.battleRoom.isOpen then
        leastPickerHeight = math.floor(bodyHeight * COLUMN_LEAST_SHARE_OVER_PANEL)
        leastListHeight = ui.MatchResultsTable.LEAST_HEIGHT
      end
      local mostRowsHeight = bodyHeight - PORTRAIT_GAP - leastListHeight
      local rowsHeight = math.min(mostRowsHeight, math.max(leastPickerHeight, PlayerColumn.getRowsHeight(rowCount)))
      listHeight = bodyHeight - rowsHeight - PORTRAIT_GAP
      bodyHeight = rowsHeight
    end
    local columnLane = ui.UiElement({layoutRules = {childGap = NARROW_COLUMN_GAP}})
    self:addColumns(columnWidth, bodyHeight, columnLane)
    laneWidth = #self.columns * (columnWidth + NARROW_COLUMN_GAP) - NARROW_COLUMN_GAP
    self.lane:addChild(columnLane)
  end
  if self.battleRoom.isOpen then
    self:addNextMatchPanel(laneWidth, listHeight)
  else
    self:addOpponentList(math.min(laneWidth, COLUMN_MOST_WIDTH), listHeight)
  end
  return laneWidth
end

---@param width number
---@param bodyHeight number
---@param columnLane UiElement what the columns stand side by side in
function MatchSetupScene:addColumns(width, bodyHeight, columnLane)
  for i, player in ipairs(self.localPlayers) do
    local number
    if #self.localPlayers > 1 then
      number = i
    end
    self.columns[i] = PlayerColumn({
      player = player,
      setup = self.setup,
      room = self.battleRoom,
      animator = self.animator,
      width = width,
      bodyHeight = bodyHeight,
      number = number,
      openInputDevices = function()
        self:openInputDevices()
      end,
      startLeaving = function(leavingPlayer)
        self:startLeaving(leavingPlayer)
      end,
      onHintsChanged = function()
        self:onColumnChanged(player)
      end,
    })
    columnLane:addChild(self.columns[i])
  end
end

---@param width number
---@param mostHeight number
function MatchSetupScene:addOpponentList(width, mostHeight)
  if #self.otherPlayers == 0 then
    return
  end
  self.opponentList = OpponentList({players = self.otherPlayers, room = self.battleRoom, setup = self.setup,
                                        width = width, mostHeight = mostHeight})
  self.lane:addChild(self.opponentList)
end

---@param width number
---@param mostHeight number
function MatchSetupScene:addNextMatchPanel(width, mostHeight)
  self.nextMatchPanel = NextMatchPanel({room = self.battleRoom, host = assert(self.battleRoom.serverHost),
                                        setup = self.setup, width = width, mostHeight = mostHeight})
  self.lane:addChild(self.nextMatchPanel)
end

-- Takes the prompt of the player's hold away once back does something else for them
---@param player Player
function MatchSetupScene:onColumnChanged(player)
  if self.holdToLeave and self.holdToLeave.inputSource == player.inputSource then
    self.holdToLeave:cancel()
  end
  self:tellHintsChanged()
end

-- Gives each local player's presses to their column
function MatchSetupScene:focusColumns()
  for _, column in ipairs(self.columns) do
    self.uiRoot:focusChild(column, column.player.inputSource)
  end
end

function MatchSetupScene:openInputDevices()
  self.inputDeviceOverlay:openWithAssignmentsReleased()
  self:tellHintsChanged()
end

---@param player Player
function MatchSetupScene:startLeaving(player)
  local name
  if #self.localPlayers > 1 then
    name = PlayerTexts.getName(player)
  end
  self.holdToLeave:start(player.inputSource, player.inputConfiguration, name)
end

-- Closes the room and goes back to the menu below, which the button still held doesn't leave too
function MatchSetupScene:leave()
  GAME.input:ignoreHeldKeysUntilReleased()
  GAME.navigationStack:pop(nil, function()
    self.battleRoom:shutdown()
  end)
end

---@return string
function MatchSetupScene:getTitle()
  return self.setup:getTitle(self.battleRoom)
end

-- Leaves the scene below out of the crumb where it has the name of this one, such as Training's menu
---@param namesBelow string[]
---@return string[]
function MatchSetupScene:getCrumb(namesBelow)
  local crumb = Scene.getCrumb(self, namesBelow)
  if crumb[#crumb] == self:getTitle() then
    crumb[#crumb] = nil
  end
  return crumb
end

---@param namesBelow string[]
function MatchSetupScene:showPath(namesBelow)
  self.namesBelow = namesBelow
  self.topBar:setPath(self:getCrumb(namesBelow), self:getHeading(namesBelow), true)
end

-- Each local player with a device of their own navigates their column; the any-player source is for the input device overlay and
-- for a spectator to leave
---@return InputSource[]
function MatchSetupScene:getInputSources()
  local inputSources = {InputSource.anyPlayer}
  if not self.inputDeviceOverlay:isActive() then
    for _, player in ipairs(self.localPlayers) do
      if player.inputConfiguration and player.settings.inputMethod == "controller" then
        inputSources[#inputSources + 1] = player.inputSource
      end
    end
  end
  return inputSources
end

-- Back of a spectator, who has no column to take it, starts leaving
---@param inputSource InputSource
---@return boolean
function MatchSetupScene:handlePress(inputSource)
  if #self.localPlayers == 0 and inputSource:isPressed(UIKeyPress.BACK) then
    self.holdToLeave:start(inputSource, nil, nil)
    return true
  end
  return false
end

---@return HintAction[]
function MatchSetupScene:getHintActions()
  if self.inputDeviceOverlay:isActive() then
    return {}
  elseif #self.columns == 0 then
    return {"leave"}
  end
  if tableUtils.trueForAll(self.columns, PlayerColumn.isBackLeaving) then
    return {"leave", "open"}
  elseif tableUtils.trueForAll(self.columns, PlayerColumn.isLocked) then
    return {"unready"}
  end
  return {"back", "open"}
end

function MatchSetupScene:refresh()
  for _, column in ipairs(self.columns) do
    column:refreshRecords()
    column:refreshRoomLevel()
  end
  local opponentList = self.opponentList
  if opponentList then
    opponentList:refreshDetails()
  end
  self.holdToLeave:cancel()
end

-- Makes everything again for a canvas of another size, such as a phone turned on its side, each player staying where they are.
-- Every update of the ui does it, as a transition lays the scene out too, even one that only shows a message.
function MatchSetupScene:rebuildIfCanvasChanged()
  local width, height = GAME:getCanvasSize()
  if width == self.canvasWidth and height == self.canvasHeight then
    return
  end
  local previousColumns, previousPanel = self.columns, self.nextMatchPanel
  self:buildColumns()
  local nextMatchPanel = self.nextMatchPanel
  if nextMatchPanel and previousPanel then
    nextMatchPanel:showSameAs(previousPanel)
  end
  for i, column in ipairs(self.columns) do
    column:showSameAs(previousColumns[i])
  end
  self.inputDeviceOverlay:fitCanvas()
  self:tellHintsChanged()
end

---@param dt number
function MatchSetupScene:updateSelf(dt)
  local wasActive = self.inputDeviceOverlay:isActive()
  self.inputDeviceOverlay:openInputDeviceOverlayIfNeeded()
  self.inputDeviceOverlay:openIfUnassignedDeviceUsed()
  if self.inputDeviceOverlay:isActive() then
    self.holdToLeave:cancel()
    if not wasActive then
      self:tellHintsChanged()
    end
  else
    self.holdToLeave:update(dt)
  end
end

function MatchSetupScene:drawBackground()
  GraphicsUtil.drawBackgroundCovering(themes[config.theme].images.bg_select_screen)
end

return MatchSetupScene
