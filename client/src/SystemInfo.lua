local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")
local system = require("client.src.system")
local CharacterLoader = require("client.src.mods.CharacterLoader")
local StageLoader = require("client.src.mods.StageLoader")
local PanelLoader = require("client.src.mods.PanelLoader")

-- What a bug report needs to know about the computer the game runs on and the game itself
local SystemInfo = {}

---@class SystemInfoEntry
---@field name string what the value is
---@field value string
---@field breaksAfter string? characters the value wraps after, keeping its size, rather than shrinking to fit on one line

-- Returns how many of a mod type's mods are installed, on and shown in the selection, as total/enabled/visible
---@param loader ModTypeLoader
---@return string
local function countMods(loader)
  local ids, enabled, visible = loader.tree:listModsByStatus()
  return #ids .. "/" .. tableUtils.length(enabled) .. "/" .. #visible
end

-- Returns the system's information, one entry per thing it names
---@return SystemInfoEntry[]
function SystemInfo.getEntries()
  local rendererName, rendererVersion, _, graphicsCardName = love.graphics.getRendererInfo()
  local releaseVersion = nil
  if GAME.updater then
    releaseVersion = GAME:releaseVersionName()
  end
  local info = {
    {name = "Operating System", value = love.system.getOS()},
    {name = "Renderer", value = rendererName .. " " .. rendererVersion},
    {name = "Graphics Card", value = graphicsCardName},
    {name = "LOVE Version", value = system.loveVersionString()},
    {name = "Panel Attack Engine Version", value = consts.ENGINE_VERSION},
    {name = "Panel Attack Release Version", value = releaseVersion},
    {name = "Save Data Directory Path", value = love.filesystem.getSaveDirectory(), breaksAfter = "/\\"},
    {name = "Characters [Total/Enabled/Visible]", value = countMods(CharacterLoader)},
    {name = "Stages [Total/Enabled/Visible]", value = countMods(StageLoader)},
    {name = "Panel Sets [Total/Enabled/Visible]", value = countMods(PanelLoader)},
    {name = "Total Themes", value = #themeIds},
  }
  local entries = {}
  for i, entry in ipairs(info) do
    entries[i] = {name = entry.name, value = tostring(entry.value or "Unknown"), breaksAfter = entry.breaksAfter}
  end
  return entries
end

return SystemInfo
