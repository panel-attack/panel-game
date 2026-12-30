local class = require("common.lib.class")
local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")
local Layout = require("client.src.ui.Layout")
local DebugSettings = require("client.src.debug.DebugSettings")
local MatchParticipant = require("client.src.MatchParticipant")
local ui = require("client.src.ui")

local ROOM_BETWEEN_TELEGRAPHS = 200
local PLATE_GAP = 4
local COMMUNITY_MESSAGE_Y = 668

---@class MatchHUDOptions : UiElementOptions
---@field match ClientMatch
---@field showsTime boolean
---@field stackHUDs StackHUD[]? what is around the stacks, nil for nothing

-- What is over a match of up to two stacks: each player's name and health, the time where the theme places it, and between two
-- human players how often each won. It is the root of its own tree and lays itself out.
---@class MatchHUD : UiElement
---@field match ClientMatch
---@field showsTime boolean
---@field winCountPlates WinCountPlate[]
---@field spectatorsLabel Label?
---@field communityLabel Label?
---@overload fun(options: MatchHUDOptions): MatchHUD
local MatchHUD = class(
---@param self MatchHUD
---@param options MatchHUDOptions
function(self, options)
  self.match = options.match
  self.showsTime = options.showsTime
  self.winCountPlates = {}
  local theme = themes[config.theme]
  self:setFixedSize(GAME:getCanvasSize())
  -- a theme or a small debug canvas can leave parts past the canvas, where they are cut off
  self:setLayoutRule("clip", {horizontal = true, vertical = true})

  for _, stackHUD in ipairs(options.stackHUDs or {}) do
    self:addChild(stackHUD)
  end
  for _, stack in ipairs(self.match.stacks) do
    if stack.player then
      self:addChild(ui.NameAndHealthPlate({stack = stack}))
    end
  end
  if self.showsTime then
    self:addMatchLabel(theme.images.IMG_time, theme.timeLabel_Pos, theme.timeLabel_Scale)
    self:addChild(self:createTimeRow())
  end
  if self.match:isRankedOrCasual() then
    local image = theme.images.IMG_casual
    if self.match.ranked then
      image = theme.images.IMG_ranked
    end
    self:addMatchLabel(image, theme.matchtypeLabel_Pos, theme.matchtypeLabel_Scale)
  end
  self:fitWinCounts()
  for _, player in ipairs(self.match.players) do
    player:connectSignal("winsChanged", self, self.fitWinCounts)
  end
end, ui.UiElement)

MatchHUD.TYPE = "MatchHUD"

-- Adds a picture of the theme that says something about the whole match
---@param image love.Texture
---@param themePosition number[]
---@param scale number
function MatchHUD:addMatchLabel(image, themePosition, scale)
  local x, y = self.match:getMatchLabelPosition(image, themePosition, scale)
  self:addChild(ui.ImageContainer({image = image, scale = scale, layoutRules = {floating = Layout.floatAt("leftTop", x, y)}}))
end

-- Adds the names of who watches the match in the player's room
function MatchHUD:addSpectators()
  local position = themes[config.theme].spectators_Pos
  self.spectatorsLabel = ui.Label.createBody({
    text = "",
    translate = false,
    layoutRules = {floating = Layout.floatAt("leftTop", position[1], position[2])}
  })
  self:addChild(self.spectatorsLabel)
end

-- Adds where to meet other players
function MatchHUD:addCommunityMessage()
  local _, canvasHeight = GAME:getCanvasSize()
  self.communityLabel = ui.Label.createBody({
    text = "join_community",
    replacements = {"\ndiscord." .. consts.SERVER_LOCATION},
    textAlign = "center",
    layoutRules = {floating = Layout.floatAt("centerTop", 0, COMMUNITY_MESSAGE_Y / consts.CANVAS_HEIGHT * canvasHeight)}
  })
  self:addChild(self.communityLabel)
end

-- Writes who is watching now, and leaves room for the debug info of the stacks while it is shown
function MatchHUD:updateSelf()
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

-- Returns the time, with the win count of each of two human players on the side of it that their stack is on.
---@return UiElement
function MatchHUD:createTimeRow()
  local match = self.match
  local theme = themes[config.theme]
  local centerX = match:matchelementOriginX() + theme.time_Pos[1]
  local centerY = match:matchelementOriginY() + theme.time_Pos[2] + theme.fontMaps.time.charHeight * theme.time_Scale / 2
  local width = ui.TimePlate.WIDTH
  local growing = {horizontal = Layout.GROW, vertical = Layout.GROW}
  ---@type UiElement[]
  local children = {ui.TimePlate({match = match, layoutRules = {sizing = growing}})}
  if #match.players == 2 and tableUtils.trueForAll(match.players, MatchParticipant.isHuman) then
    width = ROOM_BETWEEN_TELEGRAPHS
    for i, player in ipairs(match.players) do
      local stack = match.stacks[i]
      local plate = ui.WinCountPlate({players = {player}, teamNumber = stack.renderIndex, height = ui.TimePlate.HEIGHT})
      self.winCountPlates[i] = plate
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
      floating = Layout.floatAt("leftTop", centerX - width / 2, centerY - ui.TimePlate.HEIGHT / 2)
    }
  })
  for _, child in ipairs(children) do
    row:addChild(child)
  end
  return row
end

-- Writes both win counts and makes them as wide as the wider one needs, which keeps the time in the middle.
function MatchHUD:fitWinCounts()
  local width = 0
  for _, plate in ipairs(self.winCountPlates) do
    width = math.max(width, plate:showWinCount())
  end
  for _, plate in ipairs(self.winCountPlates) do
    plate:setFixedSize(width, plate.height)
  end
  self:layOut()
end

return MatchHUD
