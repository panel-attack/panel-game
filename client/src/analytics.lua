local consts = require("common.engine.consts")
local fileUtils = require("client.src.FileUtils")
local class = require("common.lib.class")
---@module "common.interface.Rollback"
local RollbackBuffer = require("common.engine.RollbackBuffer")
local Stack = require("common.engine.Stack")
require("common.engine.checkMatches")
local ChainComboTally = require("common.engine.ChainComboTally")
local analytics = {}

local ANALYTICS_VERSION = 3

---@class AnalyticsData
---@field destroyed_panels integer
---@field sent_garbage_lines number
---@field move_count integer
---@field swap_count integer
---@field reached_chains table<integer, integer>
---@field used_combos table<integer, integer>
---@field shockGarbageCount integer
---@field score integer? set when the match's replay is saved
---@field rating number? the player's rating, set when the match's replay is saved, nil for an unrated player

-- Analytics data with its own counts at zero, its chains and combos read from the tally when one is given
---@param tally ChainComboTally? the tally whose tables the data shows, a fresh one if there is none
---@return AnalyticsData
local function create_blank_data(tally)
  tally = tally or ChainComboTally()
  return {
    -- the amount of destroyed panels; unlike Stack.panels_cleared it adds up across games in the overall analytics
    destroyed_panels = 0,
    sent_garbage_lines = 0,
    move_count = 0,
    swap_count = 0,
    -- sparse dictionary with a count of each chain reached, mystery chains are recorded as whatever chain they were, 1 is obviously meaningless
    reached_chains = tally.chains,
    -- sparse dictionary with a count of each combo reached, 1 to 3 being meaningless
    used_combos = tally.combos,
    shockGarbageCount = 0
  }
end

---Transfers analytics data from source to destination
---@param destination AnalyticsData
---@param source AnalyticsData
local function transferAnalyticsData(destination, source)
  destination.destroyed_panels = source.destroyed_panels
  destination.move_count = source.move_count
  destination.swap_count = source.swap_count
  destination.shockGarbageCount = source.shockGarbageCount
  destination.sent_garbage_lines = source.sent_garbage_lines
  -- combos and chains are the stack's tally, which the stack rolls back itself
  -- lastGPM/APM don't need to be saved, they are display props that get recalculated on the fly by draw code
  -- save_to_overall should never change over the life time of an instance
end

-- The class representing one set of analytics data
---@class AnalyticsInstance : CanRollback
---@field save_to_overall boolean if the data collected by this instance should be added to all time stats
---@field data AnalyticsData
---@field lastGPM string formatted GPM for display
---@field lastAPM string formatted APM for display
---@field rollbackBuffer RollbackBuffer
---@field garbageSent GarbageSent? what the stack's attacks send, nil for the usual garbage
---@field tally ChainComboTally the stack's own tally; the stack counts into it and rolls it back, this only shows it
AnalyticsInstance =
  class(
  function(self, save_to_overall, tally, garbageSent)
    self.save_to_overall = save_to_overall -- whether this data should count towards the overall
    self.garbageSent = garbageSent
    self.tally = tally or ChainComboTally()
    self.data = create_blank_data(self.tally)

    self.lastGPM = "0"
    self.lastAPM = "0"

    self.rollbackBuffer = RollbackBuffer(consts.MAX_LAG + 1)
  end
)

-- Saves the counts as they are on the frame, to go back to with the stack
---@param frame integer
---@param oldestFrameNeeded number the oldest frame the stack may still go back to
function AnalyticsInstance:saveForRollback(frame, oldestFrameNeeded)
  self.rollbackBuffer:growToKeepFrame(oldestFrameNeeded)
  local copy = self.rollbackBuffer:getOldest()
  if copy == nil then
    copy = create_blank_data(self.tally)
  end

  self:saveIntoRollbackCopy(copy)

  self.rollbackBuffer:saveCopy(frame, copy)
end

---Writes the analytics data into copy
---@param copy AnalyticsData
function AnalyticsInstance:saveIntoRollbackCopy(copy)
  transferAnalyticsData(copy, self.data)
end

---Restores the analytics data saved for the clock frame, there always has to be a copy for it
---@param clock integer
---@param isRewind boolean
---@return boolean?
function AnalyticsInstance:rollbackRewindToFrame(clock, isRewind)
  local copy = self.rollbackBuffer:rollbackToFrame(clock)

  if not copy then
    error("Attempted to rollback analytics to frame " .. clock .. " but no rollback copy was available")
  end

  self:restoreFromRollbackCopy(copy, clock, isRewind)

  return true
end

