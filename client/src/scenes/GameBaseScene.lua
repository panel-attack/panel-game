local class = require("common.lib.class")
local Scene = require("client.src.scenes.Scene")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local logger = require("common.lib.logger")
local analytics = require("client.src.analytics")
local input = require("client.src.inputManager")
local tableUtils = require("common.lib.tableUtils")
local consts = require("common.engine.consts")
local StageLoader = require("client.src.mods.StageLoader")
local Stage = require("client.src.mods.Stage")
local ModController = require("client.src.mods.ModController")
local SoundController = require("client.src.music.SoundController")
local SceneAnimation = require("client.src.graphics.SceneAnimation")
local UpdatingImage = require("client.src.graphics.UpdatingImage")
local prof = require("common.lib.zoneProfiler")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local FileUtils = require("client.src.FileUtils")
local ClientStack = require("client.src.ClientStack")
local DebugSettings = require("client.src.debug.DebugSettings")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local LobbyScene = require("client.src.scenes.LobbyScene")
local MatchHUD = require("client.src.scenes.components.MatchHUD")
local PauseScreen = require("client.src.scenes.components.PauseScreen")

local LEAVE_HINT_SECONDS = 3
local PAUSE_MENU_SIZING = {horizontal = Layout.grow(0, ui.MenuItem.WIDTH)}
local SECONDS_BEFORE_BACK_LEAVES = 2

-- Scene template for running any type of game instance (endless, vs-self, replays, etc.)
---@class GameBaseScene : Scene
---@field saveReplay boolean
---@field text string?
---@field pauseState table
---@field minDisplayTime number
---@field maxDisplayTime number
---@field gameOverStartTime number?
---@field holdToContinue boolean if the game over screen requires holding a button instead of pressing it
---@field fadeOutMusicOnGameOver boolean
---@field frameInfo table
---@field droppedFrameCount integer
---@field lastPlayTime number? the love.timer time a local player was last still in the match
---@field match ClientMatch
---@field matchHUD MatchHUD? over the match, drawn below the theme's foreground overlay
---@field customDraw (fun(self: GameBaseScene))?
---@field stage Stage
---@field stageBackground SceneAnimation the stage's animation, drawing its background image when it has none
---@field stageTrack StageTrack?
---@field leaveWarning string? localization key of a warning the pause menu shows before leaving the game
---@field pauseScreen PauseScreen covers the scene while the match is paused
---@field pauseMenu Menu
---@field pauseMenuItems MenuItem[]
---@field leaveHintSecondsLeft number how much longer a player watching the match is shown how to leave it
---@field tapHint fun(action: HintAction) does what the tapped hint names
local GameBaseScene = class(
---@param self GameBaseScene
  function (self, sceneParams)
    self.saveReplay = true
    self.pauseState = {
      musicWasPlaying = false
    }

    self.minDisplayTime = 1 -- the minimum amount of seconds the game over screen will be displayed for
    self.maxDisplayTime = -1 -- the maximum amount of seconds the game over screen will be displayed for, -1 means no max time
    self.gameOverStartTime = nil -- timestamp for when game over screen was first displayed
    self.holdToContinue = false
    self.fadeOutMusicOnGameOver = true

    self.frameInfo = {
      frameCount = nil,
      startTime = nil,
      currentTime = nil,
      expectedFrameCount = nil
    }
    self.droppedFrameCount = 0

    self.match = sceneParams.match
    self.leaveWarning = sceneParams.leaveWarning
    self.hasCompactHints = true
    self.leaveHintSecondsLeft = 0
    self.tapHint = function(action)
      self:doHintAction(action)
    end
  end,
  Scene
)

GameBaseScene.name = "GameBaseScene"

-- seconds a button has to be held to leave the game over screen when holdToContinue is active
GameBaseScene.HOLD_TO_CONTINUE_DURATION = 0.5

-- begin abstract functions

-- Game mode specific game state setup
-- Called during load()
function GameBaseScene:customLoad() end

-- Game mode specific behavior for leaving the game
-- called during runGame()
function GameBaseScene:abortGame() end

-- Game mode specific behavior for running the game
-- called during runGame()
function GameBaseScene:customRun() end

-- Game mode specific state setup for a game over
-- called during setupGameOver()
function GameBaseScene:customGameOverSetup() end

