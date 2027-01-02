local class = require("common.lib.class")
local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")
local MatchParticipant = require("client.src.MatchParticipant")
local DebugSettings = require("client.src.debug.DebugSettings")
local StackGridLayout = require("client.src.graphics.StackGridLayout")
local StackLayout = require("client.src.graphics.StackLayout")
local Telegraph = require("client.src.graphics.Telegraph")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")

local MAX_STACKS_AT_USUAL_PLACES = 2
local MAX_EQUAL_STACKS = 4
local MAX_GRID_STACKS = 25
local FRAMES_SHOWN_AFTER_GOING_OUT = 70
local MIN_GRID_GROWTH_TO_MOVE_STACKS = 1.18
local MAX_OPPONENTS_WITH_WIN_COUNTS = 20
local LARGE_GRID_WIDTH_SHARE = 0.55

local PLACES_ON_TELEGRAPH = 7
local PLACES_ON_TELEGRAPH_IN_GRID = 4

local ROOM_BETWEEN_TELEGRAPHS = 200
local PLATE_GAP = 4
local TOP_BAR_PADDING = {left = 22, right = 4}
local TOP_BAR_Y = 4
local COMMUNITY_MESSAGE_BOTTOM_MARGIN = 2
local GROWING = {horizontal = Layout.GROW, vertical = Layout.GROW}

-- What a kind of match shows besides the stacks with their names, health and boosts, as far as the number of stacks leaves room
---@class MatchParts
---@field hasTime boolean?
---@field hasProgress boolean? the score and the speed, or the swaps left
---@field hasRating boolean?
---@field hasLevel boolean?
---@field hasStatistics boolean?
---@field hasCommunityMessage boolean? also who watches
---@field alwaysHasMultibars boolean? even if the player turned the ingame infos off

---@class MatchTeam
---@field stacks ClientStack[]
---@field number integer its place in MatchView.teams, whose color it has

-- Draws a match of any number of players. Up to two stacks are at their usual places, up to four are equally large in one row. Of
-- more, those of the local players are large at the left, or the first one when watching, and the others are in a grid beside them.
---@class MatchView
---@field match ClientMatch
---@field parts MatchParts
---@field teams MatchTeam[] the followed stack's first, then in the order its attacks reach them
---@field teamsByStack table<ClientStack, MatchTeam>
---@field followedStack PlayerStack|ChallengeModePlayerStack the first local player's stack, or the first one when watching
---@field largeStacks (PlayerStack|ChallengeModePlayerStack)[] those that always stay on screen at the same place
---@field gridStacks ClientStack[] those in the grid beside them, which the others take the places of as they go out
---@field neededStacks ClientStack[] those beside the large ones that are in or only just went out
---@field hiddenStacks ClientStack[] those of them that the grid has no place for
---@field showsWinCounts boolean whether few enough opponents are shown for the win count of each team
---@field gridScale number the gfxScale of the stacks in the grid beside the large ones, 0 without one
---@field rootElement UiElement in the ui of the scene, empty until the parts are shown
---@field overlay UiElement in the root element, everything over the stacks, which those in grids have their places from
---@field screen UiElement the scene fills, whose size decides how large the stacks in grids are
---@field laidOutWidth number? of the screen when the stacks in grids got their places
---@field laidOutHeight number? of the screen when the stacks in grids got their places
---@field grids StackGridElement[]
---@field winCountPlates WinCountPlate[]
---@field hiddenAttacksBadges table<ClientStack, HiddenAttacksBadge> in the last place of each telegraph
---@field matchTypeLabel ImageContainer? whether the match is ranked or casual
---@field spectatorsLabel Label?
---@field communityLabel Label?
---@overload fun(match: ClientMatch): MatchView
local MatchView = class(
---@param self MatchView
---@param match ClientMatch whose stacks exist
function(self, match)
  self.match = match
  self.parts = {}
  self.followedStack = tableUtils.first(match.stacks, function(stack) return stack.is_local end) or match.stacks[1]
  self:createTeams()
  self.largeStacks = self:getLargeStacks()
  self.gridStacks, self.neededStacks, self.hiddenStacks = {}, {}, {}
  self.showsWinCounts = false
  self.gridScale = 0
  self.grids, self.winCountPlates, self.hiddenAttacksBadges = {}, {}, {}
  self.rootElement = ui.UiElement({layoutRules = {sizing = GROWING, floating = Layout.floatAt("leftTop")}})

  if self:hasStacksAtUsualPlaces() then
    self:moveStacksToUsualPlaces()
  else
    for _, stack in ipairs(match.stacks) do
      stack:setupForRenderIndex(1)
    end
  end
  match:connectSignal("pauseChanged", self, self.hideWhilePaused)
  for _, player in ipairs(match.players) do
    player:connectSignal("winsChanged", self, self.fitWinCounts)
  end
end)

