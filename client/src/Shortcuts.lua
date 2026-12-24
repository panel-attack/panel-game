local input = require("client.src.inputManager")
local tableUtils = require("common.lib.tableUtils")
local inputFieldManager = require("client.src.ui.inputFieldManager")
local FileUtils = require("client.src.FileUtils")
local logger = require("common.lib.logger")
local PanelLoader = require("client.src.mods.PanelLoader")
local BugReportScene = require("client.src.scenes.BugReportScene")
local BugReport = require("client.src.BugReport")
local HoldProgressCard = require("client.src.ui.HoldProgressCard")

local BUG_REPORT_HOLD_SECONDS = 1
---@type HoldProgressCard? on the screen while a hold that opens a bug report goes on
local bugReportHoldCard = nil
local bugReportOpenedByHold = {}
local frameBeforeStartWentDown = {}

---@param index integer the input configuration's
local function releaseFrameBeforeStartWentDown(index)
  if frameBeforeStartWentDown[index] then
    frameBeforeStartWentDown[index]:release()
    frameBeforeStartWentDown[index] = nil
  end
end

-- Copies the frame when a configuration's Start goes down, before any scene sees the press, as a match pauses on Start and hides
-- its boards. Releases the copy when Start is let go.
---@param index integer the input configuration's
---@param inputConfiguration InputConfiguration
local function keepFrameBeforeStartWentDown(index, inputConfiguration)
  local startKey = inputConfiguration["Start"]
  if input.allKeys.isDown[startKey] then
    releaseFrameBeforeStartWentDown(index)
    frameBeforeStartWentDown[index] = BugReport.copyFrame(GAME.globalCanvas)
  elseif not input.allKeys.isPressed[startKey] then
    releaseFrameBeforeStartWentDown(index)
  end
end

local function runSystemCommands()
  if input.allKeys.isDown["d"] then
    if DEBUG_ENABLED then
      GAME:toggleDebugSettings()
    end
  elseif input.allKeys.isDown["c"] then
    characters_reload_graphics()
  elseif input.allKeys.isDown["p"] then
    PanelLoader.initPanels()
  elseif input.allKeys.isDown["s"] then
    stages_reload_graphics()
  elseif input.allKeys.isDown["t"] then
    GAME.theme:reload()
  end
end

local function takeScreenshot()
  local now = os.date("*t", to_UTC(os.time()))
  local filename = "screenshot_" .. "v" .. config.version .. "-" .. string.format("%04d-%02d-%02d-%02d-%02d-%02d", now.year, now.month, now.day, now.hour, now.min, now.sec) .. ".png"
  love.filesystem.createDirectory("screenshots")
  love.graphics.captureScreenshot("screenshots/" .. filename)
  -- the screenshot is taken at the end of this frame, which shouldn't show the notifications confirming earlier ones
  GAME.notificationCenter:skipNextDraw()
  GAME.notificationCenter:show("notification_screenshot_saved")
  return true
end

local function handleCopy()
  local activeScene = GAME.navigationStack:getActiveScene()
  if activeScene and activeScene.match and activeScene.match.stacks[1] then
    local stacks = {}
    local match = activeScene.match

    for i = 1, #match.players do
      local player = match.players[i]
      if player.stack.engine.toPuzzleInfo then
        stacks["P" .. i] = player.stack.engine:toPuzzleInfo()
        stacks["P" .. i]["Player"] = player.name
      end
    end

    if tableUtils.length(stacks) > 0 then
      local encodeArguments = {indent = true, keyorder = {"P1", "P2", "Player", "Stop", "Shake", "Stack"}}
      love.system.setClipboardText(json.encode(stacks, encodeArguments))
      GAME.notificationCenter:show("notification_stack_copied")
      return true
    end
  end
end

local function handlePaste()
  local clipboard = love.system.getClipboardText()
  if clipboard then
    -- copying from a file or chat often drags along a trailing newline the input filters would reject
    inputFieldManager.textInput(clipboard:match("^%s*(.-)%s*$"))
  end
end

local function handleDumpAttackPattern(playerNumber)
  local activeScene = GAME.navigationStack:getActiveScene()

  if activeScene and activeScene.match then
    local player = activeScene.match.players[playerNumber]

    if player and player.stack then
      local data, state = player.stack:getAttackPatternData()
      if data then
        FileUtils.writeJson("training", data.extraInfo.dateGenerated .. "_" .. data.extraInfo.playerName .. "_" .. data.extraInfo.gpm .. "gpm.json", data, state)
      else
        logger.debug("Tried to export attack patterns from a stack that did not send any attacks")
      end
      return true
    end
  end
end

