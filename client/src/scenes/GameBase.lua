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
local MatchRules = require("common.data.MatchRules")
local DebugSettings = require("client.src.debug.DebugSettings")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")

-- Scene template for running any type of game instance (endless, vs-self, replays, etc.)
---@class GameBase : Scene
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
---@field match ClientMatch
---@field customDraw fun()?
---@field stage Stage
---@field stageBackground SceneAnimation the stage's animation, drawing its background image when it has none
---@field stageTrack StageTrack?
---@field leaveWarning string? localization key of a warning the pause menu shows before leaving the game
---@field pauseTitle string localization key of the heading drawn while paused
---@field pauseSubtitle string localization key of the smaller line under the pause heading
---@field pauseMenu Menu
---@field pauseMenuItems MenuItem[]
local GameBase = class(
---@param self GameBase
  function (self, sceneParams)
    self.saveReplay = true

    -- set in load
    self.text = nil
    self.keepMusic = false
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
    self.pauseTitle = "pause"
    self.pauseSubtitle = "pl_pause_help"
  end,
  Scene
)

GameBase.name = "GameBase"

-- seconds a button has to be held to leave the game over screen when holdToContinue is active
GameBase.HOLD_TO_CONTINUE_DURATION = 0.5

-- begin abstract functions

-- Game mode specific game state setup
-- Called during load()
function GameBase:customLoad() end

-- Game mode specific behavior for leaving the game
-- called during runGame()
function GameBase:abortGame() end

-- Game mode specific behavior for running the game
-- called during runGame()
function GameBase:customRun() end

-- Game mode specific state setup for a game over
-- called during setupGameOver()
function GameBase:customGameOverSetup() end

-- Game mode specific pause menu items, shown between resume and back
-- called during load()
---@return MenuItem[]
function GameBase:customPauseMenuItems()
  return {}
end

-- end abstract functions

-- returns "stage" or "character" depending on which should be used according to the config.use_music_from setting
function GameBase:getPreferredMusicSourceType()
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
function GameBase:pickMusicSource()
  local character = self.match:getWinningPlayerCharacter()
  local stageHasMusic = self.stage.musics and self.stage.musics["normal_music"]
  local characterHasMusic = character and character.musics and character.musics["normal_music"]
  local preferredMusicSourceType = self:getPreferredMusicSourceType()

  if not stageHasMusic and not characterHasMusic then
    -- fallback to default stage music if possible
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
  else --if preferredMusicSourceType == "characters" and characterHasMusic then
    return character
  end
end

---@return StageTrack? stageTrack
function GameBase:getStageTrack()
  -- the active track could be a regular Music instead of a StageTrack; checking for changeMusic assures it to be a StageTrack (or having the interface of one)
  if self.keepMusic and SoundController.activeTrack and SoundController.activeTrack.changeMusic and SoundController.activeTrack:isPlaying() then
    return SoundController.activeTrack
  else
    local musicSource = self:pickMusicSource()
    if musicSource then
      return musicSource.stageTrack
    end
  end
end

-- unlike regular asset load, this function connects the used assets to the match so they cannot be unloaded
function GameBase:loadAssets(match)
  for i, stack in ipairs(match.stacks) do
    logger.debug("Force loading character " .. stack.character.id .. " as part of GameBase:load")
    ModController:loadModFor(stack.character, stack, true)
    stack.character:register(match)
  end

  if not match.stageId then
    logger.debug("Match has somehow no stageId at GameBase:load()")
    match.stageId = StageLoader.fullyResolveStageSelection(match.stageId)
  end
  local stage = stages[match.stageId]
  if stage.fullyLoaded then
    logger.debug("Match stage " .. stage.id .. " already fully loaded in GameBase:load()")
    stage:register(match)
  else
    logger.debug("Force loading stage " .. stage.id .. " as part of GameBase:load")
    ModController:loadModFor(stage, match, true)
  end
end

function GameBase:initializeFrameInfo()
  self.frameInfo.startTime = nil
  self.frameInfo.frameCount = 0
  self.droppedFrameCount = 0
