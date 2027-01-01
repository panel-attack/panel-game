local ClientMatch = require("client.src.ClientMatch")
local DebugSettings = require("client.src.debug.DebugSettings")
local GameModes = require("common.data.GameModes")
local GeneratorSource = require("common.engine.GeneratorSource")
local Layout = require("client.src.ui.Layout")
local LevelPresets = require("common.data.LevelPresets")
local Player = require("client.src.Player")
local PortraitGameScene = require("client.src.scenes.PortraitGameScene")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")

---@return ClientMatch
local function createTouchMatch()
  local player = Player.createLocalPlayerFromConfig()
  player:setLevel(5)
  player:setLevelData(LevelPresets.getModern(5))
  player:setStyle(GameModes.Styles.MODERN)
  player.settings.inputMethod = "touch"
  player.playerNumber = 1
  local endless = GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS)
  local match = ClientMatch.createFromGameMode({player}, endless, GeneratorSource(1, true), false)
  match:start()
  return match
end

---@param scene GameBaseScene
---@param stack ClientStack
local function assertFieldAndRaiseButtonFit(scene, stack)
  scene.uiRoot:setLayoutRule("sizing", Layout.fixedSize(GAME:getCanvasSize()))
  scene.uiRoot:layOut()
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  local size = " on a canvas of " .. canvasWidth .. "x" .. canvasHeight
  local left, top = stack.frameOriginX * stack.gfxScale, stack.frameOriginY * stack.gfxScale
  local right, bottom = left + stack:canvasWidth(), top + stack:canvasHeight()
  assert(left >= 0 and top >= 0, "the field starts at " .. left .. "," .. top .. size)
  assert(right <= canvasWidth + 0.01 and bottom <= canvasHeight + 0.01, "the field ends at " .. right .. "," .. bottom .. size)
  local raiseX = scene.uiRoot.raiseButton:getScreenPos()
  assert(raiseX >= right - 0.01, "the raise button starts at " .. raiseX .. " and the field ends at " .. right .. size)
  assert(scene.uiRoot.raiseButton.layoutRect.width >= 30, "the raise button is " .. scene.uiRoot.raiseButton.layoutRect.width .. " wide" .. size)
end

-- The field covering the raise button took its touches, so the player couldn't raise
local function testTheFieldAndTheRaiseButtonFitACanvasThatFollowsTheWindow()
  local isCanvasFollowingWindow = DebugSettings.doesCanvasMatchWindow()
  DebugSettings.set("canvasMatchesWindow", true)
  GAME:setCanvasSize(410, 844)
  local match = createTouchMatch()
  local scene = PortraitGameScene({match = match})
  scene:load()
  local uprightWidth = GAME:getCanvasSize()
  assert(uprightWidth == 410, "the match made the canvas " .. uprightWidth .. " wide")
  assertFieldAndRaiseButtonFit(scene, match.stacks[1])
  match:togglePause()
  scene.uiRoot:layOut()
  local pauseMenuWidth = scene.pauseMenu.layoutRect.width
  assert(pauseMenuWidth > 0 and pauseMenuWidth <= uprightWidth, "the pause menu is " .. pauseMenuWidth .. " wide")
  match:togglePause()

  GAME:setCanvasSize(868, 362)
  scene:update(1 / 60)
  assertFieldAndRaiseButtonFit(scene, match.stacks[1])

  match:deinit()
  DebugSettings.set("canvasMatchesWindow", isCanvasFollowingWindow)
  GAME:setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testTheFieldAndTheRaiseButtonFitACanvasThatFollowsTheWindow")
end

testTheFieldAndTheRaiseButtonFitACanvasThatFollowsTheWindow()

local function testTheResultOfALargeTeamFitsAboveTheField()
  GAME:setCanvasSize(consts.CANVAS_HEIGHT, consts.CANVAS_WIDTH)
  local match = createTouchMatch()
  local scene = PortraitGameScene({match = match})
  scene:load()
  scene.text = loc("ss_team_wins", string.rep("WWWWWWWWWWWWWWWW", 4, " & ") .. " +2")
  scene:setupGameOver()
  scene.uiRoot:setLayoutRule("sizing", Layout.fixedSize(GAME:getCanvasSize()))
  scene.uiRoot:layOut()

  local result, timer = scene.uiRoot.result, scene.uiRoot.timer
  local _, resultTop = result:getScreenPos()
  local _, timerTop = timer:getScreenPos()
  local fieldTop = match.stacks[1].frameOriginY * match.stacks[1].gfxScale
  assert(result.shownText == scene.text, "the scene shows " .. result.shownText)
  assert(resultTop >= timerTop + timer.layoutRect.height, "the result starts at " .. resultTop .. ", on the time")
  assert(resultTop + result.layoutRect.height <= fieldTop, "the result ends at " .. resultTop + result.layoutRect.height .. ", on the field")

  match:deinit()
  GAME:setCanvasSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  logger.trace("passed test testTheResultOfALargeTeamFitsAboveTheField")
end

testTheResultOfALargeTeamFitsAboveTheField()
