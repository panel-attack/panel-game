local consts = require("common.engine.consts")

local system = {}

---@return boolean
function system.isMobileOS()
  local osString = love.system.getOS()

  if osString == "Android" then
    return true
  end

  if osString == "iOS" then
    return true
  end

  return false
end

---@return boolean
---@return string? problem detected problem
---@return string? reason why the system is not compatible
function system.isCompatible()
  local osString = love.system.getOS()
  if osString == "Windows" then
    local version, vendor = select(2, love.graphics.getRendererInfo())
    if vendor == "ATI Technologies Inc." and
		(version:find("22.7.1", 1, true) or version:find(".2207", 1, true)) then
      return false, "AMD driver 22.7.1 detected", "AMD driver 22.7.1 is known to have problems with running LÖVE (this includes Panel Attack). If the game fails to render its visuals, it is recommended to upgrade or downgrade your AMD GPU drivers."
    end
  end

  return true
end

---@return boolean
function system.supportsFileBrowserOpen()
  local osString = love.system.getOS()

  if osString == "Android" then
    -- see https://www.love2d.org/wiki/love.system.openURL
    return false
  end

  return true
end

---@return boolean
function system.supportsSaveDirectoryOpen()
  local osString = love.system.getOS()

  if osString == "iOS" then
    return false
  end

  return system.supportsFileBrowserOpen()
end

-- Shows the save directory in the system's file browser, which only a system supportsSaveDirectoryOpen allows can do
function system.openSaveDirectory()
  love.system.openURL("file://" .. love.filesystem.getSaveDirectory())
end

---@return string
function system.getPathSeparator()
  return package.config:sub(1, 1)
end

function system.startDebugger()
  if os.getenv("LOCAL_LUA_DEBUGGER_VSCODE") == "1" then
    -- VS Code / VS Codium
    require("lldebugger").start()
  elseif pcall(function() require("mobdebug") end) then
    -- ZeroBrane
    -- afaik there is no good way to detect whether the game was started with zerobrane other than trying the require and succeeding
    require("mobdebug").start()
    require('mobdebug').coro()
  end
  DEBUG_ENABLED = true
end

local major, minor, revision, codename = love.getVersion()
local loveVersionStringValue = string.format("%d.%d.%d", major, minor, revision)

---@return string
function system.loveVersionString()
  return loveVersionStringValue
end

-- Returns whether the game runs on LÖVE 11.3, which only builds too old to update themselves still use
---@return boolean
function system.hasLoveVersionWarning()
  return loveVersionStringValue == "11.3.0"
end

---@param reqMajor number the major love version that is required
---@param reqMinor number the minor love version that is required
---@return boolean
function system.meetsLoveVersionRequirement(reqMajor, reqMinor)
  if reqMajor < major then
    return true
  elseif reqMajor > major then
    return false
  else
    return minor >= reqMinor
  end
end

---@return string
function system.getOsInfo()
  return "OS: " .. (love.system.getOS() or "Unknown")
end

-- The player, the game's versions and the system it runs on, which every error and bug report carries
---@return table
function system.getReportInfo()
  local systemInfo = system.getOsInfo()
  local loveVersion = system.loveVersionString()
  local username = config.name or "Unknown"
  local name, version, vendor, device = love.graphics.getRendererInfo()
  local rendererInfo = name .. ";" .. version .. ";" .. vendor .. ";" .. device

  return {
    name = username,
    engine_version = consts.ENGINE_VERSION,
    release_version = GAME:releaseVersionName(),
    operating_system = systemInfo,
    love_version = loveVersion,
    rendererInfo = rendererInfo,
    theme = config.theme
  }
end

return system