-- Hides what is over the stacks while the match is paused, unless the stacks stay on screen then
function MatchView:hideWhilePaused()
  local match = self.match
  self.rootElement:setVisibility(not match.isPaused or match.renderDuringPause)
end

---@return boolean
function MatchView:hasStacksAtUsualPlaces()
  return #self.match.stacks <= MAX_STACKS_AT_USUAL_PLACES
end

-- Groups the stacks by team. The garbage of a team goes to the teams after its own first.
function MatchView:createTeams()
  local teams = tableUtils.map(self.match.engine:getStacksByTeam(), function(engineStacks)
    return {stacks = tableUtils.map(engineStacks, function(engineStack) return self.match.stacks[engineStack.which] end)}
  end)
  local followedIndex = 1
  for i, team in ipairs(teams) do
    if tableUtils.indexOf(team.stacks, self.followedStack) then
      followedIndex = i
    end
  end
  self.teams = {}
  self.teamsByStack = {}
  for number = 1, #teams do
    local team = teams[(followedIndex + number - 2) % #teams + 1]
    team.number = number
    self.teams[number] = team
    for _, stack in ipairs(team.stacks) do
      self.teamsByStack[stack] = team
    end
  end
end

-- Returns the stacks that are drawn for the whole match, team by team, its local players first. An attack engine without health
-- isn't drawn.
---@return ClientStack[]
function MatchView:getLargeStacks()
  local stackCount = #self.match.stacks
  if stackCount <= MAX_STACKS_AT_USUAL_PLACES then
    return tableUtils.filter(self.match.stacks, function(stack) return stack.player ~= nil or stack.engine.healthEngine ~= nil end)
  end
  local largeStacks, otherStacks = {}, {}
  for _, team in ipairs(self.teams) do
    local localStacks, remoteStacks = {}, {}
    for _, stack in ipairs(team.stacks) do
      if stack.is_local or stack == self.followedStack then
        localStacks[#localStacks + 1] = stack
      else
        remoteStacks[#remoteStacks + 1] = stack
      end
    end
    tableUtils.appendToList(largeStacks, localStacks)
    if stackCount <= MAX_EQUAL_STACKS then
      tableUtils.appendToList(largeStacks, remoteStacks)
    end
    tableUtils.appendToList(otherStacks, remoteStacks)
  end
  return largeStacks
end

-- Returns whether the only large stack is at the left as in a match of two, with what such a match shows around it
---@return boolean
function MatchView:hasFollowedStackAtUsualPlace()
  return not self:hasStacksAtUsualPlaces() and #self.largeStacks == 1
end

-- Gives each of up to two stacks its place, the local player's the left one unless a finished replay says otherwise
function MatchView:moveStacksToUsualPlaces()
  local match = self.match
  local replay = match.replay
  if replay and replay.metadata.completed then
    local stacksMetadata = replay.metadata.stacks
    if tableUtils.trueForAll(stacksMetadata, function(metadata) return metadata.renderIndex end) then
      for _, metadata in ipairs(stacksMetadata) do
        match.stacks[metadata.stackIndex]:moveForRenderIndex(metadata.renderIndex)
      end
      return
    end
  end

  local stacks = shallowcpy(match.stacks)
  table.sort(stacks, function(a, b)
    if a.is_local == b.is_local then
      return a.player_number < b.player_number
    end
    return a.is_local
  end)
  for i, stack in ipairs(stacks) do
    stack:moveForRenderIndex(i)
  end
end

-- Returns whether a stack beside the large ones is still in or went out just now
---@param stack ClientStack
---@return boolean
function MatchView:isStackNeededInGrid(stack)
  if tableUtils.indexOf(self.largeStacks, stack) then
    return false
  end
  return not stack:game_ended() or self.match.engine.clock < stack.engine.game_over_clock + FRAMES_SHOWN_AFTER_GOING_OUT
end

-- Returns the stacks for the grid beside the large ones: those already in it at their places, and in the places of those no longer
-- needed the next ones it had no place for.
---@param neededStacks ClientStack[]
---@return ClientStack[] gridStacks
---@return ClientStack[] hiddenStacks
function MatchView:chooseGridStacks(neededStacks)
  local hiddenStacks = tableUtils.filter(neededStacks, function(stack) return not tableUtils.indexOf(self.gridStacks, stack) end)
  local gridStacks = {}
  for _, stack in ipairs(self.gridStacks) do
    if tableUtils.indexOf(neededStacks, stack) then
      gridStacks[#gridStacks + 1] = stack
    elseif #hiddenStacks > 0 then
      gridStacks[#gridStacks + 1] = table.remove(hiddenStacks, 1)
    end
  end
  while #gridStacks < MAX_GRID_STACKS and #hiddenStacks > 0 do
    gridStacks[#gridStacks + 1] = table.remove(hiddenStacks, 1)
  end
  return self:sortByTeam(gridStacks), hiddenStacks
end

-- Returns the stacks with those of a team beside each other, where its first one was
---@param stacks ClientStack[]
---@return ClientStack[]
function MatchView:sortByTeam(stacks)
  local sortedStacks, isTeamSorted = {}, {}
  for _, firstStack in ipairs(stacks) do
    local team = self.teamsByStack[firstStack]
    if not isTeamSorted[team] then
      isTeamSorted[team] = true
      tableUtils.appendToList(sortedStacks, tableUtils.filter(stacks, function(stack) return self.teamsByStack[stack] == team end))
    end
  end
  return sortedStacks
end

-- Lays the stacks out again when the size of the screen changed, a stack joined the grid or few enough opponents are left to show
-- win counts. Stacks that are out stay in it until the others would be clearly larger without them.
function MatchView:updateGrid()
  local neededStacks = {}
  for _, team in ipairs(self.teams) do
    tableUtils.appendToList(neededStacks, tableUtils.filter(team.stacks, function(stack) return self:isStackNeededInGrid(stack) end))
  end
  local screenRect = self.screen.layoutRect
  local isSizeCurrent = screenRect.width == self.laidOutWidth and screenRect.height == self.laidOutHeight
  local gridStacks, hiddenStacks = self:chooseGridStacks(neededStacks)
  local hasNewStack = tableUtils.trueForAny(gridStacks, function(stack) return not tableUtils.indexOf(self.gridStacks, stack) end)
  if isSizeCurrent and not hasNewStack and #neededStacks == #self.neededStacks then
    return
  end

  self.neededStacks = neededStacks
  local opponentCount = 0
  for _, stacks in ipairs({self.largeStacks, neededStacks}) do
    opponentCount = opponentCount + tableUtils.count(stacks, function(stack) return self.teamsByStack[stack] ~= self.teams[1] end)
  end
  local showsWinCounts = opponentCount <= MAX_OPPONENTS_WITH_WIN_COUNTS
  local isShowingOtherWinCounts = showsWinCounts ~= self.showsWinCounts
  local isClearlyLarger = false
  if #gridStacks > 0 then
    local grid = self:getGridBesideLargeStacks(gridStacks, hiddenStacks, showsWinCounts)
    isClearlyLarger = grid.sizes.scale >= self.gridScale * MIN_GRID_GROWTH_TO_MOVE_STACKS
  end
  if hasNewStack or isShowingOtherWinCounts or not isSizeCurrent or isClearlyLarger then
    self.gridStacks, self.hiddenStacks = gridStacks, hiddenStacks
    self.showsWinCounts = showsWinCounts
    self:createElements()
  elseif #hiddenStacks ~= #self.hiddenStacks then
    self.hiddenStacks = hiddenStacks
    self.grids[#self.grids]:setHiddenStackCount(#hiddenStacks)
  end
end

-- Shows the stacks with what this kind of match has besides them. Up to two stacks are at their places by now.
---@param parts MatchParts
---@param screen UiElement the scene fills, laid out by now
function MatchView:showParts(parts, screen)
  self.parts = parts
  self.screen = screen
  if self:hasStacksAtUsualPlaces() then
    self:createElements()
  else
    self.laidOutWidth, self.laidOutHeight = nil, nil
    self:updateGrid()
  end
end

-- Creates everything over the stacks anew, with the pictures the theme has now, and moves the stacks in grids to their places.
function MatchView:createElements()
  self.grids = {}
  self.winCountPlates = {}
  self.hiddenAttacksBadges = {}
  self.matchTypeLabel, self.spectatorsLabel, self.communityLabel = nil, nil, nil
  if self.overlay then
    self.overlay:detach()
  end
  self.overlay = ui.UiElement({layoutRules = {sizing = GROWING, clip = {horizontal = true, vertical = true}}})
  if self:hasStacksAtUsualPlaces() then
    self:addElementsOfUsualPlaces()
  else
    self:addGrids()
  end
  self:fitWinCounts()
  self.rootElement:addChild(self.overlay)
end

-- Returns whether the multibar of the stack is shown. That of a computer opponent always is.
---@param stack ClientStack
---@return boolean
function MatchView:isMultibarShown(stack)
  local player = stack.player
  if player and not player.human then
    return true
  end
  return self.parts.alwaysHasMultibars or config.show_ingame_infos
end

-- Adds what is around a stack of the usual size
---@param stack PlayerStack|ChallengeModePlayerStack
---@param parts MatchParts
function MatchView:addStackHUD(stack, parts)
  local stackHUD = ui.StackHUD({stack = stack})
  if parts.hasProgress then
    stackHUD:addProgress()
  end
  if self:isMultibarShown(stack) then
    stackHUD:addMultibar()
  end
  if parts.hasRating and stack.player then
    stackHUD:addRating()
  end
  if parts.hasLevel then
    stackHUD:addLevel()
  end
  local isOfComputer = stack.player and not stack.player.human
  if parts.hasStatistics and not isOfComputer then
    stackHUD:addStatistics()
  end
  self.overlay:addChild(stackHUD)
end

-- Adds what is over a match of up to two stacks, each part where the theme places it
function MatchView:addElementsOfUsualPlaces()
  local match, parts, theme = self.match, self.parts, themes[config.theme]
  for _, stack in ipairs(match.stacks) do
    self:addStackHUD(stack, parts)
  end
  for _, stack in ipairs(match.stacks) do
    if stack.player then
      self.overlay:addChild(ui.NameAndHealthPlate({stack = stack}))
    end
  end
  if parts.hasTime then
    self.overlay:addChild(self:createTimeAndWinCounts())
  end
  if match:isRankedOrCasual() then
    local image = theme.images.IMG_casual
    if match.ranked then
      image = theme.images.IMG_ranked
    end
    self.matchTypeLabel = self:addMatchLabel(image, theme.matchtypeLabel_Pos, theme.matchtypeLabel_Scale)
  end
  if parts.hasCommunityMessage then
    self:addSpectators()
    self:addCommunityMessage()
  end
end

-- Adds a picture of the theme that says something about the whole match
---@param image love.Texture
---@param themePosition number[]
---@param scale number
---@return ImageContainer
function MatchView:addMatchLabel(image, themePosition, scale)
  local x, y = self.match:getMatchLabelPosition(image, themePosition, scale)
  local label = ui.ImageContainer({image = image, scale = scale, layoutRules = {floating = Layout.floatAt("leftTop", x, y)}})
  self.overlay:addChild(label)
  return label
end

-- Hides whether the match is ranked or casual, where the result of the match goes
function MatchView:hideMatchType()
  local matchTypeLabel = self.matchTypeLabel
  if matchTypeLabel then
    matchTypeLabel:setVisibility(false)
  end
end

-- Adds the names of who watches the match in the player's room
function MatchView:addSpectators()
  local position = themes[config.theme].spectators_Pos
  self.spectatorsLabel = ui.Label.createBody({
    text = "",
    translate = false,
    layoutRules = {floating = Layout.floatAt("leftTop", position[1], position[2])}
  })
  self.overlay:addChild(self.spectatorsLabel)
end

-- Adds where to meet other players
function MatchView:addCommunityMessage()
  self.communityLabel = ui.Label.createBody({
    text = "join_community",
    replacements = {"\ndiscord." .. consts.SERVER_LOCATION},
    textAlign = "center",
    layoutRules = {floating = Layout.floatAt("centerBottom", 0, -COMMUNITY_MESSAGE_BOTTOM_MARGIN)}
  })
  self.overlay:addChild(self.communityLabel)
end

-- Returns the time in the middle of the top, with the win count of each of two human players on the side of it that their stack is
-- on.
---@return UiElement
function MatchView:createTimeAndWinCounts()
  local match = self.match
  local width = ui.TimePlate.WIDTH
  ---@type UiElement[]
  local children = {ui.TimePlate({match = match, layoutRules = {sizing = GROWING}})}
  if #match.players == 2 and tableUtils.trueForAll(match.players, MatchParticipant.isHuman) then
    width = ROOM_BETWEEN_TELEGRAPHS
    for _, stack in ipairs(match.stacks) do
      local plate = self:createWinCountPlate({stack}, stack.renderIndex, ui.TimePlate.HEIGHT)
      if stack.mirror_x == 1 then
        table.insert(children, 1, plate)
      else
        children[#children + 1] = plate
      end
    end
  end

  local row = ui.UiElement({
    layoutRules = {
      sizing = Layout.fixedSize(width, ui.TimePlate.HEIGHT),
      childGap = PLATE_GAP,
      floating = Layout.floatAt("centerTop", 0, TOP_BAR_Y)
    }
  })
  for _, child in ipairs(children) do
    row:addChild(child)
  end
  return row
end

-- Creates the plate with a team's win count and keeps it to be fitted to the count later
---@param stacks ClientStack[] of the team
---@param teamNumber integer
---@param height number
---@return WinCountPlate
function MatchView:createWinCountPlate(stacks, teamNumber, height)
  local players = tableUtils.map(stacks, function(stack) return stack.player end)
  local plate = ui.WinCountPlate({players = players, teamNumber = teamNumber, height = height})
  self.winCountPlates[#self.winCountPlates + 1] = plate
  return plate
end

-- Makes each win count as wide as it needs, or as wide as there is room for if that is less. Those beside the time are both as wide
-- as the wider one needs, which keeps the time in the middle.
function MatchView:fitWinCounts()
  local widths = tableUtils.map(self.winCountPlates, function(plate) return plate:showWinCount() end)
  for i, plate in ipairs(self.winCountPlates) do
    local width = widths[i]
    if self:hasStacksAtUsualPlaces() then
      width = math.max(unpack(widths))
    end
    plate:setLayoutRule("sizing", {horizontal = Layout.grow(0, width), vertical = Layout.fixed(plate.height)})
  end
end

-- Returns how far from the left the grid beside the large stacks begins, 0 if there are no stacks beside them
---@return number
function MatchView:getLargeStacksWidth()
  if #self.largeStacks == #self.match.stacks then
    return 0
  elseif self:hasFollowedStackAtUsualPlace() then
    return StackGridLayout.WIDTH_OF_FOLLOWED_STACK
  end
  local widthOfLarge = #self.largeStacks * (StackLayout.BOARD_WIDTH + StackLayout.MULTIBAR_WIDTH)
  local shareForEqualSizes = widthOfLarge / (widthOfLarge + #self.gridStacks * StackLayout.BOARD_WIDTH)
  return math.floor(self.screen.layoutRect.width * math.max(LARGE_GRID_WIDTH_SHARE, shareForEqualSizes) / 2) * 2
end

-- Returns the largest grid for the stacks beside the large ones, or for the large ones if there are no others
---@param stacks ClientStack[] those of a team beside each other
---@param hiddenStacks ClientStack[] those the grid has one place for together
---@param showsWinCounts boolean
---@return StackGrid
function MatchView:getGridBesideLargeStacks(stacks, hiddenStacks, showsWinCounts)
  local margins = StackGridLayout.MARGINS
  local screenRect = self.screen.layoutRect
  return self:getGrid(stacks, hiddenStacks, showsWinCounts, {
    width = screenRect.width - self:getLargeStacksWidth() - margins.right - margins.left,
    height = screenRect.height - margins.top - margins.bottom,
    hasMultibars = self:hasMultibarsInGrid(stacks)
  })
end

-- Returns the largest grid for the stacks in an area
---@param stacks ClientStack[] those of a team beside each other
---@param hiddenStacks ClientStack[] those the grid has one place for together
---@param showsWinCounts boolean
---@param area {width: number, height: number, hasMultibars: boolean}
---@return StackGrid
function MatchView:getGrid(stacks, hiddenStacks, showsWinCounts, area)
  local groupSizes = {}
  for i, stack in ipairs(stacks) do
    if i > 1 and self.teamsByStack[stack] == self.teamsByStack[stacks[i - 1]] then
      groupSizes[#groupSizes] = groupSizes[#groupSizes] + 1
    else
      groupSizes[#groupSizes + 1] = 1
    end
  end
  if #hiddenStacks > 0 then
    groupSizes[#groupSizes + 1] = 1
  end
  return StackGridLayout.getGrid(area.width, area.height, groupSizes, {
    showsWinCounts = showsWinCounts,
    showsHealth = tableUtils.trueForAny(stacks, function(stack) return stack:hasHealthToSpare() end),
    showsBoosts = tableUtils.trueForAny(stacks, function(stack) return stack.player.boost ~= nil end),
    showsMultibars = area.hasMultibars,
    hasUsualPlates = stacks == self.largeStacks
  })
end

-- Returns whether each stack in the grid has its multibar beside it, which only the large ones have room for
---@param stacks ClientStack[] of the grid
---@return boolean
function MatchView:hasMultibarsInGrid(stacks)
  return stacks == self.largeStacks and self:isMultibarShown(stacks[1])
end

-- Adds the grids with the stacks, the time over the middle of the right one, and what is around a stack at its usual place
function MatchView:addGrids()
  local margins = StackGridLayout.MARGINS
  local screenRect = self.screen.layoutRect
  local largeStacksWidth = self:getLargeStacksWidth()
  local isFollowedAtUsualPlace = self:hasFollowedStackAtUsualPlace()
  local left = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.fixed(largeStacksWidth), vertical = Layout.GROW}}})
  local stacksBesideTime = self.gridStacks
  if largeStacksWidth == 0 then
    stacksBesideTime = self.largeStacks
  elseif not isFollowedAtUsualPlace then
    left:setLayoutRule("padding", {left = margins.left, right = margins.right, top = TOP_BAR_Y, bottom = margins.bottom})
    left:addChild(self:createGridElement(self:getGrid(self.largeStacks, {}, self.showsWinCounts, {
      width = largeStacksWidth - margins.left - margins.right,
      height = screenRect.height - TOP_BAR_Y - margins.bottom,
      hasMultibars = self:hasMultibarsInGrid(self.largeStacks)
    }), self.largeStacks, 0))
  end
  self.overlay:addChild(left)

  local right = ui.UiElement({
    layoutRules = {
      sizing = GROWING,
      layoutDirection = "topToBottom",
      padding = {left = margins.left, right = margins.right, bottom = margins.bottom}
    }
  })
  right:addChild(self:createTopBar(margins.top))
  if #stacksBesideTime > 0 then
    local grid = self:getGridBesideLargeStacks(stacksBesideTime, self.hiddenStacks, self.showsWinCounts)
    self.gridScale = grid.sizes.scale
    right:addChild(self:createGridElement(grid, stacksBesideTime, #self.hiddenStacks))
  end
  self.overlay:addChild(right)

  self:showWinCountOfEachTeamOnce()
  self:moveStacksToGrids()
  if isFollowedAtUsualPlace then
    self:addFollowedStack()
  else
    self:addPartsOfLargeStacks()
  end
  for _, stack in ipairs(self:getShownStacks()) do
    self:addHiddenAttacksBadge(stack)
  end
end

-- Moves the stacks to their places in the grids. What is over them has a fixed size and is laid out by itself for that, as the scene
-- isn't on screen yet when its match is first shown.
function MatchView:moveStacksToGrids()
  local screenRect = self.screen.layoutRect
  self.laidOutWidth, self.laidOutHeight = screenRect.width, screenRect.height
  self.overlay:setFixedSize(screenRect.width, screenRect.height)
  self.overlay:layOut()
  for _, gridElement in ipairs(self.grids) do
    gridElement:moveStacks(self.hiddenStacks)
  end
  self.overlay:setLayoutRule("sizing", GROWING)
end

-- Adds the multibar beside each large stack in a grid, and its plate below it
function MatchView:addPartsOfLargeStacks()
  for _, stack in ipairs(self.largeStacks) do
    if self:isMultibarShown(stack) then
      self.overlay:addChild(ui.MultibarElement({stack = stack}))
    end
    self.overlay:addChild(ui.NameAndHealthPlate({stack = stack, match = self.match}))
  end
end

-- Moves the only large stack to its usual place and adds what is around it
function MatchView:addFollowedStack()
  local stack = self.followedStack
  local place = StackGridLayout.getFollowedPlace()
  stack.gfxScale = place.scale
  stack:moveToPosition(place.x, place.y)
  self:addStackHUD(stack, {hasStatistics = self.parts.hasStatistics})
  self.overlay:addChild(ui.NameAndHealthPlate({stack = stack, match = self.match}))
end

---@param grid StackGrid
---@param stacks ClientStack[]
---@param hiddenStackCount integer
---@return StackGridElement
function MatchView:createGridElement(grid, stacks, hiddenStackCount)
  local gridElement = ui.StackGridElement({
    match = self.match,
    grid = grid,
    stacks = stacks,
    hiddenStackCount = hiddenStackCount,
    hasUsualPlates = stacks == self.largeStacks,
    createWinCountPlate = function(stack)
      local team = self.teamsByStack[stack]
      local isShownBesideTheTime = self:hasFollowedStackAtUsualPlace() and team == self.teams[1]
      if self.showsWinCounts and not isShownBesideTheTime then
        return self:createWinCountPlate(team.stacks, team.number, grid.sizes.winCountHeight)
      end
    end
  })
  self.grids[#self.grids + 1] = gridElement
  return gridElement
end

-- Creates the time, and left of it the win count of the team of a stack at its usual place, between that stack's telegraph and it.
---@param height number
---@return UiElement
function MatchView:createTopBar(height)
  local left = ui.UiElement({layoutRules = {sizing = GROWING, padding = TOP_BAR_PADDING}})
  if self.showsWinCounts and self:hasFollowedStackAtUsualPlace() then
    left:addChild(self:createWinCountPlate(self.teams[1].stacks, 1, ui.TimePlate.HEIGHT))
  end
  local topBar = ui.UiElement({
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.fixed(height)}, padding = {top = TOP_BAR_Y}}
  })
  topBar:addChild(left)
  if self.parts.hasTime then
    topBar:addChild(ui.TimePlate({
      match = self.match,
      layoutRules = {sizing = Layout.fixedSize(ui.TimePlate.WIDTH, ui.TimePlate.HEIGHT)}
    }))
  end
  topBar:addChild(ui.UiElement({layoutRules = {sizing = GROWING}}))
  return topBar
end

-- Shows the win count of each team over the first of its groups that still has a stack in a grid.
function MatchView:showWinCountOfEachTeamOnce()
  local isTeamShown = {}
  for _, gridElement in ipairs(self.grids) do
    for _, group in ipairs(gridElement.groups) do
      local team = self.teamsByStack[group.stacks[1]]
      local winCountPlate = group.winCountPlate
      if winCountPlate then
        winCountPlate:setVisibility(not isTeamShown[team])
      end
      isTeamShown[team] = true
    end
  end
end

-- Adds the badge in the last place of a stack's telegraph, which counts the attacks without a place of their own
---@param stack ClientStack in its place
function MatchView:addHiddenAttacksBadge(stack)
  local x, y, width, height = Telegraph:getIconArea(stack, PLACES_ON_TELEGRAPH_IN_GRID - 1)
  local badge = ui.HiddenAttacksBadge({
    width = width,
    height = height,
    layoutRules = {floating = Layout.floatAt("leftTop", x, y)}
  })
  self.hiddenAttacksBadges[stack] = badge
  self.overlay:addChild(badge)
end

-- Gives the stacks their places and brings what is around them up to date, before the scene's ui is updated and laid out
function MatchView:update()
  if not self:hasStacksAtUsualPlaces() then
    self:updateGrid()
  end
  self:showHiddenAttacks()
  self:updateCommunity()
end

-- Writes who is watching now, and leaves room for the debug info of the stacks while it is shown
function MatchView:updateCommunity()
  local isSpaceFree = not DebugSettings.showStackDebugInfo()
  local spectatorsLabel, communityLabel, battleRoom = self.spectatorsLabel, self.communityLabel, GAME.battleRoom
  if spectatorsLabel then
    spectatorsLabel:setVisibility(isSpaceFree)
    spectatorsLabel:setText(battleRoom and battleRoom.spectatorString)
  end
  if communityLabel then
    communityLabel:setVisibility(isSpaceFree)
  end
end

-- Returns how many of a stack's attacks the badge in the last place of its telegraph counts, 0 while each has a place of its own
---@param attacks TelegraphAttack[]
---@return integer
local function getHiddenAttackCount(attacks)
  if #attacks <= PLACES_ON_TELEGRAPH_IN_GRID or not config.renderTelegraph then
    return 0
  end
  return #attacks - PLACES_ON_TELEGRAPH_IN_GRID + 1
end

-- Counts on the badge of each stack the attacks that its telegraph has no room for
function MatchView:showHiddenAttacks()
  if next(self.hiddenAttacksBadges) == nil then
    return
  end
  local attacksByReceiver = Telegraph.getAttacksByReceiver(self.match)
  for stack, badge in pairs(self.hiddenAttacksBadges) do
    local attacks = attacksByReceiver[stack] or {}
    local hiddenAttackCount = getHiddenAttackCount(attacks)
    if hiddenAttackCount > 0 then
      badge:showCount(hiddenAttackCount, attacks[PLACES_ON_TELEGRAPH_IN_GRID].sender.character)
    else
      badge:setVisibility(false)
    end
  end
end

-- Returns the stacks on screen
---@return ClientStack[]
function MatchView:getShownStacks()
  local shownStacks = shallowcpy(self.largeStacks)
  tableUtils.appendToList(shownStacks, self.gridStacks)
  return shownStacks
end

-- Draws the stacks and the attacks on their way between them. What is around them is drawn with the scene's ui.
function MatchView:render()
  for _, stack in ipairs(self:getShownStacks()) do
    stack:render(self.match.engine.ended)
  end
  self:renderAttacksAndEffects()
end

-- Draws what goes over the stacks once every stack is on screen: first every telegraph, because attack sprites fly over
-- the receiving stack, then every stack's cards and pop effects, which stay readable over the sprites.
-- Scenes that draw the stacks themselves call this after them.
function MatchView:renderAttacksAndEffects()
  self:renderAttacks()
  for _, stack in ipairs(self:getShownStacks()) do
    local cell = self:getCellOfStack(stack)
    if cell then
      cell:renderEffectsOfStack()
    else
      stack:renderEffects()
    end
  end
end

---@param stack ClientStack
---@return StackCell? # nil for a stack at its usual place
function MatchView:getCellOfStack(stack)
  for _, gridElement in ipairs(self.grids) do
    local cell = gridElement.cells[stack]
    if cell then
      return cell
    end
  end
end

-- Draws each stack's telegraph, then the attacks flying to it over all stacks. Those between two stacks without a place of their
-- own stay out of sight.
function MatchView:renderAttacks()
  local placeCount = PLACES_ON_TELEGRAPH
  if not self:hasStacksAtUsualPlaces() then
    placeCount = PLACES_ON_TELEGRAPH_IN_GRID
  end
  local attacksByReceiver = Telegraph.getAttacksByReceiver(self.match)
  for _, receiver in ipairs(self:getShownStacks()) do
    local attacks = attacksByReceiver[receiver]
    if attacks then
      local iconCount = placeCount
      if self.hiddenAttacksBadges[receiver] and getHiddenAttackCount(attacks) > 0 then
        iconCount = placeCount - 1
      end
      Telegraph:renderGarbageIcons(receiver, attacks, iconCount)
    end
  end
  for _, receiver in ipairs(self.match.stacks) do
    local attacks = attacksByReceiver[receiver]
    if attacks and tableUtils.indexOf(self.hiddenStacks, receiver) then
      attacks = tableUtils.filter(attacks, function(attack) return not tableUtils.indexOf(self.hiddenStacks, attack.sender) end)
    end
    if attacks then
      Telegraph:renderAttacks(receiver, attacks, placeCount)
    end
  end
end

return MatchView
