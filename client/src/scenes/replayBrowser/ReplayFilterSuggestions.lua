local class = require("common.lib.class")
local ReplayCounts = require("client.src.ReplayCounts")
local ReplayDateGroup = require("client.src.ReplayDateGroup")
local ReplayFilterKind = require("client.src.scenes.replayBrowser.ReplayFilterKind")
local ReplayTextFormatter = require("client.src.ReplayTextFormatter")

local MOST_PLAYERS = 5
local SEPARATOR = " · "

---@class ReplayFilterSuggestionsOptions
---@field query ReplayQuery
---@field pickKind fun(kind: ReplayFilterKind) what picking the name of a kind of filter does
---@field pickChange fun(changeFilter: fun(filter: ReplayFilter)) what picking a value does, given what sets it on the filter

-- What a text typed into a search's field could be: the kinds of filter, the modes, the years and the players with a word starting
-- so, in the folder searched. A mode or a year replaces the filter's, and a player is added beside its others.
---@class ReplayFilterSuggestions
---@field query ReplayQuery
---@field pickKind fun(kind: ReplayFilterKind)
---@field pickChange fun(changeFilter: fun(filter: ReplayFilter))
---@overload fun(options: ReplayFilterSuggestionsOptions): ReplayFilterSuggestions
local ReplayFilterSuggestions = class(
---@param self ReplayFilterSuggestions
---@param options ReplayFilterSuggestionsOptions
function(self, options)
  self.query = options.query
  self.pickKind = options.pickKind
  self.pickChange = options.pickChange
end)

-- Returns the suggestion setting the kind to the value, with how many replays have it
---@param kind ReplayFilterKind
---@param value string already translated
---@param count integer?
---@param changeFilter fun(filter: ReplayFilter)
---@param detail string?
---@return FieldSuggestion
function ReplayFilterSuggestions:createOfValue(kind, value, count, changeFilter, detail)
  return {text = loc("rp_filter_value", loc(kind.title), value) .. SEPARATOR .. (count or 0), detail = detail, pick = function()
    self.pickChange(changeFilter)
  end}
end

---@param suggestions FieldSuggestion[]
---@param text string
function ReplayFilterSuggestions:addKinds(suggestions, text)
  for _, kind in ipairs(ReplayFilterKind.ALL) do
    if ReplayCounts.hasWordStartingWith(loc(kind.title), text) then
      suggestions[#suggestions + 1] = {text = loc("rp_filter_by", loc(kind.title)), pick = function()
        self.pickKind(kind)
      end}
    end
  end
end

---@param suggestions FieldSuggestion[]
---@param text string
function ReplayFilterSuggestions:addModes(suggestions, text)
  local counts = self.query:getFoundWithout(ReplayFilterKind.MODE).counts
  for _, mode in ipairs(self.query:getModes()) do
    local name = ReplayTextFormatter.getNameOfMode(mode)
    if mode ~= self.query.filter.mode and ReplayCounts.hasWordStartingWith(name, text) then
      suggestions[#suggestions + 1] = self:createOfValue(ReplayFilterKind.MODE, name, counts.modes[mode], function(filter)
        filter.mode = mode
      end)
    end
  end
end

-- Adds the years starting with the digits, the newest first
---@param suggestions FieldSuggestion[]
---@param text string
function ReplayFilterSuggestions:addYears(suggestions, text)
  local filter = self.query.filter
  local groupInUse = ReplayDateGroup.findExact(filter.fromDay, filter.toDay)
  local yearKeyInUse = nil
  if groupInUse and groupInUse.level == "year" then
    yearKeyInUse = groupInUse.key
  end
  local counts = self.query:getFoundWithout(ReplayFilterKind.DATES).counts
  local years = ReplayDateGroup.createAllContaining("year", self.query:getInFolder().counts:getDayKeys())
  for i = #years, 1, -1 do
    local year = years[i]
    if year:getTitle():sub(1, #text) == text and year.key ~= yearKeyInUse then
      suggestions[#suggestions + 1] = self:createOfValue(ReplayFilterKind.DATES, year:getTitle(), counts:countReplaysIn(year),
                                                         function(changedFilter)
        changedFilter.fromDay, changedFilter.toDay = year:getDays()
      end)
    end
  end
end

---@param suggestions FieldSuggestion[]
---@param text string
function ReplayFilterSuggestions:addPlayers(suggestions, text)
  local counts = self.query:getFound().counts
  local playerCount = 0
  for _, player in ipairs(self.query:findPlayers(text)) do
    if playerCount == MOST_PLAYERS then
      return
    end
    if not self.query.filter:hasPlayer(player) then
      playerCount = playerCount + 1
      suggestions[#suggestions + 1] = self:createOfValue(ReplayFilterKind.PLAYER, player.name, counts.players[player.key],
                                                         function(filter)
        filter:addPlayer(player)
      end, player.publicId and "#" .. player.publicId)
    end
  end
end

---@param text string
---@return FieldSuggestion[]
function ReplayFilterSuggestions:find(text)
  local suggestions = {}
  if text ~= "" then
    self:addKinds(suggestions, text)
    self:addModes(suggestions, text)
    if text:match("^%d+$") then
      self:addYears(suggestions, text)
    end
    self:addPlayers(suggestions, text)
  end
  return suggestions
end

return ReplayFilterSuggestions