local function modifyWinCounts(functionIndex)
  if GAME.battleRoom then
    local players = GAME.battleRoom.players
    if players[1] then
      if functionIndex == 1 then -- Add to P1's win count
        players[1].modifiedWins = math.max(0, players[1].modifiedWins + 1)
      end
      if functionIndex == 2 then -- Subtract from P1's win count
        players[1].modifiedWins = math.max(0, players[1].modifiedWins - 1)
      end
    end
    if players[2] then
      if functionIndex == 3 then -- Add to P2's win count
        players[2].modifiedWins = math.max(0, players[2].modifiedWins + 1)
      end
      if functionIndex == 4 then -- Subtract from P2's win count
        players[2].modifiedWins = math.max(0, players[2].modifiedWins - 1)
      end
    end
    if functionIndex == 5 then -- Reset key
      for i = 1, #players do
        players[i].modifiedWins = 0
      end
    end
  end
end

-- Shows how far the hold that opens a bug report is, or takes the card away when there is none
---@param heldSeconds number 0 for no hold
local function showBugReportHold(heldSeconds)
  if heldSeconds > 0 then
    if not bugReportHoldCard then
      bugReportHoldCard = HoldProgressCard({text = "bug_report_hold"})
      GAME.uiRoot:addChild(bugReportHoldCard)
    end
    bugReportHoldCard.progress = heldSeconds / BUG_REPORT_HOLD_SECONDS
  elseif bugReportHoldCard then
    bugReportHoldCard:detach()
    bugReportHoldCard = nil
  end
end

---@return boolean # false while something is open over the game or the player is in a bug report opened from Help
local function canOpenBugReport()
  if not GAME.navigationStack:getActiveScene() or GAME.overlayStack:isOpen() then
    return false
  end
  return not GAME.navigationStack:containsScene(BugReportScene)
end

-- Opens a bug report about the scene the player is in once a configuration has held Up and Start long enough, once per hold.
-- Reads allKeys, as a configuration ignores the press that picked the player's device until it is let go.
local function openBugReportOnHold()
  local longestUnfinishedHold = 0
  for i, inputConfiguration in ipairs(input.inputConfigurations) do
    keepFrameBeforeStartWentDown(i, inputConfiguration)
    local upSeconds = input.allKeys.isPressed[inputConfiguration["Up"]] or 0
    local startSeconds = input.allKeys.isPressed[inputConfiguration["Start"]] or 0
    local heldSeconds = math.min(upSeconds, startSeconds)
    if heldSeconds < BUG_REPORT_HOLD_SECONDS then
      bugReportOpenedByHold[i] = nil
      longestUnfinishedHold = math.max(longestUnfinishedHold, heldSeconds)
    elseif not bugReportOpenedByHold[i] then
      bugReportOpenedByHold[i] = true
      if canOpenBugReport() then
        local reportedScene = GAME.navigationStack:getActiveScene()
        GAME.overlayStack:open(BugReportScene({
          reportedScene = reportedScene,
          frame = frameBeforeStartWentDown[i],
          keysHeldToOpen = {inputConfiguration["Up"], inputConfiguration["Start"]},
        }))
      end
      releaseFrameBeforeStartWentDown(i)
    end
  end
  showBugReportHold(canOpenBugReport() and longestUnfinishedHold or 0)
end

function handleShortcuts()
  openBugReportOnHold()

  if input.allKeys.isDown["f2"] or input.allKeys.isDown["printscreen"] then
    takeScreenshot()
  end

  if input.isPressed["SystemKey"] then
    runSystemCommands()
  elseif input.isPressed["Ctrl"] then
    if input.allKeys.isDown["c"] then
      handleCopy()
    elseif input.allKeys.isDown["1"] then
      handleDumpAttackPattern(1)
    elseif input.allKeys.isDown["2"] then
      handleDumpAttackPattern(2)
    elseif input.allKeys.isDown["v"] then
      handlePaste()
    end
  elseif input.isPressed["Gui"] then
    -- cmd+v is the paste shortcut on macOS
    if input.allKeys.isDown["v"] then
      handlePaste()
    end
  elseif input.isPressed["Alt"] then
    if input.allKeys.isDown["return"] then
      GAME:toggleFullscreen()
      input.isDown = {}
    elseif input.allKeys.isDown["1"] then
      modifyWinCounts(1)
    elseif input.allKeys.isDown["2"] then
      modifyWinCounts(2)
    elseif input.allKeys.isDown["3"] then
      modifyWinCounts(3)
    elseif input.allKeys.isDown["4"] then
      modifyWinCounts(4)
    elseif input.allKeys.isDown["5"] then
      modifyWinCounts(5)
    end
  end
end

return handleShortcuts
