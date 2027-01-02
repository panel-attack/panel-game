local class = require("common.lib.class")
local tableUtils = require("common.lib.tableUtils")
local GameModes = require("common.data.GameModes")
local LevelPresets = require("common.data.LevelPresets")

---@alias PlayerSettingName
---| "character"
---| "stage"
---| "panels"
---| "style"
---| "speed"
---| "difficulty"
---| "level"
---| "ranked"
---| "team"
---| "healthBoost"
---| "attackBoost"
---| "input"
---| "ready"

---@class MatchRecords
---@field last integer the result of the player's last match
---@field best integer the player's best result

---@class MatchSetupOptions
---@field title string localization key of the mode's name
---@field onlineTitle string? localization key of its name in an online room, title when nil
---@field getClassicLevelData (fun(difficulty: integer): LevelData)? the level data of a classic difficulty, nil for a mode that is
--- always played with modern levels
---@field canBeRanked boolean? whether its online matches can be ranked
---@field countsWins boolean? whether its players' wins against each other are counted
---@field getRecords (fun(settings: PlayerSettings): MatchRecords?)? the player's results at the settings, nil for settings without any

-- What a mode's players set up before a match, and what follows from what they set. A screen that shows the setup asks this
-- rather than the mode, so a new mode only describes itself here.
---@class MatchSetup
---@field title string localization key of the mode's name
---@field onlineTitle string localization key of its name in an online room
---@field getClassicLevelData (fun(difficulty: integer): LevelData)? the level data of a classic difficulty, nil for a mode that is
--- always played with modern levels
---@field canBeRanked boolean whether its online matches can be ranked
---@field countsWins boolean whether its players' wins against each other are counted
---@field getRecords fun(settings: PlayerSettings): MatchRecords? the player's results at the settings, nil for settings without any
---@overload fun(options: MatchSetupOptions): MatchSetup
local MatchSetup = class(
---@param self MatchSetup
---@param options MatchSetupOptions
function(self, options)
  self.title = options.title
  self.onlineTitle = options.onlineTitle or options.title
  self.getClassicLevelData = options.getClassicLevelData
  self.canBeRanked = options.canBeRanked == true
  self.countsWins = options.countsWins == true
  self.getRecords = options.getRecords or function()
  end
end)

---@param lastFunctionName string the method of the scores returning the last result
---@param bestFunctionName string the method of the scores returning the best result
---@param settingName "level"|"difficulty" the setting the results are kept for
---@param settings PlayerSettings
---@return MatchRecords
local function readScores(lastFunctionName, bestFunctionName, settingName, settings)
  local value = settings[settingName]
  return {last = GAME.scores[lastFunctionName](GAME.scores, value), best = GAME.scores[bestFunctionName](GAME.scores, value)}
end

---@type table<string, MatchSetup>
local SETUPS_BY_MODE_NAME = {
  VS = MatchSetup({title = "menu_versus", canBeRanked = true, countsWins = true}),
  freeForAll = MatchSetup({title = "menu_versus", onlineTitle = "rp_mode_free_for_all", countsWins = true}),
  ["2p_timeattack"] = MatchSetup({title = "menu_time_attack", canBeRanked = true, countsWins = true}),
  training = MatchSetup({title = "menu_training"}),
  vsSelf = MatchSetup({title = "menu_vs_yourself", getRecords = function(settings)
    return readScores("lastVsScoreForLevel", "recordVsScoreForLevel", "level", settings)
  end}),
  endless = MatchSetup({title = "menu_endless", getClassicLevelData = LevelPresets.getClassicEndless, getRecords = function(settings)
    if settings.style == GameModes.Styles.CLASSIC then
      return readScores("lastEndlessForLevel", "recordEndlessForLevel", "difficulty", settings)
    end
  end}),
  timeattack = MatchSetup({title = "menu_time_attack", getClassicLevelData = LevelPresets.getClassic, getRecords = function(settings)
    if settings.style == GameModes.Styles.CLASSIC then
      return readScores("lastTimeAttack1PForLevel", "recordTimeAttack1PForLevel", "difficulty", settings)
    end
  end}),
  challenge = MatchSetup({title = "menu_challenge"}),
}

---@param mode GameMode
---@return MatchSetup
function MatchSetup.getForMode(mode)
  return assert(SETUPS_BY_MODE_NAME[mode.name], "no setup describes the mode " .. tostring(mode.name))
end

-- Returns the settings the local player of the room picks from, in the order to show them
---@param room BattleRoom
---@param player Player
---@return PlayerSettingName[]
function MatchSetup:listSettings(room, player)
  local names = {"character", "stage", "panels"}
  if self.getClassicLevelData then
    names[#names + 1] = "style"
  end
  if self.getClassicLevelData and player.settings.style == GameModes.Styles.CLASSIC then
    names[#names + 1] = "speed"
    names[#names + 1] = "difficulty"
  elseif room:isLevelPickedBy(player) then
    names[#names + 1] = "level"
  end
  if self:canRoomBeRanked(room) then
    names[#names + 1] = "ranked"
  end
  tableUtils.appendToList(names, room.host:listHostSettings())
  names[#names + 1] = "input"
  names[#names + 1] = "ready"
  return names
end

-- Returns the name of the mode in the room
---@param room BattleRoom
---@return string # already translated
function MatchSetup:getTitle(room)
  if room.online then
    return loc(self.onlineTitle)
  end
  return loc(self.title)
end

-- Returns whether the matches of the room can be ranked, so its players' ratings count
---@param room BattleRoom
---@return boolean
function MatchSetup:canRoomBeRanked(room)
  return room.online and self.canBeRanked
end

-- Gives the local player the level data of the level or difficulty they last played at, in a style the mode has
---@param player Player
function MatchSetup:startWithPlayersSettings(player)
  if self.getClassicLevelData then
    self:setStyle(player, player.settings.endlessStyle)
  else
    self:setLevel(player, player.settings.level)
  end
end

-- Switches the player of a mode with both styles to the level or difficulty they last played in the style
---@param player Player
---@param style Styles
function MatchSetup:setStyle(player, style)
  if style == GameModes.Styles.CLASSIC then
    self:setDifficulty(player, player.settings.difficulty)
  else
    self:setLevel(player, player.settings.level)
  end
  player:setEndlessStyle(style)
end

---@param player Player
---@param level integer
function MatchSetup:setLevel(player, level)
  player:setStyle(GameModes.Styles.MODERN)
  player:setLevel(level)
  player:setLevelData(LevelPresets.getModern(level))
end

---@param player Player
---@param difficulty integer
function MatchSetup:setDifficulty(player, difficulty)
  local getClassicLevelData = assert(self.getClassicLevelData, "a mode without classic levels has no difficulty to set")
  player:setStyle(GameModes.Styles.CLASSIC)
  player:setDifficulty(difficulty)
  player:setLevelData(getClassicLevelData(difficulty))
end

-- Sets the player's style and level or difficulty to the preset the level data is of, as the server sends only level data; custom
-- level data leaves them as they are
---@param player Player
---@param levelData LevelData
function MatchSetup.showPresetOfLevelData(player, levelData)
  local preset = LevelPresets.getStyleAndPreset(levelData)
  if not preset then
    return
  end
  player:setStyle(preset.style)
  if preset.level then
    player:setLevel(preset.level)
  end
  if preset.difficulty then
    player:setDifficulty(preset.difficulty)
  end
end

return MatchSetup