---Restores the analytics data from copy
---@param copy table
---@param clock integer
---@param isRewind boolean
function AnalyticsInstance:restoreFromRollbackCopy(copy, clock, isRewind)
  transferAnalyticsData(self.data, copy)
end

local overall_tally = ChainComboTally()

local analytics_data = {
  -- The lastly used version
  version = ANALYTICS_VERSION,
  last_game = create_blank_data(),
  overall = create_blank_data()
}

---@param data AnalyticsData
local function analytic_clear(data)
  data.destroyed_panels = 0
  data.sent_garbage_lines = 0
  data.move_count = 0
  data.swap_count = 0
  data.reached_chains = {}
  data.used_combos = {}
  data.shockGarbageCount = 0
end

---@param data AnalyticsData
---@param chainLimit integer
---@return integer # How many chains in the data went above the specified chain limit
local function compute_above_chain_card_limit(data, chainLimit)
  local chain_above_limit = 0
  for k, v in pairs(data.reached_chains) do
    if k > chainLimit then
      chain_above_limit = chain_above_limit + v
    end
  end
  return chain_above_limit
end

-- modifies the passed V1 data to calculate the amount of total sent garbage lines
---@param data AnalyticsData
local function recalculateSentGarbageLinesForAnalyticsV1(data)
  local sent_garbage_lines_count = 0
  for k, v in pairs(data.used_combos) do
    if k then
      sent_garbage_lines_count = sent_garbage_lines_count + Stack.getEstimatedGarbageLinesForCombo(k) * v
    end
  end
  for i = 2, 13 do
    if data.reached_chains[i] then
      sent_garbage_lines_count = sent_garbage_lines_count + (i - 1) * data.reached_chains[i]
    end
  end
  local chain_above_13 = compute_above_chain_card_limit(analytics.last_game, 13)
  sent_garbage_lines_count = sent_garbage_lines_count + 13 * chain_above_13
  sent_garbage_lines_count = sent_garbage_lines_count + data.shockGarbageCount
  data.sent_garbage_lines = sent_garbage_lines_count
end

---@param data AnalyticsData
---@return integer # the maximum combo reached in data.used_combos
local function maxComboReached(data)
  local maxCombo = 0
  for index, _ in pairs(data.used_combos) do
    maxCombo = math.max(index, maxCombo)
  end
  return maxCombo
end

---@param data AnalyticsData
---@return integer # the maximum chain reached in data.reached_chains
local function maxChainReached(data)
  local maxChain = 0
  for index, _ in pairs(data.reached_chains) do
    maxChain = math.max(index, maxChain)
  end
  return maxChain
end

-- this is a function that exists to address issue https://github.com/panel-attack/panel-game/issues/190
-- analytics - per standard - increment the values on number indices such as used_combos[4] = used_combos[4] + 1
-- when gaps become too big, json starts to serialize the keys as string values as a best guess and then only saves the entries with a string key to analytics.json
-- when the data is deserialized we get string keys instead of number keys and the increments and serialization use the integer indices only, causing the string data to get lost
-- to counteract that, in this function all indices are explicitly converted to numbers
-- that way it is "fine" whether json serializes the data as an array or a dictionary
---@param dataToCorrect {version: integer, last_game: AnalyticsData, overall: AnalyticsData}
local function correctAllTimeIndices(dataToCorrect)
  local correctedCombos = {}
  for key, value in pairs(dataToCorrect["overall"]["used_combos"]) do
    local numberKey = tonumber(key)
    if type(numberKey) == "number" then
      if correctedCombos[numberKey] then
        correctedCombos[numberKey] = correctedCombos[numberKey] + value
      else
        correctedCombos[numberKey] = value
      end
    end
  end

  local correctedChains = {}
  for key, value in pairs(dataToCorrect["overall"]["reached_chains"]) do
    local numberKey = tonumber(key)
    if type(numberKey) == "number" then
      if correctedChains[numberKey] then
        correctedChains[numberKey] = correctedChains[numberKey] + value
      else
        correctedChains[numberKey] = value
      end
    end
  end

  dataToCorrect["overall"]["used_combos"] = correctedCombos
  dataToCorrect["overall"]["reached_chains"] = correctedChains

  return dataToCorrect
end


function analytics.init()
  pcall(
    function()
      local data = fileUtils.readJsonFile("analytics.json")
      if data then
        analytics_data = data
      end
      if analytics_data then
        analytic_clear(analytics_data.last_game)
        analytics_data = correctAllTimeIndices(analytics_data)

        if analytics_data.version < 2 then
          recalculateSentGarbageLinesForAnalyticsV1(analytics_data.overall)
        end

        analytics_data.version = ANALYTICS_VERSION
      end
    end
  )
