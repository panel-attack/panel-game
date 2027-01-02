local DateFormat = require("client.src.DateFormat")
local LevelPresets = require("common.data.LevelPresets")
require("common.lib.util")

local SEPARATOR = " · "
local MODES = {
  VS = {name = "menu_versus", icon = "versus"},
  endless = {name = "menu_endless", icon = "endless"},
  timeattack = {name = "menu_time_attack", icon = "timeAttack"},
  ["2p_timeattack"] = {name = "rp_mode_2p_time_attack", icon = "timeAttack"},
  vsSelf = {name = "menu_vs_yourself", icon = "vsYourself"},
  training = {name = "menu_training", icon = "training"},
  challenge = {name = "menu_challenge", icon = "challenge"},
  puzzle = {name = "menu_missions", icon = "missions"},
  freeForAll = {name = "rp_mode_free_for_all", icon = "online"},
}
local MODE_BY_FOLDER_NAME = {["Time Attack"] = "timeattack", Endless = "endless", Puzzle = "puzzle", ["Vs Self"] = "vsSelf",
                      Training = "training", ["Challenge Mode"] = "challenge", ["Free For All"] = "freeForAll"}
local TEAMS_FOLDER_NAME = "Teams"
local SETTINGS_MODES = {endless = true, timeattack = true, vsSelf = true}
local SCORE_MODES = {endless = true, timeattack = true}

-- Writes what the replay browser shows of a replay: its row's line and score, its card's line and each player's name and details,
-- with the length and the score only while the results are shown. Times are the player's own.
local ReplayTextFormatter = {}

---@param characterId string?
---@return Character?
local function findCharacter(characterId)
  if not characterId or not characters then
    return nil
  end
  return characters[characterId]
end

-- Returns the name the replay keeps for its player, or their number when it has none, as a local game without a name saves ""
---@param entry ReplayEntry
---@param index integer
---@return string
local function getKeptName(entry, index)
  return entry:getPlayerName(index) or loc("player_n", index)
end

