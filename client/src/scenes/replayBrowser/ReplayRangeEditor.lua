local class = require("common.lib.class")
local ui = require("client.src.ui")
local ReplayFilterEditor = require("client.src.scenes.replayBrowser.ReplayFilterEditor")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")

local SEPARATOR = " · "

-- Sets the least and the most of a range, each with a slider whose end means no bound, under a heading counting the replays found
---@class ReplayRangeEditor : ReplayFilterEditor
---@field kind ReplayRangeFilterKind
---@overload fun(browser: ReplayBrowserScene, options: ReplayFilterEditorOptions): ReplayRangeEditor
local ReplayRangeEditor = class(
---@param self ReplayRangeEditor
---@param browser ReplayBrowserScene
---@param options ReplayFilterEditorOptions
function(self, browser, options)
end, ReplayFilterEditor)

---@return string
function ReplayRangeEditor:getRowsHeading()
  local count = ReplayTextFormatter.formatMatchCount(#self.query:getFound().entries)
  if self.kind.note then
    return count .. SEPARATOR .. loc(self.kind.note)
  end
  return count
end

-- Sets the least or the most, nil for no bound, moving the other along when it is past it
---@param key string the kind's minKey or maxKey
---@param value number?
function ReplayRangeEditor:setBound(key, value)
  self.query:change(function(filter)
    filter[key] = value
    local least, most = filter[self.kind.minKey], filter[self.kind.maxKey]
    if least and most and least > most then
      filter[self.kind.minKey], filter[self.kind.maxKey] = value, value
    end
  end)
end

-- Returns the row with the slider of the least or the most, on which a select is done with the range
---@param title string localization key
---@param key string the kind's minKey or maxKey
---@param noBoundValue number the slider's value meaning no bound
---@return ReplayBrowserRow
function ReplayRangeEditor:getSliderRow(title, key, noBoundValue)
  return self:getCachedRow(key, function()
    local range = self.kind.range
    local slider = {min = range.min, max = range.max, tickAmount = range.tickAmount, formatValue = function(value)
      if value == noBoundValue then
        return loc("rp_any")
      end
      return self.kind.formatValue(value)
    end}
    local row = ui.SettingRows.createSliderRow(title, slider, function()
      return self.query.filter[key] or noBoundValue
    end, function(value)
      if value == noBoundValue then
        self:setBound(key, nil)
      else
        self:setBound(key, value)
      end
    end)
    local createItem = row.createItem
    row.createItem = function(options)
      local item = createItem(options)
      item.activate = function()
        self:finish()
      end
      return item
    end
    row.translate = true
    row.selectHintAction = "done"
    return row --[[@as ReplayBrowserRow]]
  end)
end

---@param rows ReplayBrowserRow[]
function ReplayRangeEditor:addValueRows(rows)
  rows[#rows + 1] = self:getSliderRow("rp_least", self.kind.minKey, self.kind.range.min)
  rows[#rows + 1] = self:getSliderRow("rp_most", self.kind.maxKey, self.kind.range.max)
end

return ReplayRangeEditor