-- Game mode specific pause menu items, shown between resume and leave
-- called during load()
---@return MenuItem[]
function GameBaseScene:customPauseMenuItems()
  return {}
end

-- end abstract functions

-- returns "stage" or "character" depending on which should be used according to the config.use_music_from setting
function GameBaseScene:getPreferredMusicSourceType()
  if config.use_music_from == "stage" or config.use_music_from == "characters" then
    return config.use_music_from
  end

  local percent = math.random(1, 4)
  if config.use_music_from == "either" then
    return (percent <= 2 and "stage" or "characters")
  elseif config.use_music_from == "often_stage" then
    return (percent == 1 and "characters" or "stage")
  else
    return (percent == 1 and "stage" or "characters")
  end
end

-- returns the stage or character that is used as the music source
-- returns nil in case none of them has music
function GameBaseScene:pickMusicSource()
  local character = self.match:getWinningPlayerCharacter()
  local stageHasMusic = self.stage.musics and self.stage.musics["normal_music"]
  local characterHasMusic = character and character.musics and character.musics["normal_music"]
  local preferredMusicSourceType = self:getPreferredMusicSourceType()

  if not stageHasMusic and not characterHasMusic then
    if GAME.theme.defaultStage and GAME.theme.defaultStage.hasMusic then
      return GAME.theme.defaultStage
    else
      return nil
    end
  elseif preferredMusicSourceType == "stage" or not characterHasMusic then
    if stageHasMusic then
      return self.stage
    elseif GAME.theme.defaultStage and GAME.theme.defaultStage.hasMusic then
      return GAME.theme.defaultStage
    else
      return nil
    end
  else
    return character
  end
end

-- Returns the stage track the game plays from its countdown's end: that of the character or stage its music comes from
---@return StageTrack? stageTrack
function GameBaseScene:getStageTrack()
  local musicSource = self:pickMusicSource()
  if musicSource then
    return musicSource.stageTrack
  end
end

-- Returns whether the game's stage track plays, which goes on whatever the game's music names
---@return boolean
function GameBaseScene:isPlayingOwnTrack()
  local stageTrack = self.stageTrack
  return stageTrack ~= nil and stageTrack:isPlaying()
end

-- unlike regular asset load, this function connects the used assets to the match so they cannot be unloaded
function GameBaseScene:loadAssets(match)
  for i, stack in ipairs(match.stacks) do
    logger.debug("Force loading character " .. stack.character.id .. " as part of GameBaseScene:load")
    ModController:loadModFor(stack.character, stack, true)
    stack.character:register(match)
  end

  if not match.stageId then
    logger.debug("Match has somehow no stageId at GameBaseScene:load()")
    match.stageId = StageLoader.fullyResolveStageSelection(match.stageId)
  end
  local stage = stages[match.stageId]
  if stage.fullyLoaded then
    logger.debug("Match stage " .. stage.id .. " already fully loaded in GameBaseScene:load()")
    stage:register(match)
  else
    logger.debug("Force loading stage " .. stage.id .. " as part of GameBaseScene:load")
    ModController:loadModFor(stage, match, true)
  end
end

function GameBaseScene:initializeFrameInfo()
  self.frameInfo.startTime = nil
  self.frameInfo.frameCount = 0
  self.droppedFrameCount = 0
end

function GameBaseScene:load()
  self:loadAssets(self.match)
  self.match:connectSignal("matchEnded", self, self.genericOnMatchEnded)
  self.match:connectSignal("dangerMusicChanged", self, self.changeMusic)
  self.match:connectSignal("countdownEnded", self, self.onGameStart)

  self.stage = stages[self.match.stageId]
  self:loadStageBackground()
  self.stageTrack = self:getStageTrack()

  leftover_time = 1 / 120

  self:initializeFrameInfo()

  self:customLoad()

  self:createMatchHUD()
  self:createPauseScreen()
end

-- Creates what is over and around the stacks, which are in their places by now
function GameBaseScene:createMatchHUD()
  local stackHUDs = {}
  for i, stack in ipairs(self.match.stacks) do
    stackHUDs[i] = ui.StackHUD({stack = stack})
    self:addStackParts(stackHUDs[i])
  end
  local matchHUD = MatchHUD({match = self.match, showsTime = self:isTimeShown(), stackHUDs = stackHUDs})
  if self:isCommunityShown() then
    matchHUD:addSpectators()
    matchHUD:addCommunityMessage()
  end
  self.matchHUD = matchHUD