end

function GameBase:load()
  self:loadAssets(self.match)
  self.match:connectSignal("matchEnded", self, self.genericOnMatchEnded)
  self.match:connectSignal("dangerMusicChanged", self, self.changeMusic)
  self.match:connectSignal("countdownEnded", self, self.onGameStart)

  self.stage = stages[self.match.stageId]
  self:loadStageBackground()
  self.stageTrack = self:getStageTrack()

  self:createPauseMenu()

  leftover_time = 1 / 120

  self:initializeFrameInfo()

  self:customLoad()
end

-- Creates the pause menu, hidden until the game is paused
function GameBase:createPauseMenu()
  self.pauseMenuItems = {
    ui.MenuItem.createButtonMenuItem("pause_resume", nil, true, function()
      self:playValidationSfx()
      self.pauseMenu:setVisibility(false)
      self.pauseMenu:resignFocus(InputSource.anyPlayer)
      self.match:togglePause()
      if self.stageTrack and self.pauseState.musicWasPlaying then
        SoundController:playMusic(self.stageTrack)
      end
      self:initializeFrameInfo()
    end),
  }
  tableUtils.appendToList(self.pauseMenuItems, self:customPauseMenuItems())
  if self.leaveWarning then
    self.pauseMenuItems[#self.pauseMenuItems + 1] = ui.MenuItem.createButtonMenuItem("leave", nil, true, function()
      self:showLeaveWarning()
    end)
  else
    self.pauseMenuItems[#self.pauseMenuItems + 1] = ui.MenuItem.createButtonMenuItem("back", nil, true, function()
      self:leaveGame()
    end)
  end

  self.pauseMenu = ui.Menu({
    menuItems = self.pauseMenuItems,
    layoutRules = {
      sizing = {vertical = Layout.fixed(200)},
      floating = Layout.floatAt("centerCenter")
    }
  })
  self.pauseMenu:setVisibility(false)
  self.uiRoot:addChild(self.pauseMenu)
end

-- Aborts the match and leaves the game scene
function GameBase:leaveGame()
  self:playCancelSfx()
  self.match:abort()
  self:startNextScene()
end