-- Returns whom the player played against: the other player when the player is one of them, otherwise every player, with vs
-- between them
---@param entry ReplayEntry
---@return string
function ReplayTextFormatter.getOpponents(entry)
  local names = {}
  for _, index in ipairs(entry:getOpponentIndices(config.name)) do
    names[#names + 1] = getKeptName(entry, index)
  end
  return table.concat(names, " vs ")
end

-- Returns the level or speed and difficulty the player played at, nothing when the replay keeps neither
---@param entry ReplayEntry
---@param index integer
---@return string?
local function getSettingsName(entry, index)
  if index > entry:getPlayerCount() then
    return nil
  end
  local level, difficulty = entry:getPlayerLevel(index), entry:getPlayerDifficulty(index)
  if level then
    return loc("rp_level", level)
  elseif difficulty then
    return loc("rp_speed_difficulty", entry:getPlayerStartingSpeed(index) or 1, loc(LevelPresets.CLASSIC_DIFFICULTY_NAME_KEYS[difficulty] or "easy"))
  end
end

-- Returns the challenge's difficulty and stage the computer's player keeps, nothing for a player of neither
---@param entry ReplayEntry
---@param index integer
---@return string?
local function getChallengeName(entry, index)
  local parts = {}
  local difficulty, stage = entry:getPlayerChallengeDifficulty(index), entry:getPlayerChallengeStage(index)
  if difficulty then
    parts[#parts + 1] = loc("challenge_difficulty_" .. difficulty)
  end
  if stage then
    parts[#parts + 1] = loc("rp_browser_info_challenge_stage") .. " " .. stage
  end
  return #parts > 0 and table.concat(parts, SEPARATOR) or nil
end

-- Returns the difficulty and stage of the challenge the replay played, nothing when it keeps neither
---@param entry ReplayEntry
---@return string?
local function getChallengeOf(entry)
  for index = 1, entry:getPlayerCount() do
    local challenge = getChallengeName(entry, index)
    if challenge then
      return challenge
    end
  end
end

-- Returns the name of the mode, Unknown for a mode the browser doesn't know
---@param modeKey string? the mode as a replay's metadata names it
---@return string
function ReplayTextFormatter.getNameOfMode(modeKey)
  local mode = modeKey and MODES[modeKey]
  return loc(mode and mode.name or "rp_unknown_mode")
end

-- Returns the name of the replay's mode, Unknown for a mode the browser doesn't know
---@param entry ReplayEntry
---@return string
function ReplayTextFormatter.getModeName(entry)
  return ReplayTextFormatter.getNameOfMode(entry:getMode())
end

-- Returns the name of the theme's menu icon for the mode
---@param modeKey string? the mode as a replay's metadata names it
---@return string
function ReplayTextFormatter.getIconOfMode(modeKey)
  local mode = modeKey and MODES[modeKey]
  return mode and mode.icon or "replays"
end

-- Returns how long the replay's game lasted, as a clock shows it, nothing when it doesn't say
---@param entry ReplayEntry
---@return string?
function ReplayTextFormatter.getLength(entry)
  local duration = entry:getDurationFrames()
  return duration and frames_to_time_string(duration, false) or nil
end

-- Returns what the replay was: whom it was played against, the settings it was played with or the challenge's difficulty and
-- stage, or its mode when it says none of them
---@param entry ReplayEntry
---@return string
function ReplayTextFormatter.getWhat(entry)
  local mode = entry:getMode()
  local what
  if mode == "VS" then
    what = ReplayTextFormatter.getOpponents(entry)
  elseif SETTINGS_MODES[mode] then
    what = getSettingsName(entry, 1)
  elseif mode == "challenge" then
    what = getChallengeOf(entry)
  end
  if not what or what == "" then
    what = ReplayTextFormatter.getModeName(entry)
  end
  return what
end

-- Returns the day and the time the replay was played, nothing when it doesn't say
---@param entry ReplayEntry
---@return string? day
---@return string? time
local function getDayAndTime(entry)
  local timestamp = entry:getTimestamp()
  if not timestamp then
    return nil
  end
  local date = DateFormat.toLocalDate(timestamp)
  return DateFormat.formatDayWithYear(date.year, date.month, date.day), DateFormat.formatTime(date)
end

-- Returns the characters the players played, with vs between them, nothing when the replay keeps none
---@param entry ReplayEntry
---@return string?
local function getCharacters(entry)
  local names = {}
  for index = 1, entry:getPlayerCount() do
    local character = findCharacter(entry:getPlayerCharacterId(index))
    names[#names + 1] = getKeptName(entry, index)
    if character then
      names[#names] = character.display_name
    end
  end
  return #names > 0 and table.concat(names, " vs ") or nil
end

-- What the folder a list of replays is in says of them all, so their rows needn't
---@class ReplayFolderFacts
---@field day boolean? whether they were all played on the day the folder is named after
---@field players boolean? whether they were all played by the players the folder is named after

-- Returns what a folder the game saves a day's replays in says of them, by its name: the day, and the players too for a versus
-- folder
---@param name string
---@return ReplayFolderFacts
function ReplayTextFormatter.getDayFolderFacts(name)
  return {day = true, players = name:find("-vs-", 1, true) ~= nil}
end

-- Returns the line of the replay's row: what it was, or the characters played when the folder names the players, the time it was
-- played, after its day unless the folder names the day, then its length when the results are shown
---@param entry ReplayEntry
---@param showsResults boolean
---@param facts ReplayFolderFacts? what the folder the row is in says of its replays
---@return string
function ReplayTextFormatter.getTitle(entry, showsResults, facts)
  facts = facts or {}
  local parts = {}
  if facts.players then
    parts[1] = getCharacters(entry)
  else
    parts[1] = ReplayTextFormatter.getWhat(entry)
  end
  local day, time = getDayAndTime(entry)
  if day and facts.day then
    parts[#parts + 1] = time
  elseif day then
    parts[#parts + 1] = day .. " " .. time
  end
  if showsResults then
    parts[#parts + 1] = ReplayTextFormatter.getLength(entry)
  end
  return table.concat(parts, SEPARATOR)
end

-- Returns the score the replay's player made in a mode played for its score, nothing for another mode or a replay that doesn't
-- keep it
---@param entry ReplayEntry
---@return string?
local function getPointsText(entry)
  local score = entry:getPlayerCount() > 0 and entry:getPlayerScore(1)
  if not SCORE_MODES[entry:getMode()] or not score then
    return nil
  end
  return loc("rp_points", score)
end

-- Returns both players' wins once the game ended, the winner's counting it, set apart by a dash, nothing when the replay doesn't
-- keep them or wasn't played by two
---@param entry ReplayEntry
---@return string?
local function getWinsAfterText(entry)
  local playerCount = entry:getPlayerCount()
  if playerCount ~= 2 then
    return nil
  end
  local wins = {}
  for index = 1, playerCount do
    local winsBefore = entry:getPlayerWins(index)
    if not winsBefore then
      return nil
    end
    if entry:isPlayerWinner(index) then
      winsBefore = winsBefore + 1
    end
    wins[index] = tostring(winsBefore)
  end
  return table.concat(wins, "–")
end

-- Returns the score at the row's right while the results are shown: the players' wins once a game counting them ended, or the
-- score of a mode played for it, nothing for a replay of neither
---@param entry ReplayEntry
---@param showsResults boolean
---@return string?
function ReplayTextFormatter.getScore(entry, showsResults)
  if not showsResults then
    return nil
  end
  return getWinsAfterText(entry) or getPointsText(entry)
end

-- Returns whether the replay was ranked or casual, nothing for a game of one player, which is never ranked
---@param entry ReplayEntry
---@return string?
function ReplayTextFormatter.getRankedText(entry)
  if entry:isRanked() then
    return loc("ss_ranked")
  elseif entry:getMode() == "VS" then
    return loc("ss_casual")
  end
end

-- Returns the name of the replay's stage, nothing when the replay doesn't say or no stage of it is installed
---@param entry ReplayEntry
---@return string?
function ReplayTextFormatter.getStageName(entry)
  local stageId = entry:getStageId()
  if not (stageId and stages and stages[stageId]) then
    return nil
  end
  return stages[stageId].display_name
end

-- Returns how many replays a search found
---@param count integer
---@return string
function ReplayTextFormatter.formatMatchCount(count)
  if count == 1 then
    return loc("rp_match_one")
  end
  return loc("rp_matches", count)
end

-- Returns the title of a folder the game saves a day's replays in, by its name: the mode's name for a mode's folder, Teams for
-- the one of matches with teams, the players' names for a versus folder
---@param name string
---@return string
function ReplayTextFormatter.getDayFolderTitle(name)
  local mode = MODE_BY_FOLDER_NAME[name]
  if mode then
    return ReplayTextFormatter.getNameOfMode(mode)
  elseif name == TEAMS_FOLDER_NAME then
    return loc("rp_teams")
  end
  return (name:gsub("%-vs%-", " vs "))
end

-- Returns the card's line: the replay's mode, the day and time it was recorded when it says, whether it was ranked or casual, and
-- its stage
---@param entry ReplayEntry
---@return string
function ReplayTextFormatter.getCardLine(entry)
  local parts = {ReplayTextFormatter.getModeName(entry)}
  local day, time = getDayAndTime(entry)
  parts[#parts + 1] = day
  parts[#parts + 1] = time
  parts[#parts + 1] = ReplayTextFormatter.getRankedText(entry)
  parts[#parts + 1] = ReplayTextFormatter.getStageName(entry)
  return table.concat(parts, SEPARATOR)
end

-- Returns the name of the replay's player: You for the one playing the game, else the name the replay keeps or their number
---@param entry ReplayEntry
---@param index integer
---@return string
function ReplayTextFormatter.getPlayerName(entry, index)
  if index == entry:findPlayerNamed(config.name) then
    return loc("lb_you")
  end
  return getKeptName(entry, index)
end

-- Returns what follows the player's name: their character, and the level or speed and difficulty they played at or the challenge's
-- difficulty and stage
---@param entry ReplayEntry
---@param index integer
---@return string
function ReplayTextFormatter.getPlayerDetail(entry, index)
  local character = findCharacter(entry:getPlayerCharacterId(index))
  local parts = {}
  if character then
    parts[1] = character.display_name
  end
  parts[#parts + 1] = getSettingsName(entry, index)
  parts[#parts + 1] = getChallengeName(entry, index)
  return table.concat(parts, SEPARATOR)
end

-- Returns the icon of the character the replay recorded for the player, nothing when that character isn't installed
---@param entry ReplayEntry
---@param index integer
---@return love.Texture?
function ReplayTextFormatter.getCharacterIcon(entry, index)
  local character = findCharacter(entry:getPlayerCharacterId(index))
  return character and character.images.icon
end

-- Returns whether the player won the replay's game, shown only with the results and for a game of more than one player
---@param entry ReplayEntry
---@param index integer
---@param showsResults boolean
---@return boolean
function ReplayTextFormatter.isWinner(entry, index, showsResults)
  return showsResults and entry:getPlayerCount() > 1 and entry:isPlayerWinner(index)
end

return ReplayTextFormatter