end

-- Creates them again, with the pictures the theme has now
function GameBaseScene:onThemeReloaded()
  self:createMatchHUD()
end

-- Adds what this kind of match shows around a stack
---@param stackHUD StackHUD
function GameBaseScene:addStackParts(stackHUD)
  stackHUD:addProgress()
  if config.show_ingame_infos then
    stackHUD:addMultibar()
  end
  if stackHUD.stack.player then
    stackHUD:addRating()
  end
  stackHUD:addLevel()
  stackHUD:addStatistics()
end

-- Creates the pause screen with its menu, shown while the match is paused
function GameBaseScene:createPauseScreen()
  self.pauseMenuItems = {
    ui.ButtonMenuItem({title = "pause_resume", leastWidth = 0}, function()
      self:resume()
    end),
  }
  tableUtils.appendToList(self.pauseMenuItems, self:customPauseMenuItems())
  self.pauseMenuItems[#self.pauseMenuItems + 1] = ui.ButtonMenuItem({title = "leave", leastWidth = 0}, function()
    if self.leaveWarning then
      self:showLeaveWarning()
    else
      self:leaveGame()
    end
  end)

  self.pauseMenu = ui.Menu({
    menuItems = self.pauseMenuItems,
    layoutRules = {sizing = PAUSE_MENU_SIZING}
  })
  self:addPauseScreen(PauseScreen({menu = self.pauseMenu}))
end

-- Shows the pause heading over the pause menu, in place of the leave warning if that is shown
---@param selectedIndex integer the index of the item selected
function GameBaseScene:showPauseMenu(selectedIndex)
  self.pauseScreen:setHeading("pause")
  self.pauseMenu:setMenuItems(self.pauseMenuItems, selectedIndex)
end

-- Puts the pause screen over what the scene shows, visible whenever the match is paused
---@param pauseScreen PauseScreen
function GameBaseScene:addPauseScreen(pauseScreen)
  self.pauseScreen = pauseScreen
  self.uiRoot:addChild(pauseScreen)
  pauseScreen:setVisibility(self.match.isPaused)
  self.match:connectSignal("pauseChanged", pauseScreen, function(shownPauseScreen, match)
    shownPauseScreen:setVisibility(match.isPaused)
    self:tellHintsChanged()
  end)
end

-- Aborts the match and leaves the game scene
function GameBaseScene:leaveGame()
  self:playCancelSfx()
  self.match:abort()
  self:startNextScene()
end

