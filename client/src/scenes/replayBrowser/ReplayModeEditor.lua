local class = require("common.lib.class")
local ReplayPickEditor = require("client.src.scenes.replayBrowser.ReplayPickEditor")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")

-- Picks the mode of a search's filter, the most found first
---@class ReplayModeEditor : ReplayPickEditor
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterEditorOptions): ReplayModeEditor
local ReplayModeEditor = class(
---@param self ReplayModeEditor
---@param browser ReplayBrowserScene
---@param options ReplayFilterEditorOptions
function(self, browser, options)
end, ReplayPickEditor)

---@return string[]
function ReplayModeEditor:getValues()
  return self.query:getModes()
end

---@param counts ReplayCounts
---@param mode string
---@return integer?
function ReplayModeEditor:getCount(counts, mode)
  return counts.modes[mode]
end

---@param mode string
---@return string
function ReplayModeEditor:getName(mode)
  return ReplayTextFormatter.getNameOfMode(mode)
end

---@param mode string
---@return string
function ReplayModeEditor:getIcon(mode)
  return ReplayTextFormatter.getIconOfMode(mode)
end

return ReplayModeEditor