-- Replaces the pause heading with the leave warning and the pause menu with a choice between leaving and going back to it
function GameBase:showLeaveWarning()
  self:playValidationSfx()
  self.pauseTitle = "warning"
  self.pauseSubtitle = self.leaveWarning
  self.pauseMenu:setMenuItems({
    ui.MenuItem.createButtonMenuItem("leave", nil, true, function()
      self:leaveGame()
    end),
    ui.MenuItem.createButtonMenuItem("back", nil, true, function()
      self:playCancelSfx()
      self.pauseTitle = "pause"
      self.pauseSubtitle = "pl_pause_help"
      self.pauseMenu:setMenuItems(self.pauseMenuItems)
      self.pauseMenu:setSelectedIndex(#self.pauseMenuItems)
    end),
  })
  self.pauseMenu:setSelectedIndex(2)
end

-- Pauses the match and shows the pause menu, which the any-player source is then on
function GameBase:pause()
  self.match:togglePause()
  self.pauseMenu:setVisibility(true)
  self.uiRoot:focusChild(self.pauseMenu, InputSource.anyPlayer)

  if self.stageTrack then
    self.pauseState.musicWasPlaying = self.stageTrack:isPlaying()
    SoundController:pauseMusic()
  end
  self:playValidationSfx()
end

-- Pauses a match that can pause when the game's window is no longer the focused one
function GameBase:pauseIfWindowLostFocus()
  if not self.match.isPaused and self.match.supportsPause and not GAME.focused then
    self:pause()
  end
end

-- While the match runs, start pauses it, and a back leaves a match that has no local player
---@param inputSource InputSource
---@param dt number
---@return boolean
function GameBase:handlePress(inputSource, dt)
  if self.match.ended then
    return false
  end
  if not self.match:hasLocalPlayer() and inputSource:isPressed(UIKeyPress.BACK) then
    self:leaveWatchedMatch()
    return true
  end
  if not self.match.isPaused and self.match.supportsPause and inputSource:isPressed(UIKeyPress.PAUSE) then
    self:pause()
    return true
  end
  return false
end

-- Aborts the match the scene only watches and goes back to the lobby
function GameBase:leaveWatchedMatch()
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
  GAME.navigationStack:popToName("Lobby")
end

function GameBase:setupGameOver()
  -- timestamp for when game over screen was first displayed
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
end

function GameBase:runGameOver()
  -- wait()
  local displayTime = love.timer.getTime() - self.gameOverStartTime

  self.match:run()

  -- if conditions are met, leave the game over screen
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
function GameBase:readyToProceedToNextScene()
  if self.holdToContinue then
    return self:getHoldToContinueProgress() >= 1
  end
  return InputSource.anyPlayer:isAnyPressed() or (tableUtils.length(input.mouse.isDown) > 0)
end

-- Returns the longest time any of the keys has been held for, ignoring keys held for longer than maxTime
---@param pressedKeys table<any, number>
---@param maxTime number
---@return number
local function getLongestHeldTime(pressedKeys, maxTime)
  local longestHold = 0
  for _, heldTime in pairs(pressedKeys) do
    if heldTime <= maxTime and heldTime > longestHold then
      longestHold = heldTime
    end
  end
  return longestHold
end

-- Returns how far the longest held button is towards leaving the game over screen
-- Only buttons that started being held after the game over screen appeared are considered
---@return number # progress between 0 and 1
function GameBase:getHoldToContinueProgress()
  if not self.gameOverStartTime then
    return 0
  end

  local displayTime = love.timer.getTime() - self.gameOverStartTime
  local longestHold = math.max(InputSource.anyPlayer:longestHeldKeysSeconds(displayTime),
                               getLongestHeldTime(input.mouse.isPressed, displayTime))

  return math.min(longestHold / GameBase.HOLD_TO_CONTINUE_DURATION, 1)
end

function GameBase:startNextScene()
  -- match:deinit is the responsibility of the one switching out of the game scene
  GAME.navigationStack:pop(nil, function() self.match:deinit() end)
end

function GameBase:runGame(dt)
  self:pauseIfWindowLostFocus()

  if self.frameInfo.startTime == nil then
    self.frameInfo.startTime = love.timer.getTime()
  end

  local framesRun = 0
  self.frameInfo.currentTime = love.timer.getTime()
  self.frameInfo.expectedFrameCount = math.ceil((self.frameInfo.currentTime - self.frameInfo.startTime) * 60)
  repeat
    prof.push("Match:run")--, self.match.clock)
    self.frameInfo.frameCount = self.frameInfo.frameCount + 1
    framesRun = framesRun + 1
    self.match:run()
    prof.pop("Match:run")
  until (self.frameInfo.frameCount >= self.frameInfo.expectedFrameCount)
  self.droppedFrameCount = self.droppedFrameCount + (framesRun - 1)

  self:customRun()
end

function GameBase:musicCanChange()
  -- technically this condition shouldn't keep music from changing, just from actually playing above 0% volume
  -- this may become a use case when users can change volume from any scene in the game
  if GAME.muteSound then
    return false
  end

  if self.match.isPaused then
    return false
  end

  -- someone is still catching up
  if tableUtils.trueForAny(self.match.stacks, ClientStack.isCatchingUp) then
    return false
  end

  -- music waits until countdown is over
  if self.match.engine.doCountdown and self.match.engine.clock < (consts.COUNTDOWN_START + consts.COUNTDOWN_LENGTH) then
    return false
  end

  if self.match.ended then
    return false
  end

  return true
end

function GameBase:onGameStart()
  if self.stageTrack then
    SoundController:playMusic(self.stageTrack)
  end
end

function GameBase:changeMusic(useDangerMusic)
  if self.stageTrack and self:musicCanChange() then
    self.stageTrack:changeMusic(useDangerMusic)
  end
