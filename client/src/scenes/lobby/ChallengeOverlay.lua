local ui = require("client.src.ui")
local OverlayContainer = require("client.src.ui.OverlayContainer")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")
local GameModes = require("common.data.GameModes")
local UIKeyPress = require("client.src.input.UIKeyPress")

local CHALLENGE_MODES = {
  {gameModeId = GameModes.IDs.TWO_PLAYER_VS, icon = "versus", title = "menu_versus", description = "menu_versus_sub"},
  {gameModeId = GameModes.IDs.TWO_PLAYER_TIME_ATTACK, icon = "timeAttack", title = "menu_time_attack",
   description = "menu_time_attack_2p_sub"},
}
local CARD_MOST_WIDTH = 560
local CARD_PADDING = {left = 12, right = 12, top = 16, bottom = 16}
local CARD_GAP = 14
local NOTE_ROOM_ABOVE = 10
local HEADER_GAP = 16
local LEAGUE_PICTURE_SIZE = 72
local RATING_FONT_SIZE = 22
local MODE_ROW_GAP = 8
local MODE_ROW_SIZING = {horizontal = Layout.GROW, vertical = Layout.fit(64)}
local MODE_ROW_TEXT_SIZES = {title = ui.MenuItem.TEXT_SIZES.title, subtitle = ui.MenuItem.TEXT_SIZES.subtitle, icon = 34}

---@param challenges table<PublicPlayerID, table<GameModeID, boolean>>
---@param publicId PublicPlayerID
---@param gameModeId GameModeID
---@return boolean # whether the challenge to the mode between you and the player of the id stands
local function isStanding(challenges, publicId, gameModeId)
  return (challenges[publicId] or {})[gameModeId] == true
end

-- A card over the lobby, which it dims, of what you can challenge a player to: their name between a back arrow and the picture of
-- their league with their rating, a row per mode saying what picking it does, and a note on how challenges work. Picking a mode
-- challenges them, accepts their challenge or cancels yours, and the card stays to show it; a back takes it away.
---@class ChallengeOverlay : OverlayContainer
---@field netClient NetClient
---@field localPlayer Player you, who challenge
---@field publicId PublicPlayerID the player challenged
---@field playerName string
---@field card MenuCard
---@field backButton RoundIconButton the back arrow left of the name, which takes the card away
---@field nameLabel Label
---@field leaguePicture ImageContainer? the picture of the player's league, nil without a league ladder, a rating or a picture
---@field ratingCaption LeagueRatingCaption? the player's versus rating over the picture, nil without one
---@field menu Menu the rows of the modes
---@field connectionWarning ConnectionWarning your and their pings, shown while one makes rollback likely
---@field note Label how challenges work
---@field isClosed boolean whether a back took it away
---@overload fun(netClient: NetClient, localPlayer: Player, lobbyData: PersonalizedLobbyDataV2, publicId: PublicPlayerID): ChallengeOverlay
local ChallengeOverlay = class(
---@param self ChallengeOverlay
---@param netClient NetClient
---@param localPlayer Player
---@param lobbyData PersonalizedLobbyDataV2
---@param publicId PublicPlayerID
function(self, netClient, localPlayer, lobbyData, publicId)
  self.netClient = netClient
  self.localPlayer = localPlayer
  self.publicId = publicId
  self.playerName = lobbyData.players[publicId].name
  self.isClosed = false
  self:setLayoutRule("floating", Layout.floatAt("leftTop"))
  self:setLayoutRule("padding", OverlayContainer.CONTENT_ROOM)

  self.card = ui.MenuCard({})
  self.card:setLayoutRule("sizing", {horizontal = Layout.grow(nil, CARD_MOST_WIDTH), vertical = Layout.FIT})
  self.card:setLayoutRule("padding", CARD_PADDING)
  self.card:setLayoutRule("childGap", CARD_GAP)
  self.card:addChild(self:createHeader(lobbyData.players[publicId]))
  self.menu = ui.Menu({menuItems = {}, supportsBackButton = false,
                       layoutRules = {sizing = {horizontal = Layout.GROW}, childGap = MODE_ROW_GAP}})
  self.card:addChild(self.menu)
  self.connectionWarning = ui.ConnectionWarning({
    layoutRules = {sizing = {horizontal = Layout.GROW}},
    players = {
      {publicId = localPlayer.publicId, name = localPlayer.name},
      {publicId = publicId, name = self.playerName},
    },
  })
  self.connectionWarning:setHiddenAndFloating(true)
  self.note = ui.MenuCard.createParagraph({text = "lb_challenge_note", replacements = {self.playerName},
                                           paddingTop = NOTE_ROOM_ABOVE})
  self:showLobby(lobbyData)
  self:setContent(self.card)
  -- a tap outside the card takes it away as a back does
  self.onClose = function()
    self:cancel()
  end
end, OverlayContainer, "ChallengeOverlay")

