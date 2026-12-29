local system = require("client.src.system")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local ReplayV3 = require("common.data.ReplayV3")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local json = require("common.lib.dkjson")

-- What a player's bug report holds besides their description: the system and versions an error report has, the
-- installed mods, the settings, the end of the log, a screenshot and the replay of the latest finished match, so a
-- developer can reproduce the bug. The player sees all of it before it is sent.
local BugReport = {}

-- These limits keep a whole report, its screenshot a third larger in base64, within FileIO.BUG_REPORT_MAXIMUM_BYTES
BugReport.LOG_MAXIMUM_BYTES = 64 * 1024
BugReport.REPLAY_MAXIMUM_BYTES = 600 * 1024
BugReport.SCREENSHOT_MAXIMUM_BYTES = 768 * 1024
BugReport.SCREENSHOT_SCALES = {1, 0.5}
BugReport.DESCRIPTION_MAXIMUM_LENGTH = 1000

local KEY_ORDER = {
  "description", "name", "engine_version", "release_version", "love_version", "operating_system", "rendererInfo",
  "theme", "scene", "mods", "characters", "stages", "panels", "themes", "settings", "log", "screenshot", "replay",
  "replayLeftOut"
}
for _, key in ipairs(ReplayV3.keyOrder.keyorder) do
  KEY_ORDER[#KEY_ORDER + 1] = key
end

-- Returns the end of the log, at most maximumBytes long and starting at the beginning of a line
---@param log string
---@param maximumBytes integer
---@return string
function BugReport.getLogTail(log, maximumBytes)
  if log:len() <= maximumBytes then
    return log
  end
  local tail = log:sub(-maximumBytes)
  local firstLineEnd = tail:find("\n", 1, true)
  if firstLineEnd then
    return tail:sub(firstLineEnd + 1)
  end
  return tail
end

-- Returns the replay of the match the player was in if it has ended or is a replay being watched, or else of the match
-- that ended last, nil if none has. A match still being played has no replay with its inputs until it ends.
---@param match ClientMatch? the match of the scene the player was in
---@return ReplayV3?
function BugReport.findFinishedReplay(match)
  if match and match.replay and match.replay.metadata.completed then
    return match.replay
  end
  return GAME.lastFinishedMatchReplay
end

-- Copies a frame the game drew, so it can be read once the screen shows something else; nil in a game that draws nothing
---@param frame love.graphics.Texture a canvas the size of the game's, such as GAME.globalCanvas
---@return love.graphics.Texture?
function BugReport.copyFrame(frame)
  if not love.graphics.isActive() then
    return nil
  end
  local copy = love.graphics.newCanvas(frame:getWidth(), frame:getHeight(), {dpiscale = frame:getDPIScale()})
  love.graphics.push("all")
  love.graphics.reset()
  love.graphics.setCanvas(copy)
  love.graphics.setBlendMode("replace", "premultiplied")
  love.graphics.draw(frame)
  love.graphics.pop()
  return copy
end

-- Returns a frame the game drew, as large as the game's canvas at the scale, whatever the window's size and pixel density; nil
-- in a game that draws nothing
---@param frame love.graphics.Texture a canvas the size of the game's, such as GAME.globalCanvas
---@param scale number of the game's canvas
---@return love.ImageData?
function BugReport.readFrame(frame, scale)
  if not love.graphics.isActive() then
    return nil
  end
  local canvas = love.graphics.newCanvas(math.floor(frame:getWidth() * scale), math.floor(frame:getHeight() * scale), {dpiscale = 1})
  love.graphics.push("all")
  love.graphics.reset()
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.setBlendMode("alpha", "premultiplied")
  love.graphics.draw(frame, 0, 0, 0, scale)
  love.graphics.pop()
  local imageData = GraphicsUtil.readbackTexture(canvas)
  canvas:release()
  return imageData
end

-- Returns a screenshot as a PNG of at most SCREENSHOT_MAXIMUM_BYTES, at the largest of SCREENSHOT_SCALES that fits, and
-- its pixels; nil if no frame could be read or none fits
---@param readFrame fun(scale: number): love.ImageData? reads the frame at a scale of the game's canvas
---@return love.FileData? png
---@return love.ImageData? imageData
function BugReport.takeScreenshot(readFrame)
  for _, scale in ipairs(BugReport.SCREENSHOT_SCALES) do
    local imageData = readFrame(scale)
    if not imageData then
      return nil
    end
    local png = imageData:encode("png")
    if png:getSize() <= BugReport.SCREENSHOT_MAXIMUM_BYTES then
      return png, imageData
    end
  end
  logger.info("The bug report's screenshot was larger than " .. BugReport.SCREENSHOT_MAXIMUM_BYTES .. " bytes at every scale")
  return nil
end

-- Returns the ids of the installed mods of each kind, sorted
---@return {characters: string[], stages: string[], panels: string[], themes: string[]}
function BugReport.getInstalledMods()
  local mods = {
    characters = tableUtils.getKeys(characters or {}),
    stages = tableUtils.getKeys(stages or {}),
    panels = shallowcpy(panels_ids or {}),
    themes = shallowcpy(themeIds or {}),
  }
  for _, ids in pairs(mods) do
    table.sort(ids)
  end
  return mods
end

-- Gathers everything the report sends along with the player's description
---@param description string what the player wrote about the bug
---@param scene Scene? the scene the player was in when they opened the report
---@param screenshot love.FileData? a PNG of the screen when they opened the report, if they send one
---@return table
function BugReport.collect(description, scene, screenshot)
  local report = system.getReportInfo()
  report.description = description
  report.scene = scene and scene.name
  report.mods = BugReport.getInstalledMods()
  report.settings = deepcpy(config)
  local homeFolder = love.filesystem.getUserDirectory():gsub("[/\\]$", "")
  local log = tostring(logger.messageBuffer)
  if homeFolder ~= "" then
    local homeFolderPattern = homeFolder:gsub("%W", "%%%0")
    log = log:gsub(homeFolderPattern, "~")
  end
  report.log = BugReport.getLogTail(log, BugReport.LOG_MAXIMUM_BYTES)

  if screenshot then
    report.screenshot = love.data.encode("string", "base64", screenshot)
  end

  local replay = BugReport.findFinishedReplay(scene and scene.match)
  if replay then
    local replayBytes = json.encode(replay):len()
    if replayBytes <= BugReport.REPLAY_MAXIMUM_BYTES then
      report.replay = replay
    else
      report.replayLeftOut = "The replay was " .. replayBytes .. " bytes, over the limit of " .. BugReport.REPLAY_MAXIMUM_BYTES
    end
  end

  return report
end

-- Returns the report as the JSON it is sent as, indented so the player can read it; the screenshot, which the player
-- sees as a picture, says its size in place of its base64
---@param report table
---@return string
function BugReport.toReadableJson(report)
  local readable = shallowcpy(report)
  if readable.screenshot then
    readable.screenshot = "PNG, " .. math.ceil(#report.screenshot * 3 / 4 / 1024) .. " KB"
  end
  return json.encode(readable, {indent = true, keyorder = KEY_ORDER})
end

return BugReport