end

-- Loads the stage's animation, or its background image when it has none
function GameBase:loadStageBackground()
  local image = UpdatingImage(self.stage.images.background, false, 0, 0, consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  self.stageBackground = SceneAnimation(Stage.ANIMATED_BACKGROUND_FILE, self.stage.path, self.animator, image)
end

-- Plays the stage's background on the scene's animator and advances it, see Scene.updateAnimations
---@param dt number seconds since the last update
function GameBase:updateAnimations(dt)
  self.stageBackground:play(self.animator)
  Scene.updateAnimations(self, dt)
end

function GameBase:update(dt)
  if self.hasLeftWatchedMatch then
    return
  end
  if self.match.ended then
    self:runGameOver()
  else
    self:runGame(dt)
  end

  self.uiRoot:update(dt)
end

function GameBase:draw()
  if not self.match.isPaused or self.match.renderDuringPause then
    prof.push("GameBase:draw")
    self:drawBackground()
    prof.push("Match:render")
    self.match:render()
    prof.pop("Match:render")
    prof.push("GameBase:drawHUD")
    self:drawHUD()
    self:drawEndGameText()
    prof.pop("GameBase:drawHUD")
    if self.customDraw then
      self:customDraw()
    end
    self:drawForegroundOverlay()
    prof.pop("GameBase:draw")
  end

  if self.match.isPaused then
    self.match:draw_pause(self.pauseTitle, self.pauseSubtitle)
  end
  
  self.uiRoot:draw()

  if config.show_fps then
    GraphicsUtil.printf("Dropped Frames: " .. self.droppedFrameCount, 1, 12)
  end
end

-- Draws the stage's animation, or its background image when it has none
function GameBase:drawStageBackground()
  self.stageBackground:draw()
end

function GameBase:drawBackground()
  self:drawStageBackground()
  local backgroundOverlay = themes[config.theme].images.bg_overlay
  if backgroundOverlay then
    backgroundOverlay:draw()
  end
end

function GameBase:drawForegroundOverlay()
  local foregroundOverlay = themes[config.theme].images.fg_overlay
  if foregroundOverlay then
    foregroundOverlay:draw()
  end
end

function GameBase:drawHUD()
  if not self.match.isPaused then
    for i, stack in ipairs(self.match.stacks) do
      if stack.engine.stackOverConditions[MatchRules.StackOverConditions.SWAPS] then
        stack:drawMoveCount()
      end
      if config.show_ingame_infos then
        if not stack.engine.stackOverConditions[MatchRules.StackOverConditions.SWAPS] then
          stack:drawScore()
          stack:drawSpeed()
        end
        stack:drawMultibar()
      end

      -- Draw VS HUD
      if stack.player then
        stack:drawPlayerName()
        stack:drawWinCount()
        stack:drawRating()
      end

      stack:drawLevel()
      if stack.analytic and not DebugSettings.showStackDebugInfo() then
        --prof.push("Stack:drawAnalyticData")
        stack:drawAnalyticData()
        --prof.pop("Stack:drawAnalyticData")
      end
    end

    if not DebugSettings.showStackDebugInfo() and GAME.battleRoom and GAME.battleRoom.spectatorString then -- this is printed in the same space as the debug details
      GraphicsUtil.print(GAME.battleRoom.spectatorString, themes[config.theme].spectators_Pos[1], themes[config.theme].spectators_Pos[2])
    end

    self:drawCommunityMessage()
  end
end

function GameBase:drawEndGameText()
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

    -- Background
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
function GameBase:genericOnMatchEnded(match)
  self:setupGameOver()
  -- matches always sort players to have locals in front so if 1 isn't local, none is
  if match.players[1].isLocal then
    analytics.game_ends(match.players[1].stack.analytic)
  end

  if self.saveReplay then
    FileUtils.saveReplay(match.replay)
  end
end

-- Override this method in subclasses to disable taunt sounds
function GameBase:shouldDisableTauntSounds()
  return false
end

return GameBase