end

local function output_pretty_analytics()
  if not config.enable_analytics then
    return
  end

  local analytics_filters = {analytics_data.last_game, analytics_data.overall}
  local titles = {"Last game\n-------------------------------------\n", "Overall\n-------------------------------------\n"}
  local text = ""
  for i, analytic in pairs(analytics_filters) do
    text = text .. titles[i]
    text = text .. "Destroyed " .. analytic.destroyed_panels .. " panels.\n"
    text = text .. "Sent " .. analytic.sent_garbage_lines .. " lines of garbage.\n"
    text = text .. "Moved " .. analytic.move_count .. " times.\n"
    text = text .. "Swapped " .. analytic.swap_count .. " times.\n"
    text = text .. "Performed combos:\n"
    local maxCombo = maxComboReached(analytic)
    for j = 4, maxCombo do
      if analytic.used_combos[j] ~= nil then
        text = text .. "\t" .. analytic.used_combos[j] .. " combo(s) of size " .. j .. "\n"
      end
    end
    text = text .. "Reached chains:\n"
    local maxChain = maxChainReached(analytic)
    for j = 2, maxChain do
      if analytic.reached_chains[j] ~= nil then
        text = text .. "\t" .. analytic.reached_chains[j] .. " chain(s) have ended at length " .. j .. "\n"
      end
    end
    text = text .. "\n\n"
  end
  pcall(
    function()
      love.filesystem.write("analytics.txt", text)
    end
  )
end

local function write_analytics_files()
  pcall(
    function()
      if not config.enable_analytics then
        return
      end

      love.filesystem.write("analytics.json", json.encode(analytics_data))
    end
  )
  output_pretty_analytics()
end

function AnalyticsInstance:compute_above_chain_card_limit(chainLimit)
  return compute_above_chain_card_limit(self.data, chainLimit)
end

function AnalyticsInstance:data_update_list()
  local data_update_list = {self.data}

  if self.save_to_overall then
    table.insert(data_update_list, analytics_data.overall)
  end

  return data_update_list
end

-- the all-time data is only tables read from a file, so it is counted through a tally wrapped around them
---@return ChainComboTally
local function overallTally()
  local overall = analytics_data.overall
  if overall_tally.combos ~= overall.used_combos or overall_tally.chains ~= overall.reached_chains then
    overall_tally.combos = overall.used_combos
    overall_tally.chains = overall.reached_chains
  end
  return overall_tally
end

-- the game's own combos are counted by its stack, only the all time count is kept here
function AnalyticsInstance:register_destroyed_panels(amount)
  local analytics_filters = self:data_update_list()
  for _, analytic in pairs(analytics_filters) do
    analytic.destroyed_panels = analytic.destroyed_panels + amount
    if amount > 3 then
      analytic.sent_garbage_lines = analytic.sent_garbage_lines + Stack.getEstimatedGarbageLinesForCombo(amount, self.garbageSent)
    end
  end
  if amount > 3 and self.save_to_overall then
    overallTally():addCombo(amount)
  end
end

-- the game's own chains are counted by its stack, only the all time count is kept here
---@param size integer
---@param rowsSent integer
function AnalyticsInstance:register_chain(size, rowsSent)
  local analytics_filters = self:data_update_list()
  for _, analytic in pairs(analytics_filters) do
    analytic.sent_garbage_lines = analytic.sent_garbage_lines + rowsSent
  end
  if self.save_to_overall then
    overallTally():addChain(size)
  end
end

function AnalyticsInstance:register_swap()
  local analytics_filters = self:data_update_list()
  for _, analytic in pairs(analytics_filters) do
    analytic.swap_count = analytic.swap_count + 1
  end
end

function AnalyticsInstance:register_move()
  local analytics_filters = self:data_update_list()
  for _, analytic in pairs(analytics_filters) do
    analytic.move_count = analytic.move_count + 1
  end
end

function AnalyticsInstance:registerShock()
  self.data.shockGarbageCount = self.data.shockGarbageCount + 1

  local analytics_filters = self:data_update_list()
  for _, analytic in pairs(analytics_filters) do
    analytic.sent_garbage_lines = analytic.sent_garbage_lines + 1
  end
end

---@param analytic AnalyticsInstance
function analytics.game_ends(analytic)
  if analytic then
    analytics_data.last_game = analytic.data
  end
  if config.enable_analytics then
    write_analytics_files()
  end
end

function AnalyticsInstance:getRoundedGPM(clock)
  local garbagePerMinute = self.data.sent_garbage_lines / (clock / 60 / 60)
  return string.format("%0.1f", math.round(garbagePerMinute, 1))
end

return analytics