-- Replaces the pause heading with the leave warning and the pause menu with a choice between leaving and going back to it
function GameBaseScene:showLeaveWarning()
  self:playValidationSfx()
  self.pauseScreen:setHeading("warning", self.leaveWarning)
  self.pauseMenu:setMenuItems({
    ui.ButtonMenuItem({title = "leave", leastWidth = 0}, function()
      self:leaveGame()
    end),
    ui.ButtonMenuItem({title = "back", leastWidth = 0}, function()
      self:playCancelSfx()
      self:showPauseMenu(#self.pauseMenuItems)
    end),
  })
  self.pauseMenu:setSelectedIndex(2)
end

-- Pauses the match and shows the pause menu, which the any-player source is then on
function GameBaseScene:pause()
  self.match:togglePause()
  self:showPauseMenu(1)
  self.uiRoot:focusChild(self.pauseMenu, InputSource.anyPlayer)

  local stageTrack = self.stageTrack
  if stageTrack then
    self.pauseState.musicWasPlaying = stageTrack:isPlaying()
    SoundController:pauseMusic()
  end
  self:playValidationSfx()
end

-- Resumes the paused match and its music
function GameBaseScene:resume()
  self:playValidationSfx()
  self.pauseMenu:resignFocus(InputSource.anyPlayer)
  self.match:togglePause()
  if self.stageTrack and self.pauseState.musicWasPlaying then
    SoundController:playMusic(self.stageTrack)
  end
  self:initializeFrameInfo()
end

-- Pauses a match that can pause while the player can't play it: the game's window isn't the focused one or an overlay is open
function GameBaseScene:pauseIfUnattended()
  local isUnattended = not GAME.focused or GAME.overlayStack:isOpen()
  if isUnattended and not self.match.isPaused and self.match.supportsPause then
    self:pause()
  end
end

-- Returns if the local player went out so recently that a press may still be meant for their stack
---@return boolean
function GameBaseScene:hasJustPlayed()
  return self.lastPlayTime ~= nil and love.timer.getTime() - self.lastPlayTime < SECONDS_BEFORE_BACK_LEAVES
end

-- Start pauses the match and resumes it, and a back leaves a match that is only watched
---@param inputSource InputSource
---@param dt number
---@return boolean
function GameBaseScene:handlePress(inputSource, dt)
  if self.match.ended then
    return false
  end
  if self.match:isOnlyWatched() and not self:hasJustPlayed() and inputSource:isPressed(UIKeyPress.BACK) then
    self:leaveWatchedMatch()
    return true
  end
  if self.match.supportsPause and inputSource:isPressed(UIKeyPress.PAUSE) then
    if self.match.isPaused then
      self:resume()
    else
      self:pause()
    end
    return true
  end
  return false
end

-- Returns what the player can do in the match: nothing once it has ended, as the game over text says how to go on
---@return HintAction[]
function GameBaseScene:getHintActions()
  local match = self.match
  if match.ended then
    return {}
  elseif match.isPaused then
    return self:isPlayedByTouch() and {} or {"resume", "open"}
  elseif match:isOnlyWatched() then
    return self.leaveHintSecondsLeft > 0 and {"leaveMatch"} or {}
  end
  return match.supportsPause and {"pause"} or {}
end

-- Returns whether a local player plays by touch, or the player watching a match touched the screen last
---@return boolean
function GameBaseScene:isPlayedByTouch()
  if self.match:isOnlyWatched() then
    return input.lastDeviceType == "touch"
  end
  return tableUtils.trueForAny(self.match.players, function(player)
    return player:isLocalTouchPlayer()
  end)
end

---@return fun(action: HintAction)?
function GameBaseScene:getHintTapHandler()
  if self:isPlayedByTouch() then
    return self.tapHint
  end
end

-- Does what the key or button of the hint does
---@param action HintAction
function GameBaseScene:doHintAction(action)
  if action == "pause" then
    self:pause()
  elseif action == "leaveMatch" then
    self:leaveWatchedMatch()
  end
end

-- Returns whether any key, button or touch started this frame
---@return boolean
local function isAnythingPressed()
  return InputSource.anyPlayer:isAnyPressed() or tableUtils.length(input.mouse.isDown) > 0
end

-- Shows a player watching a match how to leave for a few seconds after each press, so it isn't over the match all the time
---@param dt number seconds since the last update
function GameBaseScene:updateLeaveHint(dt)
  if not self.match:isOnlyWatched() then
    return
  end
  if isAnythingPressed() then
    self.leaveHintSecondsLeft = LEAVE_HINT_SECONDS
    self:tellHintsChanged()
  elseif self.leaveHintSecondsLeft > 0 then
    self.leaveHintSecondsLeft = self.leaveHintSecondsLeft - dt
    if self.leaveHintSecondsLeft <= 0 then
      self:tellHintsChanged()
    end
  end
end

-- Aborts the match the scene only watches and goes back to the lobby
function GameBaseScene:leaveWatchedMatch()
  self.hasLeftWatchedMatch = true
  self:playCancelSfx()
  local room = GAME.netClient:isConnected() and GAME.battleRoom
  if room then
    -- the room is closing rather than going back to character select, so its matchEnded callback must not
    -- let go of the match before shutdown deinits it
    self.match:disconnectSignal("matchEnded", room)
  end
  self.match:abort()
  if room then
    room:shutdown()
  end
  GAME.navigationStack:popToLowest(LobbyScene)
end

function GameBaseScene:setupGameOver()
  self.gameOverStartTime = love.timer.getTime()
  self.minDisplayTime = 1 -- the minimum amount of seconds the game over screen will be displayed for
  self.maxDisplayTime = -1
  -- with multiple local players, one player mashing buttons could skip the screen before the other saw their stats
  self.holdToContinue = tableUtils.count(self.match.players, function(p) return p.isLocal and p.human end) >= 2

  if self.fadeOutMusicOnGameOver then
    SoundController:fadeOutActiveTrack(3)
  end

  local winners = self.match:getWinners()
  if self.text == nil then
    if #self.match.players == 1 then
      self.text = loc("pl_gameover")
    elseif #winners == 1 then
      self.text = loc("ss_p_wins", winners[1].name)
    else
      self.text = loc("ss_draw")
    end
  end
  
  self:customGameOverSetup()
  self:tellHintsChanged()
end

function GameBaseScene:runGameOver()
  local displayTime = love.timer.getTime() - self.gameOverStartTime

  self.match:run()

  local keyPressed = self:readyToProceedToNextScene()

  if ((displayTime >= self.maxDisplayTime and self.maxDisplayTime ~= -1) or (displayTime >= self.minDisplayTime and keyPressed)) then
    self:playValidationSfx()
    -- the button used to leave is likely still held, so the next scene should not act on it until it is released
    input:ignoreHeldKeysUntilReleased()
    collectgarbage("collect")
    collectgarbage("collect")
    self:startNextScene()
  end
end

---@return boolean # true if the player input indicates the game over screen should be left
function GameBaseScene:readyToProceedToNextScene()
  if self.holdToContinue then
    return self:getHoldToContinueProgress() >= 1
  end
  return isAnythingPressed()
end

-- Returns how far the longest held button is towards leaving the game over screen
-- Only buttons that started being held after the game over screen appeared are considered
---@return number # progress between 0 and 1
function GameBaseScene:getHoldToContinueProgress()
  if not self.gameOverStartTime then
    return 0
  end

  local displayTime = love.timer.getTime() - self.gameOverStartTime
  local longestHold = math.max(InputSource.anyPlayer:longestHeldKeysSeconds(displayTime),
                               InputSource.longestHeldSeconds(input.mouse.isPressed, displayTime))

  return math.min(longestHold / GameBaseScene.HOLD_TO_CONTINUE_DURATION, 1)
end

function GameBaseScene:startNextScene()
  -- match:deinit is the responsibility of the one switching out of the game scene
  GAME.navigationStack:pop(nil, function() self.match:deinit() end)
end

function GameBaseScene:runGame(dt)
  if self.match:isWaitingToBegin() then
    return
  end

  self:pauseIfUnattended()

  if self.frameInfo.startTime == nil then
    self.frameInfo.startTime = love.timer.getTime()
  end

  local framesRun = 0
  self.frameInfo.currentTime = love.timer.getTime()
  if not self.match:isOnlyWatched() then
    self.lastPlayTime = self.frameInfo.currentTime
  end
  self.frameInfo.expectedFrameCount = math.ceil((self.frameInfo.currentTime - self.frameInfo.startTime) * 60)
  repeat
    prof.push("Match:run")
    self.frameInfo.frameCount = self.frameInfo.frameCount + 1
    framesRun = framesRun + 1
    self.match:run()
    prof.pop("Match:run")
  until (self.frameInfo.frameCount >= self.frameInfo.expectedFrameCount)
  self.droppedFrameCount = self.droppedFrameCount + (framesRun - 1)

  self:customRun()
end

function GameBaseScene:musicCanChange()
  -- technically this condition shouldn't keep music from changing, just from actually playing above 0% volume
  -- this may become a use case when users can change volume from any scene in the game
  if GAME.muteSound then
    return false
  end

  if self.match.isPaused then
    return false
  end

  if tableUtils.trueForAny(self.match.stacks, ClientStack.isCatchingUp) then
    return false
  end

  if self.match.engine.doCountdown and self.match.engine.clock < (consts.COUNTDOWN_START + consts.COUNTDOWN_LENGTH) then
    return false
  end

  if self.match.ended then
    return false
  end

  return true
end

function GameBaseScene:onGameStart()
  if self.stageTrack then
    SoundController:playMusic(self.stageTrack)
  end
end

function GameBaseScene:changeMusic(useDangerMusic)
  local stageTrack = self.stageTrack
  if stageTrack and self:musicCanChange() then
    stageTrack:changeMusic(useDangerMusic)
  end
end

-- Loads the stage's animation, or its background image when it has none
function GameBaseScene:loadStageBackground()
  local image = UpdatingImage(self.stage.images.background, false, 0, 0, consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  self.stageBackground = SceneAnimation(Stage.ANIMATED_BACKGROUND_FILE, self.stage.path, self.animator, image)
end

-- Plays the stage's background on the scene's animator and advances it, see Scene.updateAnimations, and brings what is written
-- over the match up to date
---@param dt number seconds since the last update
function GameBaseScene:updateAnimations(dt)
  local matchHUD = self.matchHUD
  if matchHUD then
    matchHUD:update(dt)
    matchHUD:layOut()
  end
  self.stageBackground:play(self.animator)
  Scene.updateAnimations(self, dt)
end

function GameBaseScene:update(dt)
  if self.hasLeftWatchedMatch then
    return
  end
  if self.match.ended then
    self:runGameOver()
  else
    self:updateLeaveHint(dt)
    self:runGame(dt)
  end
end

function GameBaseScene:draw()
  if not self.match.isPaused or self.match.renderDuringPause then
    prof.push("GameBaseScene:draw")
    self:drawBackground()
    prof.push("Match:render")
    self.match:render()
    prof.pop("Match:render")
    prof.push("GameBaseScene:drawHUD")
    self:drawHUD()
    self:drawEndGameText()
    prof.pop("GameBaseScene:drawHUD")
    local customDraw = self.customDraw
    if customDraw then
      customDraw(self)
    end
    self:drawForegroundOverlay()
    prof.pop("GameBaseScene:draw")
  end

  self.uiRoot:draw()

  if config.show_fps then
    GraphicsUtil.printf("Dropped Frames: " .. self.droppedFrameCount, 1, 12)
  end
end

-- Draws the stage's animation, or its background image when it has none
function GameBaseScene:drawStageBackground()
  GraphicsUtil.drawBackgroundCovering(self.stageBackground)
end

function GameBaseScene:drawBackground()
  self:drawStageBackground()
  local backgroundOverlay = themes[config.theme].images.bg_overlay
  if backgroundOverlay then
    GraphicsUtil.drawBackgroundCovering(backgroundOverlay)
  end
end

function GameBaseScene:drawForegroundOverlay()
  local foregroundOverlay = themes[config.theme].images.fg_overlay
  if foregroundOverlay then
    GraphicsUtil.drawBackgroundCovering(foregroundOverlay)
  end
end

function GameBaseScene:drawHUD()
  local matchHUD = self.matchHUD
  if matchHUD then
    matchHUD:draw()
  end
end

function GameBaseScene:drawEndGameText()
  if self.match.ended then

    local message = self.text
    if message == nil then
      message = ""
    end

    local gameOverPosition = themes[config.theme].gameover_text_Pos
    local font = GraphicsUtil.getGlobalFont()
    local padding = 4
    local continueText = loc(self.holdToContinue and "hold_continue_button" or "continue_button")
    local maxWidth = math.max(font:getWidth(message), font:getWidth(continueText))
    local height = font:getHeight() * 2 + 3*padding
    local drawY = gameOverPosition[2]
    local continueY = drawY + padding + font:getHeight() + padding

    GraphicsUtil.drawRectangle("fill", gameOverPosition[1] - maxWidth/2 - padding, drawY, maxWidth + 2*padding, height, 0, 0, 0, 0.8)

    if self.holdToContinue then
      local progress = self:getHoldToContinueProgress()
      if progress > 0 then
        local barWidth = font:getWidth(continueText) * progress
        GraphicsUtil.drawRectangle("fill", gameOverPosition[1] - font:getWidth(continueText)/2, continueY, barWidth, font:getHeight(),
                                   1, 1, 1, 0.4)
      end
    end

    GraphicsUtil.print(message, gameOverPosition[1] - font:getWidth(message)/2, drawY + padding)
    GraphicsUtil.print(continueText, gameOverPosition[1] - font:getWidth(continueText)/2, continueY)
  end
end

---@param match ClientMatch
function GameBaseScene:genericOnMatchEnded(match)
  GAME.lastFinishedMatchReplay = match.replay
  self:setupGameOver()
  local localPlayer = tableUtils.first(match.players, function(player) return player.isLocal end)
  if localPlayer then
    analytics.game_ends(match:getStackOfPlayer(localPlayer).analytic)
  end

  if self.saveReplay then
    FileUtils.saveReplay(match.replay)
  end
end

-- Override this method in subclasses to leave out the time
---@return boolean
function GameBaseScene:isTimeShown()
  return true
end

-- Returns if the match shows who watches it and where to meet other players
---@return boolean
function GameBaseScene:isCommunityShown()
  return true
end

-- Override this method in subclasses to disable taunt sounds
function GameBaseScene:shouldDisableTauntSounds()
  return false
end

return GameBaseScene
