local class = require("common.lib.class")
local ReplayPickEditor = require("client.src.scenes.replayBrowser.ReplayPickEditor")

-- Picks the level of a search's filter, lowest first
---@class ReplayLevelEditor : ReplayPickEditor
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterEditorOptions): ReplayLevelEditor
local ReplayLevelEditor = class(
---@param self ReplayLevelEditor
---@param browser ReplayBrowserScene
---@param options ReplayFilterEditorOptions
function(self, browser, options)
end, ReplayPickEditor)

---@return integer[]
function ReplayLevelEditor:getValues()
  return self.query:getInFolder().counts:getLevels()
end

---@param counts ReplayCounts
---@param level integer
---@return integer?
function ReplayLevelEditor:getCount(counts, level)
  return counts.levels[level]
end

---@param level integer
---@return string
function ReplayLevelEditor:getName(level)
  return loc("rp_level", level)
end

return ReplayLevelEditor
