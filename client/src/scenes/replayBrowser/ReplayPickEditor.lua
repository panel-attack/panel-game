local class = require("common.lib.class")
local ReplayFilterEditor = require("client.src.scenes.replayBrowser.ReplayFilterEditor")

-- Sets a kind of filter that is one value, picked from those the replays in the search's folder have
---@class ReplayPickEditor : ReplayFilterEditor
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterEditorOptions): ReplayPickEditor
local ReplayPickEditor = class(
---@param self ReplayPickEditor
---@param browser ReplayBrowserScene
---@param options ReplayFilterEditorOptions
function(self, browser, options)
end, ReplayFilterEditor)

-- Returns the values, in the order they are listed
---@return any[]
function ReplayPickEditor:getValues()
  error("an editor lists its values")
end

-- Returns how many of the replays counted have the value
---@param counts ReplayCounts
---@param value any
---@return integer?
function ReplayPickEditor:getCount(counts, value)
  error("an editor counts its values")
end

---@param value any
---@return string # already translated
function ReplayPickEditor:getName(value)
  error("an editor names its values")
end

-- Returns the name of the value's menu icon, none by default
---@param value any
---@return string?
function ReplayPickEditor:getIcon(value)
  return nil
end

---@param rows ReplayBrowserRow[]
function ReplayPickEditor:addValueRows(rows)
  local key = self.kind.keys[1]
  local counts = self.query:getFoundWithout(self.kind).counts
  for _, value in ipairs(self:getValues()) do
    local row = self:getActionRow(value, self:getName(value), function()
      self:set(function(filter)
        filter[key] = value
      end)
    end)
    row.icon = self:getIcon(value)
    row.badge = tostring(self:getCount(counts, value) or 0)
    row.isChecked = self.query.filter[key] == value
    rows[#rows + 1] = row
  end
end

return ReplayPickEditor