-- Returns the row over the modes: the back arrow, the player's name, and the picture of their league with their rating over it
---@param player LobbyPlayer
---@return UiElement
function ChallengeOverlay:createHeader(player)
  local header = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW}, childGap = HEADER_GAP,
                                              childAlignment = Layout.CENTER_VERTICALLY}})
  self.backButton = ui.RoundIconButton({image = GAME.theme:loadMenuImage("icons/back"), onClick = function()
    self:cancel()
  end})
  header:addChild(self.backButton)
  self.nameLabel = ui.MenuCard.createTextHeading({text = player.name, translate = false})
  self.nameLabel:setLayoutRule("sizing", {horizontal = Layout.GROW})
  header:addChild(self.nameLabel)
  local versusRating = player.player:getRating(GameModes.IDs.TWO_PLAYER_VS)
  if versusRating then
    local rating = versusRating.rating
    local leagueName = self.netClient:getLeagueName(rating)
    local picture = nil
    if leagueName then
      picture = GAME.theme:loadLeaguePicture(leagueName)
    end
    local pictureRoom = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(LEAGUE_PICTURE_SIZE, LEAGUE_PICTURE_SIZE)}})
    if picture then
      local leaguePicture = ui.ImageContainer({image = picture,
                                              layoutRules = {sizing = Layout.fixedSize(LEAGUE_PICTURE_SIZE, LEAGUE_PICTURE_SIZE)}})
      self.leaguePicture = leaguePicture
      pictureRoom = leaguePicture
    end
    local ratingCaption = ui.LeagueRatingCaption({rating = rating, leagueName = leagueName, fontSize = RATING_FONT_SIZE})
    self.ratingCaption = ratingCaption
    pictureRoom:addChild(ratingCaption)
    header:addChild(pictureRoom)
  end
  return header
end

-- Returns the row of a mode: what it is, and what picking it does, which depends on who challenged whom to it
---@param lobbyData PersonalizedLobbyDataV2
---@param mode table
---@return ButtonMenuItem
function ChallengeOverlay:createModeRow(lobbyData, mode)
  local isChallenged = isStanding(lobbyData.incomingChallenges, self.publicId, mode.gameModeId)
  local isProposing = isStanding(lobbyData.outgoingChallenges, self.publicId, mode.gameModeId)
  local options = {icon = mode.icon, title = loc(mode.title), subtitle = loc(mode.description), translate = false,
                   textSizes = MODE_ROW_TEXT_SIZES, wrapsSubtitle = true}
  local badge = {value = loc("lb_challenge"), isAction = true}
  if isChallenged then
    options.subtitle = loc("lb_challenged_you", self.playerName)
    options.subtitleColorName = Theme.TEXT_COLOR_NAMES.ACCENT
    badge.value = loc("lb_accept")
    badge.isHighlighted = true
  elseif isProposing then
    options.subtitle = loc("lb_waiting_for", self.playerName)
    badge.value = loc("lb_cancel")
    badge.isDashed = true
  end
  local row = ui.ButtonMenuItem(options, function(row)
    row:playValidationSfx()
    if isProposing and not isChallenged then
      self.netClient:withdrawChallengeForId(self.publicId, mode.gameModeId)
    else
      self.netClient:useModernStyle(self.localPlayer)
      self.netClient:challengePlayerById(self.publicId, mode.gameModeId)
    end
  end)
  row:addBadge(badge)
  row:setLayoutRule("sizing", MODE_ROW_SIZING)
  return row
end

-- Shows the modes as the lobby has the challenges between you and the player, keeping the selection where it was, with the
-- pings and the note under them, so they scroll with the modes on a screen too short for them all
---@param lobbyData PersonalizedLobbyDataV2
function ChallengeOverlay:showLobby(lobbyData)
  local rows = {}
  for i, mode in ipairs(CHALLENGE_MODES) do
    rows[i] = self:createModeRow(lobbyData, mode)
  end
  self.menu:setMenuItems(rows, math.min(self.menu.selectedIndex, #rows))
  for _, element in ipairs({self.connectionWarning, self.note}) do
    element:detach()
    self.menu:addChild(element)
  end
end

-- Puts the card over the screen and gives it the presses of the menus
---@param screen UiElement the root of the lobby's scene
function ChallengeOverlay:show(screen)
  self:showOver(screen, self.menu)
end

-- Shows the pings only while they make rollback likely, so they take no room otherwise
---@param dt number
function ChallengeOverlay:updateSelf(dt)
  local isWarning = self.connectionWarning:isWarning()
  if isWarning ~= self.connectionWarning.isVisible then
    self.connectionWarning:setHiddenAndFloating(not isWarning)
  end
end

-- A back takes the card away; it uses every press the modes leave, so nothing under it acts while it shows
---@param inputSource InputSource
---@param dt number
---@return boolean
function ChallengeOverlay:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.BACK) then
    self:cancel()
  end
  return true
end

-- Takes the card away with the cancel sound, as the player asked
function ChallengeOverlay:cancel()
  if not self.isClosed then
    self:takeAway()
    self.menu:playCancelSfx()
  end
end

-- Takes the card away without a sound, as the lobby does when the player went into a room or left
function ChallengeOverlay:takeAway()
  if not self.isClosed then
    self.isClosed = true
    self:dismiss()
  end
end

return ChallengeOverlay
